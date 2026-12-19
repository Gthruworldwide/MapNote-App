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

  /// Reports a hazard via the deduplicating PostGIS RPC.
  ///
  /// Returns the remote row id, or `null` when not authenticated / unavailable.
  Future<String?> uploadHazard(RoadHazard hazard) async {
    final SupabaseClient? client = _resolvedClient;
    if (client == null) return null;
    final User? user = client.auth.currentUser;
    if (user == null) return null;
    final dynamic response = await client.rpc(
      'report_road_hazard',
      params: <String, dynamic>{
        'p_hazard_type': _hazardTypeParam(hazard.type),
        'p_latitude': hazard.latitude,
        'p_longitude': hazard.longitude,
        'p_heading': null,
        'p_max_speed_kmh': hazard.maxSpeedKmh,
      },
    );
    if (response == null) return null;
    final String id = response.toString();
    return id.isEmpty ? null : id;
  }

  static String _hazardTypeParam(RoadHazardType type) {
    switch (type) {
      case RoadHazardType.speedBump:
        return 'speed_bump';
      case RoadHazardType.roundabout:
        return 'roundabout';
      case RoadHazardType.sharpCurve:
        return 'sharp_curve';
      case RoadHazardType.pothole:
        return 'pothole';
      case RoadHazardType.speedCamera:
        return 'speed_camera';
    }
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

}
