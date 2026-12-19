// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:math' as math;

import 'package:hive_ce/hive.dart';

import '../../core/utils/geo_distance.dart';
import '../models/road_hazard.dart';
import '../models/road_segment.dart';

/// Offline persistence for learned road hazards, OSM hazards and cached
/// Overpass tiles (`road_hazards_box` and `road_tiles_box`).
///
/// Hazards of the same [RoadHazardType] within [dedupRadiusMeters] of an
/// existing record are merged into that record by incrementing
/// [RoadHazard.confirmations] instead of creating a duplicate.
class RoadHazardRepository {
  RoadHazardRepository({
    required Box<dynamic> hazardsBox,
    required Box<dynamic> tilesBox,
    Box<dynamic>? pendingReportsBox,
    DateTime Function()? clock,
  })  : _hazardsBox = hazardsBox,
        _tilesBox = tilesBox,
        _pendingReportsBox = pendingReportsBox,
        _clock = clock ?? DateTime.now;

  /// Same-type hazards closer than this are treated as one physical hazard.
  static const double dedupRadiusMeters = 25.0;

  /// Grid size factor for Overpass tiles (~3.3 km at the equator).
  static const double tileGridFactor = 33.0;

  /// Search radius around a GPS fix for the closest cached road segment.
  static const double roadMatchRadiusMeters = 35.0;

  /// Offline queue box name for hazard reports pending remote sync.
  static const String pendingHazardReportsBoxName = 'pending_hazard_reports';

  final Box<dynamic> _hazardsBox;
  final Box<dynamic> _tilesBox;
  final Box<dynamic>? _pendingReportsBox;
  final DateTime Function() _clock;

  Future<void> _writeTail = Future<void>.value();
  int _idSequence = 0;

  /// Stable grid tile key: `(lat * 33).floor()_(lon * 33).floor()`.
  static String tileKey(double latitude, double longitude) {
    final int latTile = (latitude * tileGridFactor).floor();
    final int lonTile = (longitude * tileGridFactor).floor();
    return '${latTile}_$lonTile';
  }

  /// All persisted road hazards (newest lastSeenAt first).
  List<RoadHazard> allHazards() {
    final List<RoadHazard> hazards = <RoadHazard>[];
    for (final Object? raw in _hazardsBox.values) {
      final RoadHazard? hazard = RoadHazard.fromMap(raw);
      if (hazard != null) hazards.add(hazard);
    }
    hazards.sort(
      (RoadHazard a, RoadHazard b) => b.lastSeenAt.compareTo(a.lastSeenAt),
    );
    return hazards;
  }

  /// Adds a hazard, or confirms the closest same-type hazard within [dedupRadiusMeters].
  ///
  /// Returns the created or updated record.
  Future<RoadHazard> addOrConfirm({
    required RoadHazardType type,
    required double latitude,
    required double longitude,
    required RoadHazardSource source,
    DateTime? at,
    String? id,
    double? dedupRadiusMetersOverride,
    int? maxSpeedKmh,
  }) {
    final double radius = dedupRadiusMetersOverride ?? dedupRadiusMeters;
    return _serialize(() async {
      final DateTime seenAt = at ?? _clock();
      RoadHazard? nearest;
      double nearestMeters = double.infinity;
      for (final RoadHazard existing in allHazards()) {
        if (existing.type != type) continue;
        final double meters =
            haversineKm(
              existing.latitude,
              existing.longitude,
              latitude,
              longitude,
            ) *
            1000.0;
        if (meters <= radius && meters < nearestMeters) {
          nearestMeters = meters;
          nearest = existing;
        }
      }

      final RoadHazard next;
      if (nearest != null) {
        next = nearest.copyWith(
          confirmations: nearest.confirmations + 1,
          lastSeenAt: seenAt,
          maxSpeedKmh: maxSpeedKmh ?? nearest.maxSpeedKmh,
        );
      } else {
        final String resolvedId =
            id ??
            '${type.name}_${seenAt.toUtc().microsecondsSinceEpoch}_${_idSequence++}';
        next = RoadHazard(
          id: resolvedId,
          type: type,
          latitude: latitude,
          longitude: longitude,
          source: source,
          lastSeenAt: seenAt,
          maxSpeedKmh: maxSpeedKmh,
        );
      }
      await _hazardsBox.put(next.id, next.toMap());
      await _hazardsBox.flush();
      return next;
    });
  }

  /// Inserts or confirms a batch of hazards (e.g. parsed from Overpass).
  Future<List<RoadHazard>> addAll(Iterable<RoadHazard> hazards) async {
    final List<RoadHazard> results = <RoadHazard>[];
    for (final RoadHazard hazard in hazards) {
      results.add(
        await addOrConfirm(
          type: hazard.type,
          latitude: hazard.latitude,
          longitude: hazard.longitude,
          source: hazard.source,
          at: hazard.lastSeenAt,
          id: hazard.id,
          maxSpeedKmh: hazard.maxSpeedKmh,
          dedupRadiusMetersOverride:
              hazard.type == RoadHazardType.speedCamera ? 30.0 : null,
        ),
      );
    }
    return results;
  }

  /// Upserts hazards fetched from the remote PostGIS RPC into Hive.
  ///
  /// Unlike [addOrConfirm], this does not inflate confirmations on repeated
  /// polling. It matches by `remoteId` (or id) first, then by same type within
  /// [dedupRadiusMeters], and preserves the higher confirmation count.
  Future<List<RoadHazard>> upsertRemoteHazards(
    Iterable<RoadHazard> hazards,
  ) {
    return _serialize(() async {
      final List<RoadHazard> results = <RoadHazard>[];
      for (final RoadHazard incoming in hazards) {
        final RoadHazard? existing = _findExistingForRemote(incoming);
        final RoadHazard next;
        if (existing != null) {
          next = existing.copyWith(
            latitude: incoming.latitude,
            longitude: incoming.longitude,
            confirmations: math.max(existing.confirmations, incoming.confirmations),
            lastSeenAt: incoming.lastSeenAt.isAfter(existing.lastSeenAt)
                ? incoming.lastSeenAt
                : existing.lastSeenAt,
            maxSpeedKmh: incoming.maxSpeedKmh ?? existing.maxSpeedKmh,
            remoteId: incoming.remoteId ?? existing.remoteId,
            // Keep local source when it was learned locally; otherwise prefer remote.
            source: existing.source == RoadHazardSource.learnedSensor
                ? existing.source
                : incoming.source,
          );
        } else {
          next = incoming;
        }
        await _hazardsBox.put(next.id, next.toMap());
        results.add(next);
      }
      if (results.isNotEmpty) {
        await _hazardsBox.flush();
      }
      return results;
    });
  }

  /// Marks a local hazard as synced to Supabase by storing its remote id.
  Future<RoadHazard?> markRemoteId({
    required String localId,
    required String remoteId,
  }) {
    return _serialize(() async {
      final RoadHazard? existing = RoadHazard.fromMap(_hazardsBox.get(localId));
      if (existing == null) return null;
      final RoadHazard next = existing.copyWith(remoteId: remoteId);
      await _hazardsBox.put(next.id, next.toMap());
      await _hazardsBox.flush();
      return next;
    });
  }

  /// Returns local auto-detected hazards that have not been synced upward yet.
  List<RoadHazard> pendingUploadHazards() {
    return allHazards().where((RoadHazard hazard) {
      if (hazard.remoteId != null && hazard.remoteId!.isNotEmpty) return false;
      return hazard.source == RoadHazardSource.learnedSensor &&
          (hazard.type == RoadHazardType.speedBump ||
              hazard.type == RoadHazardType.pothole);
    }).toList();
  }

  RoadHazard? _findExistingForRemote(RoadHazard incoming) {
    final RoadHazard? byId = RoadHazard.fromMap(_hazardsBox.get(incoming.id));
    if (byId != null) return byId;
    final String? remoteId = incoming.remoteId;
    RoadHazard? nearest;
    double nearestMeters = double.infinity;
    for (final Object? raw in _hazardsBox.values) {
      final RoadHazard? existing = RoadHazard.fromMap(raw);
      if (existing == null) continue;
      if (remoteId != null &&
          (existing.remoteId == remoteId || existing.id == 'remote_$remoteId')) {
        return existing;
      }
      if (existing.type != incoming.type) continue;
      final double meters =
          haversineKm(
            existing.latitude,
            existing.longitude,
            incoming.latitude,
            incoming.longitude,
          ) *
          1000.0;
      final double radius =
          incoming.type == RoadHazardType.speedCamera ? 30.0 : dedupRadiusMeters;
      if (meters <= radius && meters < nearestMeters) {
        nearestMeters = meters;
        nearest = existing;
      }
    }
    return nearest;
  }

  /// Whether [key] has a cached Overpass tile (including an empty tile, so a
  /// rural area is not re-queried on every fix).
  bool hasCachedTile(String key) => _tilesBox.containsKey(key);

  /// Parsed cached tile contents, or `null` when not cached yet.
  RoadTileData? cachedTile(String key) =>
      RoadTileData.fromMap(_tilesBox.get(key));

  /// Cached road segments for [key] (empty when absent).
  List<RoadSegment> cachedSegmentsForTile(String key) =>
      cachedTile(key)?.segments ?? const <RoadSegment>[];

  /// Persists a fetched Overpass tile.
  Future<void> cacheTile(String key, RoadTileData data) {
    return _serialize(() async {
      await _tilesBox.put(key, data.toMap());
      await _tilesBox.flush();
    });
  }

  /// Closest cached road segment to ([latitude], [longitude]) within
  /// [maxDistanceMeters], searching the surrounding 3×3 tiles.
  RoadSegment? closestSegment(
    double latitude,
    double longitude, {
    double maxDistanceMeters = roadMatchRadiusMeters,
  }) {
    final int latTile = (latitude * tileGridFactor).floor();
    final int lonTile = (longitude * tileGridFactor).floor();
    final Set<String> seenIds = <String>{};
    RoadSegment? best;
    double bestMeters = double.infinity;

    for (int dLat = -1; dLat <= 1; dLat++) {
      for (int dLon = -1; dLon <= 1; dLon++) {
        final String key = '${latTile + dLat}_${lonTile + dLon}';
        if (!_tilesBox.containsKey(key)) continue;
        for (final RoadSegment segment in cachedSegmentsForTile(key)) {
          if (!seenIds.add(segment.id)) continue;
          final double meters = _distanceToPolylineMeters(
            latitude,
            longitude,
            segment.points,
          );
          if (meters < bestMeters) {
            bestMeters = meters;
            best = segment;
          }
        }
      }
    }
    if (best == null || bestMeters > maxDistanceMeters) return null;
    return best;
  }

  /// Localized name of the closest cached road segment (< 35 m), or `null`.
  String? roadNameAt(
    double latitude,
    double longitude, {
    required String languageCode,
  }) {
    final RoadSegment? segment = closestSegment(latitude, longitude);
    return segment?.localizedName(languageCode);
  }

  /// Queues a hazard report for later upload, deduped within 30m by type.
  Future<void> enqueuePendingReport(RoadHazard hazard) async {
    final Box<dynamic>? queue = _pendingReportsBox;
    if (queue == null) return;
    await _serialize(() async {
      final List<_PendingHazardReport> existing = _pendingReports();
      for (int i = 0; i < existing.length; i++) {
        final _PendingHazardReport item = existing[i];
        if (item.hazard.type != hazard.type) continue;
        final double meters = haversineKm(
              item.hazard.latitude,
              item.hazard.longitude,
              hazard.latitude,
              hazard.longitude,
            ) *
            1000.0;
        if (meters <= 30.0) {
          final RoadHazard merged = item.hazard.copyWith(
            confirmations: item.hazard.confirmations + 1,
            lastSeenAt: hazard.lastSeenAt.isAfter(item.hazard.lastSeenAt)
                ? hazard.lastSeenAt
                : item.hazard.lastSeenAt,
            maxSpeedKmh: hazard.maxSpeedKmh ?? item.hazard.maxSpeedKmh,
          );
          await queue.put(item.key, <String, dynamic>{
            ...merged.toMap(),
            'queuedAt': item.queuedAt.toUtc().toIso8601String(),
          });
          await queue.flush();
          return;
        }
      }
      final String key =
          'pending_${hazard.id}_${hazard.lastSeenAt.toUtc().microsecondsSinceEpoch}';
      await queue.put(key, <String, dynamic>{
        ...hazard.toMap(),
        'queuedAt': _clock().toUtc().toIso8601String(),
      });
      await queue.flush();
    });
  }

  List<_PendingHazardReport> _pendingReports() {
    final Box<dynamic>? queue = _pendingReportsBox;
    if (queue == null) return const <_PendingHazardReport>[];
    final List<_PendingHazardReport> reports = <_PendingHazardReport>[];
    for (final dynamic key in queue.keys) {
      final Object? raw = queue.get(key);
      final RoadHazard? hazard = RoadHazard.fromMap(raw);
      if (hazard == null) continue;
      DateTime queuedAt = hazard.lastSeenAt;
      if (raw is Map) {
        final Object? q = raw['queuedAt'];
        if (q is String) {
          queuedAt = DateTime.tryParse(q)?.toUtc() ?? queuedAt;
        }
      }
      reports.add(
        _PendingHazardReport(
          key: key.toString(),
          hazard: hazard,
          queuedAt: queuedAt,
        ),
      );
    }
    reports.sort((a, b) => a.queuedAt.compareTo(b.queuedAt));
    return reports;
  }

  List<RoadHazard> pendingQueuedHazards() {
    return _pendingReports().map((e) => e.hazard).toList(growable: false);
  }

  Future<void> removePendingReportForHazard(String hazardId) async {
    final Box<dynamic>? queue = _pendingReportsBox;
    if (queue == null) return;
    await _serialize(() async {
      final List<dynamic> keysToDelete = <dynamic>[];
      for (final dynamic key in queue.keys) {
        final RoadHazard? hazard = RoadHazard.fromMap(queue.get(key));
        if (hazard?.id == hazardId) {
          keysToDelete.add(key);
        }
      }
      for (final dynamic key in keysToDelete) {
        await queue.delete(key);
      }
      if (keysToDelete.isNotEmpty) await queue.flush();
    });
  }

  /// Prunes stale low-confidence cached hazards older than 30 days.
  Future<int> pruneStaleHazards({Duration maxAge = const Duration(days: 30)}) {
    return _serialize(() async {
      final DateTime cutoff = _clock().subtract(maxAge);
      final List<dynamic> toDelete = <dynamic>[];
      for (final dynamic key in _hazardsBox.keys) {
        final RoadHazard? hazard = RoadHazard.fromMap(_hazardsBox.get(key));
        if (hazard == null) continue;
        if (hazard.confirmations <= 1 && hazard.lastSeenAt.isBefore(cutoff)) {
          toDelete.add(key);
        }
      }
      for (final dynamic key in toDelete) {
        await _hazardsBox.delete(key);
      }
      if (toDelete.isNotEmpty) {
        await _hazardsBox.flush();
      }
      return toDelete.length;
    });
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final Completer<T> completer = Completer<T>();
    _writeTail = _writeTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static double _distanceToPolylineMeters(
    double lat,
    double lon,
    List<RoadPoint> points,
  ) {
    if (points.isEmpty) return double.infinity;
    final double metersPerDegLat = 111320.0;
    final double metersPerDegLon =
        metersPerDegLat * math.cos(lat * math.pi / 180.0).abs();
    double bestSq = double.infinity;
    double ax = 0;
    double ay = 0;
    for (int i = 0; i < points.length; i++) {
      final double bx = (points[i].longitude - lon) * metersPerDegLon;
      final double by = (points[i].latitude - lat) * metersPerDegLat;
      if (i == 0) {
        ax = bx;
        ay = by;
        final double dSq = bx * bx + by * by;
        if (dSq < bestSq) bestSq = dSq;
        continue;
      }
      final double dx = bx - ax;
      final double dy = by - ay;
      final double lengthSq = dx * dx + dy * dy;
      double t = 0;
      if (lengthSq > 0) {
        t = (-(ax * dx + ay * dy) / lengthSq).clamp(0.0, 1.0);
      }
      final double px = ax + t * dx;
      final double py = ay + t * dy;
      final double dSq = px * px + py * py;
      if (dSq < bestSq) bestSq = dSq;
      ax = bx;
      ay = by;
    }
    return math.sqrt(bestSq);
  }
}

class _PendingHazardReport {
  const _PendingHazardReport({
    required this.key,
    required this.hazard,
    required this.queuedAt,
  });

  final String key;
  final RoadHazard hazard;
  final DateTime queuedAt;
}
