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
/// - Pushes auto-detected/manual hazard reports via `report_road_hazard` RPC.
/// - Queues reports offline and flushes them when connectivity/session returns.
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
  DateTime? _lastMaintenanceAt;

  /// Fetches nearby hazards when the throttle allows it.
  ///
  /// Returns hazards cached from the RPC, or an empty list when skipped/failed.
  Future<List<RoadHazard>> maybeFetchNearby({
    required double latitude,
    required double longitude,
    bool force = false,
  }) async {
    if (!latitude.isFinite || !longitude.isFinite) return const <RoadHazard>[];
    await _maybeRunMaintenance();
    unawaited(syncPendingUpward());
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

  /// Reports a detected/manual hazard. Queues offline on failure.
  Future<void> syncDetectedHazard(RoadHazard hazard) async {
    if (!_isUploadEligible(hazard)) return;
    if (hazard.remoteId != null && hazard.remoteId!.isNotEmpty) return;
    try {
      final String? remoteId = await _remote.uploadHazard(hazard);
      if (remoteId == null || remoteId.isEmpty) {
        await _repository.enqueuePendingReport(hazard);
        return;
      }
      await _repository.markRemoteId(localId: hazard.id, remoteId: remoteId);
      await _repository.removePendingReportForHazard(hazard.id);
    } catch (error) {
      debugPrint('RoadHazardSyncService: hazard upload queued: $error');
      await _repository.enqueuePendingReport(hazard);
    }
  }

  /// Flushes any pending local hazard reports upward.
  Future<void> syncPendingUpward() async {
    if (_uploadInFlight) return;
    _uploadInFlight = true;
    try {
      final List<RoadHazard> pending = <RoadHazard>[
        ..._repository.pendingQueuedHazards(),
        ..._repository.pendingUploadHazards(),
      ];
      final Set<String> seen = <String>{};
      for (final RoadHazard hazard in pending) {
        final String dedupeKey =
            '${hazard.type.name}:${hazard.latitude.toStringAsFixed(5)}:${hazard.longitude.toStringAsFixed(5)}';
        if (!seen.add(dedupeKey)) {
          await _repository.removePendingReportForHazard(hazard.id);
          continue;
        }
        try {
          final String? remoteId = await _remote.uploadHazard(hazard);
          if (remoteId == null || remoteId.isEmpty) {
            // No active session/connectivity yet; keep queued items.
            continue;
          }
          await _repository.markRemoteId(localId: hazard.id, remoteId: remoteId);
          await _repository.removePendingReportForHazard(hazard.id);
        } catch (error) {
          debugPrint('RoadHazardSyncService: pending upload failed: $error');
          // Keep in queue for next attempt.
        }
      }
    } finally {
      _uploadInFlight = false;
    }
  }

  Future<void> _maybeRunMaintenance() async {
    final DateTime now = _clock();
    final DateTime? last = _lastMaintenanceAt;
    if (last != null && now.difference(last) < const Duration(hours: 12)) {
      return;
    }
    _lastMaintenanceAt = now;
    try {
      await _repository.pruneStaleHazards();
    } catch (error) {
      debugPrint('RoadHazardSyncService: stale prune failed: $error');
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
    return hazard.type == RoadHazardType.speedBump ||
        hazard.type == RoadHazardType.pothole ||
        hazard.type == RoadHazardType.speedCamera;
  }
}
