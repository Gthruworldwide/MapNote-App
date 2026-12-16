import 'road_hazard.dart';

/// One polyline vertex of a cached road segment.
class RoadPoint {
  const RoadPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  List<double> toList() => <double>[latitude, longitude];

  static RoadPoint? fromList(Object? raw) {
    if (raw is! List || raw.length < 2) return null;
    final Object? lat = raw[0];
    final Object? lon = raw[1];
    if (lat is! num || lon is! num) return null;
    if (!lat.isFinite || !lon.isFinite) return null;
    return RoadPoint(lat.toDouble(), lon.toDouble());
  }
}

/// A named road cached from OpenStreetMap for offline street-name matching.
class RoadSegment {
  const RoadSegment({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.points,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final List<RoadPoint> points;

  /// Best available name for [languageCode] (`ar` → Arabic, otherwise English).
  String? localizedName(String languageCode) {
    final bool arabic = languageCode.toLowerCase().startsWith('ar');
    if (arabic) {
      if (nameAr.trim().isNotEmpty) return nameAr.trim();
      if (nameEn.trim().isNotEmpty) return nameEn.trim();
      return null;
    }
    if (nameEn.trim().isNotEmpty) return nameEn.trim();
    if (nameAr.trim().isNotEmpty) return nameAr.trim();
    return null;
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'nameAr': nameAr,
    'nameEn': nameEn,
    'points': points.map((RoadPoint p) => p.toList()).toList(),
  };

  static RoadSegment? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? nameAr = raw['nameAr'];
    final Object? nameEn = raw['nameEn'];
    final Object? pointsRaw = raw['points'];
    if (id is! String || id.isEmpty) return null;
    if (nameAr is! String || nameEn is! String) return null;
    if (pointsRaw is! List) return null;
    final List<RoadPoint> points = <RoadPoint>[];
    for (final Object? item in pointsRaw) {
      final RoadPoint? point = RoadPoint.fromList(item);
      if (point != null) points.add(point);
    }
    if (points.isEmpty) return null;
    return RoadSegment(
      id: id,
      nameAr: nameAr,
      nameEn: nameEn,
      points: List<RoadPoint>.unmodifiable(points),
    );
  }
}

/// Parsed contents of one cached Overpass grid tile.
class RoadTileData {
  const RoadTileData({
    this.segments = const <RoadSegment>[],
    this.hazards = const <RoadHazard>[],
    this.cachedAt,
  });

  final List<RoadSegment> segments;
  final List<RoadHazard> hazards;
  final DateTime? cachedAt;

  Map<String, dynamic> toMap() => <String, dynamic>{
    if (cachedAt != null) 'cachedAt': cachedAt!.toUtc().toIso8601String(),
    'segments': segments.map((RoadSegment s) => s.toMap()).toList(),
    'hazards': hazards.map((RoadHazard h) => h.toMap()).toList(),
  };

  static RoadTileData? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final List<RoadSegment> segments = <RoadSegment>[];
    final Object? segmentsRaw = raw['segments'];
    if (segmentsRaw is List) {
      for (final Object? item in segmentsRaw) {
        final RoadSegment? segment = RoadSegment.fromMap(item);
        if (segment != null) segments.add(segment);
      }
    }
    final List<RoadHazard> hazards = <RoadHazard>[];
    final Object? hazardsRaw = raw['hazards'];
    if (hazardsRaw is List) {
      for (final Object? item in hazardsRaw) {
        final RoadHazard? hazard = RoadHazard.fromMap(item);
        if (hazard != null) hazards.add(hazard);
      }
    }
    final Object? cachedAtRaw = raw['cachedAt'];
    final DateTime? cachedAt = cachedAtRaw is String
        ? DateTime.tryParse(cachedAtRaw)
        : null;
    return RoadTileData(
      segments: List<RoadSegment>.unmodifiable(segments),
      hazards: List<RoadHazard>.unmodifiable(hazards),
      cachedAt: cachedAt,
    );
  }
}
