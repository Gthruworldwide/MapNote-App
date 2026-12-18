// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/geo_distance.dart';
import '../data/local/road_hazard_repository.dart';
import '../data/models/road_hazard.dart';
import '../data/remote/road_hazard_remote_data_source.dart';

/// Throttled PostGIS hazard sync + offline Hive cache bridge.
///
/// - Pulls nearby hazards via `get_nearby_hazards` RPC (throttled by distance/time).
/// - Upserts remote hazards into Hive so cockpit alerts work offline.
/// - Pushes newly auto-detected speed bumps/potholes upward when authenticated.
class RoadHazardSyncService {
  RoadHazardSyncService({
    required RoadHazardRepository repository,
    RoadHazardRemoteDataSource? remote,
    DateTime Function()? clock,
    this.minQueryInterval = const Duration(seconds: 25),
    this.minQueryDistanceMeters = 400,
    this.radiusMeters = 2000,
  }) : _repository = repository,
       _remote = remote ?? const RoadHazardRemoteDataSource(),
       _clock = clock ?? DateTime.now;

  final RoadHazardRepository _repository;
  final RoadHazardRemoteDataSource _remote;
  final DateTime Function() _clock;

  /// Minimum time between RPC queries while driving.
  final Duration minQueryInterval;

  /// Minimum movement before the next RPC query.
  final double minQueryDistanceMeters;

  /// Radius passed to `get_nearby_hazards`.
  final int radiusMeters;

  DateTime? _lastQueryAt;
  double? _lastQueryLat;
  double? _lastQueryLon;
  bool _fetchInFlight = false;
  bool _uploadInFlight = false;

  /// Fetches nearby hazards when the throttle allows it.
  ///
  /// Returns hazards cached from the RPC, or an empty list when skipped/failed.
  Future<List<RoadHazard>> maybeFetchNearby({
    required double latitude,
    required double longitude,
    bool force = false,
  }) async {
    if (!latitude.isFinite || !longitude.isFinite) return const <RoadHazard>[];
    if (_fetchInFlight) return const <RoadHazard>[];
    final DateTime now = _clock();
    if (!force && !_shouldQuery(now: now, latitude: latitude, longitude: longitude)) {
      return const <RoadHazard>[];
    }

    _fetchInFlight = true;
    try {
      final List<RoadHazard> hazards = await _remote.getNearbyHazards(
        latitude: latitude,
        longitude: longitude,
        radiusMeters: radiusMeters,
      );
      _lastQueryAt = now;
      _lastQueryLat = latitude;
      _lastQueryLon = longitude;
      if (hazards.isEmpty) return const <RoadHazard>[];
      return await _repository.upsertRemoteHazards(hazards);
    } catch (error) {
      debugPrint('RoadHazardSyncService: nearby RPC failed: $error');
      return const <RoadHazard>[];
    } finally {
      _fetchInFlight = false;
    }
  }

  /// Uploads a single newly auto-detected hazard when authenticated.
  Future<void> syncDetectedHazard(RoadHazard hazard) async {
    if (!_isUploadEligible(hazard)) return;
    if (hazard.remoteId != null && hazard.remoteId!.isNotEmpty) return;
    try {
      final String? remoteId = await _remote.uploadHazard(hazard);
      if (remoteId == null || remoteId.isEmpty) return;
      await _repository.markRemoteId(localId: hazard.id, remoteId: remoteId);
    } catch (error) {
      debugPrint('RoadHazardSyncService: hazard upload failed: $error');
    }
  }

  /// Flushes any pending local auto-detected hazards upward.
  Future<void> syncPendingUpward() async {
    if (_uploadInFlight) return;
    _uploadInFlight = true;
    try {
      final List<RoadHazard> pending = _repository.pendingUploadHazards();
      for (final RoadHazard hazard in pending) {
        await syncDetectedHazard(hazard);
      }
    } finally {
      _uploadInFlight = false;
    }
  }

  bool _shouldQuery({
    required DateTime now,
    required double latitude,
    required double longitude,
  }) {
    final DateTime? lastAt = _lastQueryAt;
    final double? lastLat = _lastQueryLat;
    final double? lastLon = _lastQueryLon;
    if (lastAt == null || lastLat == null || lastLon == null) return true;
    final double movedMeters =
        haversineKm(lastLat, lastLon, latitude, longitude) * 1000.0;
    if (movedMeters >= minQueryDistanceMeters) return true;
    return now.difference(lastAt) >= minQueryInterval;
  }

  static bool _isUploadEligible(RoadHazard hazard) {
    return hazard.source == RoadHazardSource.learnedSensor &&
        (hazard.type == RoadHazardType.speedBump ||
            hazard.type == RoadHazardType.pothole);
  }
}
