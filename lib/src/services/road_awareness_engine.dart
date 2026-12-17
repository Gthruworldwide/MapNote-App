import 'dart:async';
import 'dart:math' as math;

import '../core/utils/geo_distance.dart';
import '../core/utils/place_emoji_resolver.dart';
import '../data/local/road_hazard_repository.dart';
import '../data/models/place.dart';
import '../data/models/road_hazard.dart';
import 'motion_sensor_hub.dart';
import 'osm_road_enricher_service.dart';

/// The kinds of forward-awareness alerts surfaced by [RoadAwarenessEngine].
enum RoadAlertType {
  speedBump,
  roundabout,
  savedPlace,
  fatigue,
  pothole,
  speedCamera,
}

/// One forward-awareness alert with the data the UI needs to localize it.
class RoadAlert {
  const RoadAlert({
    required this.type,
    required this.distanceMeters,
    required this.at,
    this.targetId,
    this.placeId,
    this.placeName,
    this.placeEmoji,
  });

  final RoadAlertType type;
  final double distanceMeters;
  final DateTime at;
  final String? targetId;
  final String? placeId;
  final String? placeName;
  final String? placeEmoji;
}

/// Reactive snapshot exposed through `roadAwarenessProvider`.
class RoadAwarenessState {
  const RoadAwarenessState({
    this.currentRoadName,
    this.latitude,
    this.longitude,
    this.speedKmh = 0,
    this.headingDeg,
    this.lookAheadMeters = 0,
    this.activeAlert,
    this.activeSpeedCameraAlert,
    this.alerts = const <RoadAlert>[],
    this.fatigueIndex = 0,
    this.continuousDriveMinutes = 0,
    this.suddenSteeringCorrections = 0,
  });

  /// Cached offline road name at the current position (locale-aware).
  final String? currentRoadName;

  final double? latitude;
  final double? longitude;
  final double speedKmh;
  final double? headingDeg;

  /// Current dynamic look-ahead distance:
  /// `clamp(speedMs * 4.5, 40.0, 150.0)`.
  final double lookAheadMeters;

  /// Alert triggered by the most recent fix (or gyro correction); `null` when
  /// nothing new triggered on that event.
  final RoadAlert? activeAlert;

  /// Nearest speed-camera alert in the forward cone (within 400m), when any.
  final RoadAlert? activeSpeedCameraAlert;

  /// Recent alert history, oldest-first (bounded to 50 entries).
  final List<RoadAlert> alerts;

  /// `S_fatigue = (driveMinutes / 90.0) * (1.0 + suddenCorrections / 10.0)`.
  final double fatigueIndex;

  /// Continuous high-speed (> 75 km/h) driving time in minutes.
  final double continuousDriveMinutes;

  /// Sudden steering corrections (`|ω_z| ≥ 0.35 rad/s`) in this stretch.
  final int suddenSteeringCorrections;
}

/// Forward look-ahead road awareness engine.
///
/// Pure Dart and fully offline-first. It consumes the 1 Hz fused GPS fix,
/// cached OSM road segments/hazards, saved places and the gyroscope feed.
class RoadAwarenessEngine {
  RoadAwarenessEngine({
    required this._repository,
    required this._enricher,
    this._savedPlaces,
    this._onChime,
    DateTime Function()? clock,
    String languageCode = 'en',
  }) : _clock = clock ?? DateTime.now,
       _languageCode = languageCode.isEmpty ? 'en' : languageCode {
    _enricherSubscription = _enricher.changes.listen((_) {
      _refreshRoadName(emit: true);
    });
  }

  static const double minLookAheadMeters = 40.0;
  static const double maxLookAheadMeters = 150.0;
  static const double lookAheadSeconds = 4.5;
  static const double headingConeDegrees = 25.0;
  static const double savedPlaceRadarMeters = 1500.0;
  static const double speedCameraRadarMeters = 400.0;
  static const Duration targetCooldown = Duration(seconds: 60);
  static const double fatigueSpeedThresholdKmh = 75.0;
  static const double steeringCorrectionThresholdRadS = 0.35;
  static const Duration steeringCorrectionDebounce = Duration(milliseconds: 200);
  static const int maxAlertHistory = 50;

  final RoadHazardRepository _repository;
  final OsmRoadEnricherService _enricher;
  final List<Place> Function()? _savedPlaces;
  final void Function()? _onChime;
  final DateTime Function() _clock;

  final StreamController<RoadAwarenessState> _changes =
      StreamController<RoadAwarenessState>.broadcast();
  late final StreamSubscription<void> _enricherSubscription;

  RoadAwarenessState _state = const RoadAwarenessState();
  String _languageCode;

  double? _lastLat;
  double? _lastLon;
  DateTime? _lastFixAt;
  double? _lastFixSpeedKmh;
  double? _headingDeg;

  final Map<String, DateTime> _lastAlertAt = <String, DateTime>{};
  final List<RoadAlert> _alerts = <RoadAlert>[];

  double _highSpeedDriveSeconds = 0;
  int _suddenCorrections = 0;
  bool _fatigueAlerted = false;
  DateTime? _lastCorrectionAt;

  RoadAwarenessState get state => _state;
  Stream<RoadAwarenessState> get changes => _changes.stream;
  String get languageCode => _languageCode;

  /// Computes the fatigue index from elapsed high-speed driving and steering
  /// corrections.
  static double fatigueIndexFor({
    required double driveMinutes,
    required int suddenCorrections,
  }) {
    if (driveMinutes <= 0 || driveMinutes.isNaN) return 0;
    return (driveMinutes / 90.0) * (1.0 + suddenCorrections / 10.0);
  }

  /// Dynamic look-ahead distance in metres for [speedKmh].
  static double lookAheadMetersFor(double speedKmh) {
    if (!speedKmh.isFinite || speedKmh <= 0) return minLookAheadMeters;
    final double speedMs = speedKmh / 3.6;
    return (speedMs * lookAheadSeconds).clamp(
      minLookAheadMeters,
      maxLookAheadMeters,
    );
  }

  /// Updates the language used to resolve [RoadAwarenessState.currentRoadName]
  /// (`ar` → Arabic, `en` → English).
  void setLanguageCode(String code) {
    final String next = code.trim().isEmpty
        ? 'en'
        : code.trim().toLowerCase();
    if (next == _languageCode) return;
    _languageCode = next;
    _refreshRoadName(emit: true, force: true);
  }

  /// Consumes one accepted GPS fix (with the smoothed speed).
  void observeFix({
    required double latitude,
    required double longitude,
    required double speedKmh,
    double? headingDeg,
    DateTime? timestamp,
  }) {
    if (!latitude.isFinite || !longitude.isFinite) return;
    if (!speedKmh.isFinite || speedKmh < 0) return;
    final DateTime at = timestamp ?? _clock();

    final double? previousLat = _lastLat;
    final double? previousLon = _lastLon;
    final DateTime? previousAt = _lastFixAt;
    final double? previousSpeed = _lastFixSpeedKmh;

    double? resolvedHeading;
    if (headingDeg != null && headingDeg.isFinite) {
      resolvedHeading = _normalizeDeg(headingDeg);
    } else if (previousLat != null && previousLon != null) {
      final double movedMeters =
          haversineKm(previousLat, previousLon, latitude, longitude) * 1000.0;
      if (movedMeters >= 1.0) {
        resolvedHeading = _bearingDegrees(
          previousLat,
          previousLon,
          latitude,
          longitude,
        );
      }
    }
    resolvedHeading ??= _headingDeg;

    // --- Continuous high-speed driving & fatigue -------------------------
    RoadAlert? fatigueAlert;
    if (speedKmh > fatigueSpeedThresholdKmh) {
      if (previousAt != null &&
          previousSpeed != null &&
          previousSpeed > fatigueSpeedThresholdKmh) {
        final double dtSeconds =
            at.difference(previousAt).inMicroseconds / 1e6;
        if (dtSeconds > 0) _highSpeedDriveSeconds += dtSeconds;
      }
      final double index = _currentFatigueIndex;
      if (index >= 1.0 && !_fatigueAlerted) {
        _fatigueAlerted = true;
        fatigueAlert = RoadAlert(
          type: RoadAlertType.fatigue,
          distanceMeters: 0,
          at: at,
        );
      }
    } else {
      _highSpeedDriveSeconds = 0;
      _suddenCorrections = 0;
      _fatigueAlerted = false;
      _lastCorrectionAt = null;
    }

    _lastLat = latitude;
    _lastLon = longitude;
    _lastFixAt = at;
    _lastFixSpeedKmh = speedKmh;
    _headingDeg = resolvedHeading;

    final double lookAheadMeters = lookAheadMetersFor(speedKmh);
    final String? roadName = _enricher.currentRoadName(
      latitude,
      longitude,
      languageCode: _languageCode,
    );
    // Headless background enrichment: silently no-ops when offline/cached.
    unawaited(_enricher.ensureTileFor(latitude, longitude));

    RoadAlert? hazardAlert;
    RoadAlert? cameraAlert;
    if (resolvedHeading != null) {
      hazardAlert = _detectHazardAhead(
        latitude: latitude,
        longitude: longitude,
        headingDeg: resolvedHeading,
        lookAheadMeters: lookAheadMeters,
        at: at,
      );
      cameraAlert = _detectSpeedCameraAhead(
        latitude: latitude,
        longitude: longitude,
        headingDeg: resolvedHeading,
        at: at,
      );
      // If the nearest hazard is already the camera, keep references consistent.
      if (hazardAlert?.type == RoadAlertType.speedCamera) {
        cameraAlert = hazardAlert;
      }
    }

    RoadAlert? placeAlert;
    if (resolvedHeading != null) {
      placeAlert = _detectSavedPlaceAhead(
        latitude: latitude,
        longitude: longitude,
        headingDeg: resolvedHeading,
        at: at,
      );
    }

    final List<RoadAlert> triggered = <RoadAlert>[
      ?placeAlert,
      ?fatigueAlert,
      ?hazardAlert,
      if (cameraAlert != null && cameraAlert.targetId != hazardAlert?.targetId)
        cameraAlert,
    ];
    for (final RoadAlert alert in triggered) {
      _alerts.add(alert);
    }
    while (_alerts.length > maxAlertHistory) {
      _alerts.removeAt(0);
    }
    if (hazardAlert != null) {
      if (hazardAlert.targetId != null) {
        _lastAlertAt['hazard:${hazardAlert.targetId}'] = at;
      }
    }
    if (cameraAlert != null && cameraAlert.targetId != null) {
      _lastAlertAt['hazard:${cameraAlert.targetId}'] = at;
    }
    if (placeAlert != null) {
      if (placeAlert.placeId != null) {
        _lastAlertAt['place:${placeAlert.placeId}'] = at;
      }
    }

    final RoadAlert? primary = hazardAlert ?? fatigueAlert ?? placeAlert;
    if (fatigueAlert != null || hazardAlert != null || cameraAlert != null) {
      _playChime();
    }

    _state = RoadAwarenessState(
      currentRoadName: roadName,
      latitude: latitude,
      longitude: longitude,
      speedKmh: speedKmh,
      headingDeg: resolvedHeading,
      lookAheadMeters: lookAheadMeters,
      activeAlert: primary,
      activeSpeedCameraAlert: cameraAlert,
      alerts: List<RoadAlert>.unmodifiable(_alerts),
      fatigueIndex: _currentFatigueIndex,
      continuousDriveMinutes: _highSpeedDriveSeconds / 60.0,
      suddenSteeringCorrections: _suddenCorrections,
    );
    _emit();
  }

  /// Persists a user-tagged hazard (e.g. a manual speed bump / camera) at the
  /// given coordinates. Deduplication is handled by the repository.
  Future<RoadHazard> recordManualHazard(
    double latitude,
    double longitude,
    RoadHazardType type, {
    double? dedupRadiusMetersOverride,
    int? maxSpeedKmh,
  }) {
    return _repository.addOrConfirm(
      type: type,
      latitude: latitude,
      longitude: longitude,
      source: RoadHazardSource.manual,
      at: _clock(),
      dedupRadiusMetersOverride: dedupRadiusMetersOverride,
      maxSpeedKmh: maxSpeedKmh,
    );
  }

  /// Consumes one gyroscope sample for sudden steering corrections (`ω_z`).
  void observeGyroscope(GyroscopeSample sample) {
    final double omegaZ = sample.z;
    if (!omegaZ.isFinite) return;
    if (_state.speedKmh <= fatigueSpeedThresholdKmh) return;
    if (omegaZ.abs() < steeringCorrectionThresholdRadS) return;
    final DateTime? previous = _lastCorrectionAt;
    if (previous != null &&
        sample.at.difference(previous) < steeringCorrectionDebounce) {
      return;
    }
    _lastCorrectionAt = sample.at;
    _suddenCorrections += 1;
    final double index = _currentFatigueIndex;
    RoadAlert? fatigueAlert;
    if (index >= 1.0 && !_fatigueAlerted) {
      _fatigueAlerted = true;
      fatigueAlert = RoadAlert(
        type: RoadAlertType.fatigue,
        distanceMeters: 0,
        at: sample.at,
      );
      _alerts.add(fatigueAlert);
      while (_alerts.length > maxAlertHistory) {
        _alerts.removeAt(0);
      }
      _playChime();
    }
    _state = RoadAwarenessState(
      currentRoadName: _state.currentRoadName,
      latitude: _state.latitude,
      longitude: _state.longitude,
      speedKmh: _state.speedKmh,
      headingDeg: _state.headingDeg,
      lookAheadMeters: _state.lookAheadMeters,
      activeAlert: fatigueAlert ?? _state.activeAlert,
      activeSpeedCameraAlert: _state.activeSpeedCameraAlert,
      alerts: List<RoadAlert>.unmodifiable(_alerts),
      fatigueIndex: index,
      continuousDriveMinutes: _highSpeedDriveSeconds / 60.0,
      suddenSteeringCorrections: _suddenCorrections,
    );
    _emit();
  }

  double get _currentFatigueIndex => fatigueIndexFor(
    driveMinutes: _highSpeedDriveSeconds / 60.0,
    suddenCorrections: _suddenCorrections,
  );

  RoadAlert? _detectHazardAhead({
    required double latitude,
    required double longitude,
    required double headingDeg,
    required double lookAheadMeters,
    required DateTime at,
  }) {
    RoadAlert? nearestAlert;
    double nearestMeters = double.infinity;
    for (final RoadHazard hazard in _repository.allHazards()) {
      final RoadAlertType? alertType = switch (hazard.type) {
        RoadHazardType.speedBump => RoadAlertType.speedBump,
        RoadHazardType.roundabout => RoadAlertType.roundabout,
        RoadHazardType.pothole => RoadAlertType.pothole,
        RoadHazardType.speedCamera => RoadAlertType.speedCamera,
        RoadHazardType.sharpCurve => null,
      };
      if (alertType == null) continue;
      final double maxDistance = hazard.type == RoadHazardType.speedCamera
          ? speedCameraRadarMeters
          : lookAheadMeters;
      final double meters =
          haversineKm(
            latitude,
            longitude,
            hazard.latitude,
            hazard.longitude,
          ) *
          1000.0;
      if (meters <= 3.0 || meters > maxDistance) continue;
      final double targetBearing = _bearingDegrees(
        latitude,
        longitude,
        hazard.latitude,
        hazard.longitude,
      );
      final double delta = _wrapDegrees(targetBearing - headingDeg).abs();
      if (delta > headingConeDegrees) continue;
      if (!_isCooledDown('hazard:${hazard.id}', at)) continue;
      if (meters < nearestMeters) {
        nearestMeters = meters;
        nearestAlert = RoadAlert(
          type: alertType,
          distanceMeters: meters,
          at: at,
          targetId: hazard.id,
        );
      }
    }
    return nearestAlert;
  }

  RoadAlert? _detectSpeedCameraAhead({
    required double latitude,
    required double longitude,
    required double headingDeg,
    required DateTime at,
  }) {
    RoadAlert? nearestAlert;
    double nearestMeters = double.infinity;
    for (final RoadHazard hazard in _repository.allHazards()) {
      if (hazard.type != RoadHazardType.speedCamera) continue;
      final double meters =
          haversineKm(
            latitude,
            longitude,
            hazard.latitude,
            hazard.longitude,
          ) *
          1000.0;
      if (meters <= 3.0 || meters > speedCameraRadarMeters) continue;
      final double targetBearing = _bearingDegrees(
        latitude,
        longitude,
        hazard.latitude,
        hazard.longitude,
      );
      final double delta = _wrapDegrees(targetBearing - headingDeg).abs();
      if (delta > headingConeDegrees) continue;
      if (!_isCooledDown('hazard:${hazard.id}', at)) continue;
      if (meters < nearestMeters) {
        nearestMeters = meters;
        nearestAlert = RoadAlert(
          type: RoadAlertType.speedCamera,
          distanceMeters: meters,
          at: at,
          targetId: hazard.id,
        );
      }
    }
    return nearestAlert;
  }

  RoadAlert? _detectSavedPlaceAhead({
    required double latitude,
    required double longitude,
    required double headingDeg,
    required DateTime at,
  }) {
    final List<Place> places = _savedPlaces?.call() ?? const <Place>[];
    RoadAlert? nearestAlert;
    double nearestMeters = double.infinity;
    for (final Place place in places) {
      if (place.isDeleted ||
          place.isHidden ||
          place.isLocked ||
          place.isVaulted) {
        continue;
      }
      if (!place.latitude.isFinite || !place.longitude.isFinite) continue;
      final double meters =
          haversineKm(
            latitude,
            longitude,
            place.latitude,
            place.longitude,
          ) *
          1000.0;
      if (meters <= 3.0 || meters > savedPlaceRadarMeters) continue;
      final double targetBearing = _bearingDegrees(
        latitude,
        longitude,
        place.latitude,
        place.longitude,
      );
      final double delta = _wrapDegrees(targetBearing - headingDeg).abs();
      if (delta > headingConeDegrees) continue;
      if (!_isCooledDown('place:${place.id}', at)) continue;
      if (meters < nearestMeters) {
        nearestMeters = meters;
        nearestAlert = RoadAlert(
          type: RoadAlertType.savedPlace,
          distanceMeters: meters,
          at: at,
          placeId: place.id,
          placeName: place.name,
          placeEmoji: PlaceEmojiResolver.resolve(place),
        );
      }
    }
    return nearestAlert;
  }

  bool _isCooledDown(String key, DateTime at) {
    final DateTime? last = _lastAlertAt[key];
    if (last == null) return true;
    return at.difference(last).abs() >= targetCooldown;
  }

  void _refreshRoadName({required bool emit, bool force = false}) {
    final double? lat = _lastLat;
    final double? lon = _lastLon;
    if (lat == null || lon == null) return;
    final String? roadName = _enricher.currentRoadName(
      lat,
      lon,
      languageCode: _languageCode,
    );
    if (!force && roadName == _state.currentRoadName) return;
    if (roadName == _state.currentRoadName && !force) return;
    _state = RoadAwarenessState(
      currentRoadName: roadName,
      latitude: _state.latitude,
      longitude: _state.longitude,
      speedKmh: _state.speedKmh,
      headingDeg: _state.headingDeg,
      lookAheadMeters: _state.lookAheadMeters,
      activeAlert: _state.activeAlert,
      activeSpeedCameraAlert: _state.activeSpeedCameraAlert,
      alerts: _state.alerts,
      fatigueIndex: _state.fatigueIndex,
      continuousDriveMinutes: _state.continuousDriveMinutes,
      suddenSteeringCorrections: _state.suddenSteeringCorrections,
    );
    if (emit) _emit();
  }

  void _playChime() {
    try {
      _onChime?.call();
    } catch (_) {
      // Non-blocking and best-effort.
    }
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(_state);
  }

  Future<void> dispose() async {
    await _enricherSubscription.cancel();
    if (!_changes.isClosed) await _changes.close();
  }

  /// Shortest signed circular difference in `(-180, 180]`.
  static double _wrapDegrees(double degrees) {
    double d = degrees % 360.0;
    if (d > 180.0) d -= 360.0;
    if (d <= -180.0) d += 360.0;
    return d;
  }

  static double _normalizeDeg(double degrees) => _wrapDegrees(degrees) < 0
      ? _wrapDegrees(degrees) + 360.0
      : _wrapDegrees(degrees);

  /// Initial compass bearing from point A to point B, degrees `[0, 360)`.
  static double _bearingDegrees(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final double phi1 = lat1 * math.pi / 180.0;
    final double phi2 = lat2 * math.pi / 180.0;
    final double dLambda = (lon2 - lon1) * math.pi / 180.0;
    final double y = math.sin(dLambda) * math.cos(phi2);
    final double x =
        math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(dLambda);
    final double bearing = math.atan2(y, x) * 180.0 / math.pi;
    return (bearing + 360.0) % 360.0;
  }
}
