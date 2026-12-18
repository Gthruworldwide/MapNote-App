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
    this.remoteId,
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

  /// Supabase row id once this hazard has been synced upward.
  final String? remoteId;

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
    String? remoteId,
    bool clearRemoteId = false,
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
      remoteId: clearRemoteId ? null : (remoteId ?? this.remoteId),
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
    if (remoteId != null && remoteId!.isNotEmpty) 'remoteId': remoteId,
  };

  static RoadHazard? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? idRaw = raw['id'];
    final String id = idRaw?.toString() ?? '';
    final Object? typeRaw = raw['type'] ?? raw['hazard_type'];
    final Object? lat = raw['latitude'] ?? raw['lat'];
    final Object? lon = raw['longitude'] ?? raw['lng'];
    final Object? sourceRaw = raw['source'];
    final Object? seenRaw = raw['lastSeenAt'] ?? raw['updated_at'] ?? raw['created_at'];
    if (id.isEmpty) return null;
    if (lat is! num || lon is! num) return null;
    if (!lat.isFinite || !lon.isFinite) return null;
    final RoadHazardType? type = _parseType(typeRaw);
    if (type == null) return null;
    final RoadHazardSource source = _parseSource(sourceRaw) ?? RoadHazardSource.manual;
    final DateTime? lastSeenAt = seenRaw is String
        ? DateTime.tryParse(seenRaw)
        : (seenRaw is DateTime ? seenRaw : null);
    if (lastSeenAt == null) return null;
    final Object? confirmationsRaw = raw['confirmations'] ?? raw['confidence'];
    final int confirmations = confirmationsRaw is num
        ? confirmationsRaw.toInt()
        : 1;
    final Object? maxSpeedRaw = raw['maxSpeedKmh'] ?? raw['speed_limit_kmh'];
    final int? maxSpeedKmh = maxSpeedRaw is num && maxSpeedRaw.isFinite
        ? maxSpeedRaw.toInt()
        : null;
    final Object? remoteIdRaw = raw['remoteId'] ?? raw['remote_id'];
    final String? remoteId = remoteIdRaw is String && remoteIdRaw.trim().isNotEmpty
        ? remoteIdRaw.trim()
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
      remoteId: remoteId,
    );
  }

  static RoadHazardType? _parseType(Object? raw) {
    if (raw is RoadHazardType) return raw;
    if (raw is! String) return null;
    final String normalized = raw.trim();
    if (normalized.isEmpty) return null;
    for (final RoadHazardType value in RoadHazardType.values) {
      if (value.name == normalized) return value;
    }
    switch (normalized.toLowerCase()) {
      case 'speed_bump':
      case 'speedbump':
      case 'bump':
        return RoadHazardType.speedBump;
      case 'roundabout':
        return RoadHazardType.roundabout;
      case 'sharp_curve':
      case 'sharpcurve':
        return RoadHazardType.sharpCurve;
      case 'pothole':
        return RoadHazardType.pothole;
      case 'speed_camera':
      case 'speedcamera':
      case 'camera':
      case 'radar':
        return RoadHazardType.speedCamera;
    }
    return null;
  }

  static RoadHazardSource? _parseSource(Object? raw) {
    if (raw is RoadHazardSource) return raw;
    if (raw is! String) return null;
    final String normalized = raw.trim();
    if (normalized.isEmpty) return null;
    for (final RoadHazardSource value in RoadHazardSource.values) {
      if (value.name == normalized) return value;
    }
    switch (normalized.toLowerCase()) {
      case 'learned_sensor':
      case 'sensor':
      case 'auto':
        return RoadHazardSource.learnedSensor;
      case 'osm':
      case 'openstreetmap':
        return RoadHazardSource.osm;
      case 'manual':
      case 'community':
      case 'user':
      case 'remote':
        return RoadHazardSource.manual;
    }
    return null;
  }
}
