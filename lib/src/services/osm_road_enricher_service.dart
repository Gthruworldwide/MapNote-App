import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/local/road_hazard_repository.dart';
import '../data/models/road_hazard.dart';
import '../data/models/road_segment.dart';

/// Headless OpenStreetMap Overpass enricher for offline road names and hazards.
///
/// On entering an uncached grid tile `(lat * 33).floor()_(lon * 33).floor()`
/// (~3 km) while online, it issues one compact Overpass request, persists the
/// parsed segments/hazards in Hive, and every later lookup works offline.
/// Any network failure or offline state is swallowed silently: MapNote's core
/// flows never depend on this service.
class OsmRoadEnricherService {
  OsmRoadEnricherService({
    required this._repository,
    this._client,
    this._timeout = const Duration(seconds: 8),
    this._endpoint = defaultEndpoint,
    this._userAgent = defaultUserAgent,
    this._fetchEnabled,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String defaultEndpoint =
      'https://overpass-api.de/api/interpreter';

  /// Polite, non-secret User-Agent required by Overpass usage policy.
  static const String defaultUserAgent =
      'MapNote/1.0.8 (offline-first road awareness)';

  final RoadHazardRepository _repository;
  final http.Client? _client;
  final Duration _timeout;
  final String _endpoint;
  final String _userAgent;
  final bool Function()? _fetchEnabled;
  final DateTime Function() _clock;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, Future<void>> _inFlight = <String, Future<void>>{};
  http.Client? _ownedClient;

  /// Emits whenever a newly fetched tile becomes available offline.
  Stream<void> get changes => _changes.stream;

  http.Client get _httpClient => _client ?? (_ownedClient ??= http.Client());

  bool get _enabled => _fetchEnabled?.call() ?? true;

  /// Ensures the tile containing ([latitude], [longitude]) is cached.
  ///
  /// No-op when already cached, disabled, or a fetch for the same tile is in
  /// flight. Failures are silent and leave the tile uncached for a later retry.
  Future<void> ensureTileFor(double latitude, double longitude) {
    final String key = RoadHazardRepository.tileKey(latitude, longitude);
    if (_repository.hasCachedTile(key)) return Future<void>.value();
    if (!_enabled) return Future<void>.value();
    final Future<void>? existing = _inFlight[key];
    if (existing != null) return existing;
    final Future<void> future = _fetchAndCacheTile(
      key,
      latitude,
      longitude,
    ).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  /// Localized name of the closest cached road segment (< 35 m), or `null`.
  /// Synchronous and fully offline: reads only Hive-backed cached tiles.
  String? currentRoadName(
    double latitude,
    double longitude, {
    required String languageCode,
  }) {
    return _repository.roadNameAt(
      latitude,
      longitude,
      languageCode: languageCode,
    );
  }

  Future<void> _fetchAndCacheTile(
    String key,
    double latitude,
    double longitude,
  ) async {
    try {
      final int latTile = (latitude * RoadHazardRepository.tileGridFactor)
          .floor();
      final int lonTile = (longitude * RoadHazardRepository.tileGridFactor)
          .floor();
      const double factor = RoadHazardRepository.tileGridFactor;
      final double south = latTile / factor;
      final double north = (latTile + 1) / factor;
      final double west = lonTile / factor;
      final double east = (lonTile + 1) / factor;
      final String query = _buildQuery(south, west, north, east);
      final http.Client client = _httpClient;
      final http.Response response = await client
          .post(
            Uri.parse(_endpoint),
            headers: <String, String>{
              'User-Agent': _userAgent,
              'Accept': 'application/json',
            },
            body: <String, String>{'data': query},
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return;
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map) return;
      final Object? elementsRaw = decoded['elements'];
      final List<Object?> elements = elementsRaw is List
          ? elementsRaw
          : const <Object?>[];
      final _ParsedTile parsed = _parseElements(elements, _clock());
      if (parsed.hazards.isNotEmpty) {
        await _repository.addAll(parsed.hazards);
      }
      await _repository.cacheTile(
        key,
        RoadTileData(
          segments: parsed.segments,
          hazards: parsed.hazards,
          cachedAt: _clock(),
        ),
      );
      if (!_changes.isClosed) _changes.add(null);
    } catch (_) {
      // Offline / timeout / malformed Overpass response: stay silent.
    }
  }

  static String _buildQuery(
    double south,
    double west,
    double north,
    double east,
  ) {
    final String bbox =
        '${south.toStringAsFixed(5)},${west.toStringAsFixed(5)},'
        '${north.toStringAsFixed(5)},${east.toStringAsFixed(5)}';
    return '[out:json][timeout:8];('
        'node["traffic_calming"~"bump|hump|table"]($bbox);'
        'way["traffic_calming"~"bump|hump|table"]($bbox);'
        'node["junction"="roundabout"]($bbox);'
        'way["junction"="roundabout"]($bbox);'
        'node["highway"="mini_roundabout"]($bbox);'
        'node["highway"="speed_camera"]($bbox);'
        'way["highway"]["name"]($bbox);'
        'way["highway"]["name:ar"]($bbox);'
        'way["highway"]["name:en"]($bbox);'
        ');out tags geom;';
  }

  static _ParsedTile _parseElements(
    List<Object?> elements,
    DateTime seenAt,
  ) {
    final List<RoadSegment> segments = <RoadSegment>[];
    final List<RoadHazard> hazards = <RoadHazard>[];
    final Set<String> seenSegmentIds = <String>{};

    for (final Object? raw in elements) {
      if (raw is! Map) continue;
      final Object? idRaw = raw['id'];
      final String elementId = idRaw?.toString() ?? '';
      if (elementId.isEmpty) continue;
      final Object? tagsRaw = raw['tags'];
      if (tagsRaw is! Map) continue;
      final Map<Object?, Object?> tags = tagsRaw;
      final List<RoadPoint> geometry = _geometryOf(raw);
      final RoadPoint? center = _centerOf(raw, geometry);

      final String trafficCalming =
          tags['traffic_calming']?.toString().toLowerCase() ?? '';
      final String junction =
          tags['junction']?.toString().toLowerCase() ?? '';
      final String highway = tags['highway']?.toString().toLowerCase() ?? '';
      RoadHazardType? hazardType;
      int? maxSpeedKmh;
      if (trafficCalming.contains('bump') ||
          trafficCalming.contains('hump') ||
          trafficCalming.contains('table')) {
        hazardType = RoadHazardType.speedBump;
      } else if (junction == 'roundabout' ||
          highway == 'mini_roundabout') {
        hazardType = RoadHazardType.roundabout;
      } else if (highway == 'speed_camera') {
        hazardType = RoadHazardType.speedCamera;
        maxSpeedKmh = _parseMaxSpeedKmh(tags['maxspeed']);
      }
      if (hazardType != null && center != null) {
        hazards.add(
          RoadHazard(
            id: 'osm_${hazardType.name}_$elementId',
            type: hazardType,
            latitude: center.latitude,
            longitude: center.longitude,
            source: RoadHazardSource.osm,
            lastSeenAt: seenAt,
            maxSpeedKmh: maxSpeedKmh,
          ),
        );
      }

      if (highway.isEmpty || geometry.isEmpty) continue;
      final String name = _string(tags['name']);
      final String nameAr = _string(tags['name:ar']);
      final String nameEn = _string(tags['name:en']);
      final String fallback = name.isNotEmpty
          ? name
          : (nameEn.isNotEmpty ? nameEn : nameAr);
      if (fallback.isEmpty) continue;
      final String segmentId = 'osm_way_$elementId';
      if (!seenSegmentIds.add(segmentId)) continue;
      segments.add(
        RoadSegment(
          id: segmentId,
          nameAr: nameAr.isNotEmpty ? nameAr : fallback,
          nameEn: nameEn.isNotEmpty ? nameEn : fallback,
          points: geometry,
        ),
      );
    }
    return _ParsedTile(
      segments: List<RoadSegment>.unmodifiable(segments),
      hazards: List<RoadHazard>.unmodifiable(hazards),
    );
  }

  static List<RoadPoint> _geometryOf(Map<Object?, Object?> element) {
    final Object? geometryRaw = element['geometry'];
    if (geometryRaw is! List) return const <RoadPoint>[];
    final List<RoadPoint> points = <RoadPoint>[];
    for (final Object? vertex in geometryRaw) {
      if (vertex is! Map) continue;
      final Object? lat = vertex['lat'];
      final Object? lon = vertex['lon'];
      if (lat is! num || lon is! num) continue;
      if (!lat.isFinite || !lon.isFinite) continue;
      points.add(RoadPoint(lat.toDouble(), lon.toDouble()));
    }
    return points;
  }

  static RoadPoint? _centerOf(
    Map<Object?, Object?> element,
    List<RoadPoint> geometry,
  ) {
    if (geometry.isNotEmpty) {
      double latSum = 0;
      double lonSum = 0;
      for (final RoadPoint point in geometry) {
        latSum += point.latitude;
        lonSum += point.longitude;
      }
      return RoadPoint(latSum / geometry.length, lonSum / geometry.length);
    }
    final Object? lat = element['lat'];
    final Object? lon = element['lon'];
    if (lat is! num || lon is! num) return null;
    if (!lat.isFinite || !lon.isFinite) return null;
    return RoadPoint(lat.toDouble(), lon.toDouble());
  }

  static String _string(Object? value) =>
      value is String ? value.trim() : '';

  static int? _parseMaxSpeedKmh(Object? value) {
    if (value == null) return null;
    final String raw = value.toString().trim().toLowerCase();
    if (raw.isEmpty) return null;
    final RegExpMatch? m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(raw);
    if (m == null) return null;
    final double? n = double.tryParse(m.group(1)!);
    if (n == null || !n.isFinite || n <= 0 || n > 400) return null;
    if (raw.contains('mph')) {
      return (n * 1.60934).round();
    }
    return n.round();
  }

  Future<void> dispose() async {
    try {
      _ownedClient?.close();
      _ownedClient = null;
    } catch (_) {
      // Best effort cleanup.
    }
    if (!_changes.isClosed) await _changes.close();
  }
}

class _ParsedTile {
  const _ParsedTile({required this.segments, required this.hazards});

  final List<RoadSegment> segments;
  final List<RoadHazard> hazards;
}
