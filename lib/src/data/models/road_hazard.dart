/// The kinds of road hazards MapNote stores offline.
enum RoadHazardType {
  /// A speed bump / hump / table.
  speedBump,

  /// A roundabout / traffic circle.
  roundabout,

  /// A sharp curve warning.
  sharpCurve,

  /// A pothole / sharp road depression.
  pothole,

  /// A fixed speed camera / radar.
  speedCamera,
}

/// Where a [RoadHazard] record came from.
enum RoadHazardSource {
  /// Learned automatically from the device accelerometer.
  learnedSensor,

  /// Imported from cached OpenStreetMap tiles.
  osm,

  /// Entered manually by the user.
  manual,
}

/// An offline road hazard persisted in `road_hazards_box`.
class RoadHazard {
  const RoadHazard({
    required this.id,
    required this.type,
    required this.latitude,
    required this.longitude,
    required this.source,
    this.confirmations = 1,
    required this.lastSeenAt,
    this.maxSpeedKmh,
  });

  final String id;
  final RoadHazardType type;
  final double latitude;
  final double longitude;
  final RoadHazardSource source;
  final int confirmations;
  final DateTime lastSeenAt;

  /// Optional posted speed limit for speed cameras (from OSM `maxspeed`).
  final int? maxSpeedKmh;

  RoadHazard copyWith({
    String? id,
    RoadHazardType? type,
    double? latitude,
    double? longitude,
    RoadHazardSource? source,
    int? confirmations,
    DateTime? lastSeenAt,
    int? maxSpeedKmh,
    bool clearMaxSpeedKmh = false,
  }) {
    return RoadHazard(
      id: id ?? this.id,
      type: type ?? this.type,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      source: source ?? this.source,
      confirmations: confirmations ?? this.confirmations,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      maxSpeedKmh: clearMaxSpeedKmh ? null : (maxSpeedKmh ?? this.maxSpeedKmh),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'type': type.name,
    'latitude': latitude,
    'longitude': longitude,
    'source': source.name,
    'confirmations': confirmations,
    'lastSeenAt': lastSeenAt.toUtc().toIso8601String(),
    if (maxSpeedKmh != null) 'maxSpeedKmh': maxSpeedKmh,
  };

  static RoadHazard? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? typeRaw = raw['type'];
    final Object? lat = raw['latitude'];
    final Object? lon = raw['longitude'];
    final Object? sourceRaw = raw['source'];
    final Object? seenRaw = raw['lastSeenAt'];
    if (id is! String || id.isEmpty) return null;
    if (lat is! num || lon is! num) return null;
    if (!lat.isFinite || !lon.isFinite) return null;
    final RoadHazardType? type = _parseType(typeRaw);
    if (type == null) return null;
    final RoadHazardSource? source = _parseSource(sourceRaw);
    if (source == null) return null;
    final DateTime? lastSeenAt = seenRaw is String
        ? DateTime.tryParse(seenRaw)
        : null;
    if (lastSeenAt == null) return null;
    final Object? confirmationsRaw = raw['confirmations'];
    final int confirmations = confirmationsRaw is num
        ? confirmationsRaw.toInt()
        : 1;
    final Object? maxSpeedRaw = raw['maxSpeedKmh'];
    final int? maxSpeedKmh = maxSpeedRaw is num && maxSpeedRaw.isFinite
        ? maxSpeedRaw.toInt()
        : null;
    return RoadHazard(
      id: id,
      type: type,
      latitude: lat.toDouble(),
      longitude: lon.toDouble(),
      source: source,
      confirmations: confirmations < 1 ? 1 : confirmations,
      lastSeenAt: lastSeenAt,
      maxSpeedKmh: maxSpeedKmh,
    );
  }

  static RoadHazardType? _parseType(Object? raw) {
    if (raw is RoadHazardType) return raw;
    if (raw is! String) return null;
    for (final RoadHazardType value in RoadHazardType.values) {
      if (value.name == raw) return value;
    }
    return null;
  }

  static RoadHazardSource? _parseSource(Object? raw) {
    if (raw is RoadHazardSource) return raw;
    if (raw is! String) return null;
    for (final RoadHazardSource value in RoadHazardSource.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}
