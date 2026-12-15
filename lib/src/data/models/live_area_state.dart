class LiveAreaState {
  const LiveAreaState({
    required this.areaName,
    required this.emoji,
    required this.arrivedAt,
    required this.latitude,
    required this.longitude,
    required this.lastUpdatedAt,
    this.savedPlaceId,
  });

  final String areaName;
  final String emoji;
  final DateTime arrivedAt;
  final double latitude;
  final double longitude;
  final DateTime lastUpdatedAt;
  final String? savedPlaceId;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'areaName': areaName,
        'emoji': emoji,
        'arrivedAt': arrivedAt.toUtc().toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
        'lastUpdatedAt': lastUpdatedAt.toUtc().toIso8601String(),
        'savedPlaceId': savedPlaceId,
      };

  static LiveAreaState? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Map<String, dynamic> map = Map<String, dynamic>.from(raw);
    final String? areaName = map['areaName'] as String?;
    final String? emoji = map['emoji'] as String?;
    final DateTime? arrivedAt = DateTime.tryParse(map['arrivedAt']?.toString() ?? '');
    final DateTime? lastUpdatedAt = DateTime.tryParse(map['lastUpdatedAt']?.toString() ?? '');
    final double? lat = (map['latitude'] as num?)?.toDouble();
    final double? lon = (map['longitude'] as num?)?.toDouble();
    if (areaName == null || emoji == null || arrivedAt == null || lastUpdatedAt == null || lat == null || lon == null) {
      return null;
    }
    final String? savedPlaceId = map['savedPlaceId'] as String?;
    return LiveAreaState(
      areaName: areaName,
      emoji: emoji,
      arrivedAt: arrivedAt.toUtc(),
      latitude: lat,
      longitude: lon,
      lastUpdatedAt: lastUpdatedAt.toUtc(),
      savedPlaceId: (savedPlaceId == null || savedPlaceId.isEmpty) ? null : savedPlaceId,
    );
  }

  LiveAreaState copyWith({
    String? areaName,
    String? emoji,
    DateTime? arrivedAt,
    double? latitude,
    double? longitude,
    DateTime? lastUpdatedAt,
    String? savedPlaceId,
    bool clearSavedPlaceId = false,
  }) {
    return LiveAreaState(
      areaName: areaName ?? this.areaName,
      emoji: emoji ?? this.emoji,
      arrivedAt: arrivedAt ?? this.arrivedAt,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      savedPlaceId: clearSavedPlaceId ? null : (savedPlaceId ?? this.savedPlaceId),
    );
  }
}
