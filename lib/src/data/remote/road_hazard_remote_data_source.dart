import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/road_hazard.dart';

/// Supabase remote access for shared road hazards.
///
/// Uses the PostGIS `get_nearby_hazards` RPC for proximity queries and inserts
/// newly auto-detected hazards into `public.road_hazards` when authenticated.
class RoadHazardRemoteDataSource {
  const RoadHazardRemoteDataSource({this._client});

  final SupabaseClient? _client;

  SupabaseClient? get _resolvedClient {
    final SupabaseClient? injected = _client;
    if (injected != null) return injected;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Fetches active hazards within [radiusMeters] of ([latitude], [longitude]).
  ///
  /// Returns an empty list when the RPC fails or Supabase is unavailable.
  Future<List<RoadHazard>> getNearbyHazards({
    required double latitude,
    required double longitude,
    int radiusMeters = 2000,
  }) async {
    final SupabaseClient? client = _resolvedClient;
    if (client == null) return const <RoadHazard>[];
    final dynamic response = await client.rpc(
      'get_nearby_hazards',
      params: <String, dynamic>{
        'user_lat': latitude,
        'user_lng': longitude,
        'radius_meters': radiusMeters,
      },
    );
    if (response is! List) return const <RoadHazard>[];
    final List<RoadHazard> hazards = <RoadHazard>[];
    for (final Object? row in response) {
      final RoadHazard? hazard = _hazardFromRpcRow(row);
      if (hazard != null) hazards.add(hazard);
    }
    return hazards;
  }

  /// Inserts a locally detected hazard into `public.road_hazards`.
  ///
  /// Returns the remote row id, or `null` when not authenticated / unavailable.
  Future<String?> uploadHazard(RoadHazard hazard) async {
    final SupabaseClient? client = _resolvedClient;
    if (client == null) return null;
    final User? user = client.auth.currentUser;
    if (user == null) return null;
    final Map<String, dynamic> payload = <String, dynamic>{
      'hazard_type': hazard.type.name,
      'latitude': hazard.latitude,
      'longitude': hazard.longitude,
      'speed_limit_kmh': hazard.maxSpeedKmh,
      'source': _remoteSource(hazard.source),
      'confidence': hazard.confirmations.clamp(1, 32767),
      'is_active': true,
      'reported_by': user.id,
      'updated_at': hazard.lastSeenAt.toUtc().toIso8601String(),
      'metadata': <String, dynamic>{
        'local_id': hazard.id,
        'app': 'mapnote',
      },
    };
    final dynamic row = await client
        .from('road_hazards')
        .insert(payload)
        .select('id')
        .single();
    if (row is Map) {
      final Object? id = row['id'];
      if (id != null && id.toString().isNotEmpty) return id.toString();
    }
    return null;
  }

  static RoadHazard? _hazardFromRpcRow(Object? row) {
    if (row is! Map) return null;
    final Map<String, dynamic> map = Map<String, dynamic>.from(
      row.map((Object? key, Object? value) => MapEntry(key.toString(), value)),
    );
    final String remoteId = map['id']?.toString() ?? '';
    if (remoteId.isEmpty) return null;
    map['id'] = 'remote_$remoteId';
    map['remoteId'] = remoteId;
    map['type'] = map['type'] ?? map['hazard_type'];
    map['lastSeenAt'] =
        map['lastSeenAt'] ?? map['updated_at'] ?? map['created_at'];
    map['confirmations'] = map['confirmations'] ?? map['confidence'];
    map['maxSpeedKmh'] = map['maxSpeedKmh'] ?? map['speed_limit_kmh'];
    return RoadHazard.fromMap(map);
  }

  static String _remoteSource(RoadHazardSource source) {
    switch (source) {
      case RoadHazardSource.learnedSensor:
        return 'learned_sensor';
      case RoadHazardSource.osm:
        return 'osm';
      case RoadHazardSource.manual:
        return 'manual';
    }
  }
}
