import 'dart:async';
import 'dart:math' as math;

import '../core/utils/geo_distance.dart';
import '../core/utils/speed_smoother.dart';
import '../data/local/parked_car_store.dart';

/// A live turn maneuver derived from the GPS bearing delta.
enum TurnKind {
  /// Bearing moved clockwise (`+35° … +115°`).
  right,

  /// Bearing moved counter-clockwise (`-35° … -115°`).
  left,

  /// Bearing reversed (`|Δ| ≥ 150°`).
  uTurn,
}

/// Immutable snapshot of the reactive 1-second telemetry surface.
///
/// Every value is consumed through `liveTelemetryProvider` by the dashboard
/// and the upcoming Landscape Driver Cockpit.
class LiveTelemetryState {
  const LiveTelemetryState({
    this.smoothedSpeedKmh = 0,
    this.distanceKm = 0,
    this.drivingScore = 100,
    this.harshBrakeCount = 0,
    this.harshAccelCount = 0,
    this.sharpTurnCount = 0,
    this.uTurnCount = 0,
    this.latestTurn,
    this.turnBearingDeltaDeg = 0,
    this.turnDetectedAt,
    this.congestionIndex = 0,
    this.heavyTraffic = false,
    this.ecoIndex = 1,
    this.forwardAccelMs2 = 0,
    this.parkedCar,
    this.distanceToParkedCarKm,
    this.bearingToParkedCarDeg,
    this.idlePowerSaver = false,
    this.pollingInterval = LiveTelemetryEngine.drivingPollingInterval,
    this.lastFixAt,
    this.latitude,
    this.longitude,
    this.headingDeg,
  });

  /// Smoothed GPS speed, km/h.
  final double smoothedSpeedKmh;

  /// Distance accumulated in this telemetry session, km.
  final double distanceKm;

  /// Fair driving score `100 * exp(-0.15 * weightedEvents / (distanceKm + 1))`.
  final double drivingScore;

  final int harshBrakeCount;
  final int harshAccelCount;
  final int sharpTurnCount;
  final int uTurnCount;

  /// Most recent detected turn (transient — check [turnDetectedAt]).
  final TurnKind? latestTurn;
  final double turnBearingDeltaDeg;
  final DateTime? turnDetectedAt;

  /// `(secondsBelow15Kmh + 1.5 * microStops) / 180` over a 3-minute window.
  final double congestionIndex;

  /// True while the congestion index exceeds 0.65 and the car is driving.
  final bool heavyTraffic;

  /// Eco factor `E_factor` (lower is better; 1.0 is ideal).
  final double ecoIndex;

  /// Positive forward acceleration used by the eco formula, m/s².
  final double forwardAccelMs2;

  /// Last auto-detected parked car (persisted in Hive).
  final ParkedCar? parkedCar;

  /// Live distance / compass bearing from the current fix to [parkedCar].
  final double? distanceToParkedCarKm;
  final double? bearingToParkedCarDeg;

  /// Whether polling has relaxed to [LiveTelemetryEngine.idlePollingInterval].
  final bool idlePowerSaver;

  /// Current recommended GPS request interval (1 s driving, 30 s idle).
  final Duration pollingInterval;

  final DateTime? lastFixAt;

  /// Latest accepted fix coordinate (additive; null before the first fix).
  final double? latitude;
  final double? longitude;

  /// Latest valid GPS heading in degrees `[0, 360)`, when the fix supplied one.
  final double? headingDeg;

  /// Whether [latestTurn] is still fresh enough to show to the driver.
  bool isTurnActiveAt(DateTime now, {Duration ttl = const Duration(seconds: 6)}) {
    final DateTime? at = turnDetectedAt;
    if (latestTurn == null || at == null) return false;
    return now.difference(at).abs() <= ttl;
  }
}

class _SpeedSample {
  const _SpeedSample(this.at, this.kmh);
  final DateTime at;
  final double kmh;
}

class _HeadingSample {
  const _HeadingSample(this.at, this.degrees);
  final DateTime at;
  final double degrees;
}

/// Reactive 1-second GPS + sensor-fusion telemetry engine.
///
/// Pure Dart so every rule is unit-testable without platform channels:
/// - smoothed speed via [SpeedSmoother] (accuracy gate + spike rejection)
/// - fair driving score with harsh brake/accel gating (`< 3 s` fix gap and
///   smoothed speed `≥ 15 km/h`)
/// - live turn / U-turn detection over a 2 s bearing window (+ lateral G)
/// - traffic congestion index over a rolling 3-minute window
/// - eco index `E_factor`
/// - auto-parking after a speed drop (`> 20 → < 1.5 km/h`), 60 s stationary
///   and walking cadence (`1.4–2.2 Hz`), persisted through [ParkedCarStore]
/// - adaptive idle power saver (`< 1.5 km/h` for 2 min → 30 s polling,
///   accelerometer motion snaps back to 1 s)
class LiveTelemetryEngine {
  LiveTelemetryEngine({
    ParkedCarStore? store,
    SpeedSmoother? smoother,
    this.areaNameResolver,
    ParkedCar? initialParkedCar,
  }) : _store = store ?? InMemoryParkedCarStore(),
       smoother = smoother ?? SpeedSmoother(),
       _parkedCar = initialParkedCar;

  static const Duration drivingPollingInterval = Duration(seconds: 1);
  static const Duration idlePollingInterval = Duration(seconds: 30);

  static const double harshAccelThresholdMs2 = 3.0;
  static const double harshBrakeThresholdMs2 = 4.0;
  static const double scoreSpeedGateKmh = 15.0;
  static const Duration scoreFixGap = Duration(seconds: 3);

  static const double turnWindowSeconds = 2.0;
  static const double minLateralG = 0.08;
  static const Duration turnCooldown = Duration(seconds: 4);

  static const Duration congestionWindow = Duration(minutes: 3);
  static const double heavyTrafficThreshold = 0.65;

  static const double idleSpeedThresholdKmh = 1.5;
  static const Duration idleRelaxAfter = Duration(minutes: 2);
  static const double wakeAccelerationMs2 = 0.5;

  static const Duration parkStationaryWindow = Duration(seconds: 60);
  static const double parkFastSpeedKmh = 20.0;
  static const double parkStopSpeedKmh = 1.5;
  static const double walkCadenceMinHz = 1.4;
  static const double walkCadenceMaxHz = 2.2;

  final ParkedCarStore _store;
  final SpeedSmoother smoother;
  final String Function(double latitude, double longitude)? areaNameResolver;

  final StreamController<LiveTelemetryState> _changes =
      StreamController<LiveTelemetryState>.broadcast();

  LiveTelemetryState _state = const LiveTelemetryState();
  ParkedCar? _parkedCar;

  DateTime? _lastAcceptedAt;
  double? _lastLat;
  double? _lastLon;
  double? _lastHeadingDeg;
  double? _prevRawSpeedMs;
  double _distanceKm = 0;

  int _harshBrakes = 0;
  int _harshAccels = 0;
  int _sharpTurns = 0;
  int _uTurns = 0;
  double _weightedEvents = 0;

  final List<_HeadingSample> _headings = <_HeadingSample>[];
  DateTime? _lastTurnAt;
  TurnKind? _latestTurn;
  double _turnDelta = 0;
  DateTime? _turnAt;

  final List<_SpeedSample> _speedSamples = <_SpeedSample>[];
  final List<DateTime> _microStops = <DateTime>[];

  bool _wasFast = false;
  DateTime? _stationarySince;
  bool _walkingWhileStationary = false;
  DateTime? _lastStepSampleAt;

  DateTime? _idleSince;
  bool _idlePowerSaver = false;

  /// Current snapshot (read-only).
  LiveTelemetryState get state => _state;

  /// Broadcast stream of [LiveTelemetryState] updates.
  Stream<LiveTelemetryState> get changes => _changes.stream;

  /// Current recommended GPS polling interval.
  Duration get pollingInterval =>
      _idlePowerSaver ? idlePollingInterval : drivingPollingInterval;

  /// Restores the persisted parked car (called when the provider builds).
  Future<void> restore() async {
    final ParkedCar? stored = await _store.load();
    if (stored == null) return;
    _parkedCar = stored;
    _emitSnapshot();
  }

  /// Consumes one GPS fix and updates all fused telemetry.
  ///
  /// Returns the resulting state; a rejected fix (accuracy > 25 m or an
  /// acceleration spike) leaves every value untouched.
  Future<LiveTelemetryState> observeFix({
    required double latitude,
    required double longitude,
    required double speedKmh,
    required DateTime timestamp,
    double accuracyMeters = 5.0,
    double? headingDeg,
    double? lateralG,
  }) async {
    final double rawSpeedMs = speedKmh / 3.6;
    final double? smoothedMs = smoother.add(
      speedMs: rawSpeedMs,
      accuracyMeters: accuracyMeters,
      timestamp: timestamp,
    );
    if (smoothedMs == null) return _state;

    final double smoothedKmh = smoothedMs * 3.6;
    final DateTime? previousAt = _lastAcceptedAt;
    final double? previousRawMs = _prevRawSpeedMs;

    // --- Acceleration / driving score -----------------------------------
    // Acceleration is measured between accepted *raw* Doppler readings
    // (already spike-filtered to ≤ 7 m/s² by [SpeedSmoother]) while the fair
    // score gate reads the smoothed speed: harsh events only count when the
    // previous fix is `< 3 s` old and `smoothedSpeedKmh ≥ 15.0`.
    double forwardAccel = 0;
    double signedAccel = 0;
    if (previousAt != null && previousRawMs != null) {
      final double dt = timestamp.difference(previousAt).inMilliseconds / 1000.0;
      if (dt > 0 && dt < scoreFixGap.inSeconds) {
        signedAccel = (rawSpeedMs - previousRawMs) / dt;
        forwardAccel = math.max(0, signedAccel);
        if (smoothedKmh >= scoreSpeedGateKmh) {
          if (signedAccel <= -harshBrakeThresholdMs2) {
            _harshBrakes += 1;
            _weightedEvents += 2.0;
          } else if (signedAccel >= harshAccelThresholdMs2) {
            _harshAccels += 1;
            _weightedEvents += 1.5;
          }
        }
      }
    }

    // --- Distance --------------------------------------------------------
    if (_lastLat != null && _lastLon != null) {
      final double stepKm = haversineKm(
        _lastLat!,
        _lastLon!,
        latitude,
        longitude,
      );
      if (stepKm.isFinite && stepKm >= 0) _distanceKm += stepKm;
    }

    // --- Turn / U-turn detection (2 s bearing window + lateral G) -------
    if (headingDeg != null && headingDeg.isFinite) {
      _lastHeadingDeg = headingDeg;
      _headings.add(_HeadingSample(timestamp, headingDeg));
      _headings.removeWhere(
        (h) => timestamp.difference(h.at) > const Duration(seconds: 5),
      );
      _detectTurn(
        timestamp: timestamp,
        smoothedKmh: smoothedKmh,
        lateralG: lateralG,
      );
    } else {
      _lastHeadingDeg = null;
      _headings.removeWhere(
        (h) => timestamp.difference(h.at) > const Duration(seconds: 5),
      );
    }

    // --- Traffic congestion (rolling 3-minute window) --------------------
    _speedSamples.add(_SpeedSample(timestamp, smoothedKmh));
    final DateTime windowStart = timestamp.subtract(congestionWindow);
    _speedSamples.removeWhere((s) => s.at.isBefore(windowStart));
    final _SpeedSample? before = _speedSamples.length >= 2
        ? _speedSamples[_speedSamples.length - 2]
        : null;
    if (before != null &&
        before.kmh >= 5.0 &&
        smoothedKmh < idleSpeedThresholdKmh) {
      _microStops.add(timestamp);
    }
    _microStops.removeWhere((at) => at.isBefore(windowStart));
    final double secondsBelow15 = _secondsBelow15Kmh(windowStart, timestamp);
    final double congestionIndex =
        (secondsBelow15 + 1.5 * _microStops.length) / 180.0;

    // --- Eco index E_factor ----------------------------------------------
    final double over = math.max(0, smoothedKmh - 80).toDouble();
    final double ecoIndex =
        1.0 +
        0.012 * over * over / 100.0 +
        0.35 * math.max(0, forwardAccel);

    // --- Auto-parking ----------------------------------------------------
    await _observeParking(latitude, longitude, smoothedKmh, timestamp);
    final bool parkedNow = _wasFast == false && _stationarySince == null;

    final double score =
        100 * math.exp(-0.15 * _weightedEvents / (_distanceKm + 1.0));

    // --- Adaptive idle power saver ---------------------------------------
    if (smoothedKmh < idleSpeedThresholdKmh) {
      _idleSince ??= timestamp;
      if (!_idlePowerSaver &&
          timestamp.difference(_idleSince!) >= idleRelaxAfter) {
        _idlePowerSaver = true;
      }
    } else {
      _idleSince = null;
      _idlePowerSaver = false;
    }

    _lastAcceptedAt = timestamp;
    _lastLat = latitude;
    _lastLon = longitude;
    _prevRawSpeedMs = rawSpeedMs;

    // Keep the auto-parking idle timer consistent with a stop that is
    // already over: a fresh fast fix clears `_wasFast` only after parking.
    if (!parkedNow && smoothedKmh >= idleSpeedThresholdKmh) {
      _walkingWhileStationary = false;
    }

    _state = _buildState(
      smoothedKmh: smoothedKmh,
      score: score,
      forwardAccel: forwardAccel,
      congestionIndex: congestionIndex,
      heavyTraffic: congestionIndex > heavyTrafficThreshold &&
          smoothedKmh >= idleSpeedThresholdKmh,
      ecoIndex: ecoIndex,
      latitude: latitude,
      longitude: longitude,
      timestamp: timestamp,
    );
    _emit();
    return _state;
  }

  Future<void> _observeParking(
    double latitude,
    double longitude,
    double smoothedKmh,
    DateTime timestamp,
  ) async {
    if (smoothedKmh > parkFastSpeedKmh) {
      _wasFast = true;
      _stationarySince = null;
      _walkingWhileStationary = false;
      return;
    }
    if (!_wasFast) return;
    if (smoothedKmh < parkStopSpeedKmh) {
      _stationarySince ??= timestamp;
      if (timestamp.difference(_stationarySince!) >= parkStationaryWindow &&
          _walkingWhileStationary) {
        await _park(latitude, longitude, timestamp);
      }
    } else {
      // Moving slowly (between stop and fast): not parked.
      _stationarySince = null;
      _walkingWhileStationary = false;
    }
  }

  /// Feeds pedometer deltas so the engine can verify walking cadence.
  Future<void> observeSteps(int steps, DateTime timestamp) async {
    if (steps <= 0) return;
    final DateTime? previous = _lastStepSampleAt;
    _lastStepSampleAt = timestamp;
    if (previous != null) {
      final double dt = timestamp.difference(previous).inMilliseconds / 1000.0;
      if (dt > 0 && dt <= 5.0) {
        final double cadence = steps / dt;
        if (cadence >= walkCadenceMinHz &&
            cadence <= walkCadenceMaxHz &&
            _wasFast &&
            _stationarySince != null) {
          _walkingWhileStationary = true;
        }
      }
    }
    if (_walkingWhileStationary &&
        _wasFast &&
        _stationarySince != null &&
        _lastLat != null &&
        _lastLon != null &&
        timestamp.difference(_stationarySince!) >= parkStationaryWindow) {
      await _park(_lastLat!, _lastLon!, timestamp);
      _state = _buildState(
        smoothedKmh: _state.smoothedSpeedKmh,
        score: _state.drivingScore,
        forwardAccel: _state.forwardAccelMs2,
        congestionIndex: _state.congestionIndex,
        heavyTraffic: _state.heavyTraffic,
        ecoIndex: _state.ecoIndex,
        latitude: _lastLat!,
        longitude: _lastLon!,
        timestamp: timestamp,
      );
      _emit();
    }
  }

  Future<void> _park(
    double latitude,
    double longitude,
    DateTime timestamp,
  ) async {
    final ParkedCar car = ParkedCar(
      latitude: latitude,
      longitude: longitude,
      parkedAt: timestamp,
      areaName: areaNameResolver?.call(latitude, longitude),
    );
    _parkedCar = car;
    _wasFast = false;
    _stationarySince = null;
    _walkingWhileStationary = false;
    await _store.save(car);
  }

  void _detectTurn({
    required DateTime timestamp,
    required double smoothedKmh,
    required double? lateralG,
  }) {
    if (smoothedKmh < scoreSpeedGateKmh) return;
    if (lateralG != null && lateralG.abs() < minLateralG) return;
    final DateTime? lastTurn = _lastTurnAt;
    if (lastTurn != null &&
        timestamp.difference(lastTurn) < turnCooldown) {
      return;
    }
    _HeadingSample? reference;
    for (final _HeadingSample sample in _headings) {
      final double age = timestamp.difference(sample.at).inMilliseconds / 1000.0;
      if (age >= turnWindowSeconds) reference = sample;
    }
    if (reference == null) return;
    final double age =
        timestamp.difference(reference.at).inMilliseconds / 1000.0;
    if (age > 4.0) return;
    final double delta = _normalizeDelta(
      _latestHeadingDegrees() - reference.degrees,
    );
    TurnKind? kind;
    if (delta.abs() >= 150.0) {
      kind = TurnKind.uTurn;
    } else if (delta >= 35.0 && delta <= 115.0) {
      kind = TurnKind.right;
    } else if (delta <= -35.0 && delta >= -115.0) {
      kind = TurnKind.left;
    }
    if (kind == null) return;
    _lastTurnAt = timestamp;
    _latestTurn = kind;
    _turnDelta = delta;
    _turnAt = timestamp;
    if (kind == TurnKind.uTurn) {
      _uTurns += 1;
      _weightedEvents += 1.5;
    } else {
      _sharpTurns += 1;
      _weightedEvents += 1.0;
    }
  }

  double _latestHeadingDegrees() => _headings.last.degrees;

  /// Signed shortest circular delta in `(-180, 180]`.
  static double _normalizeDelta(double degrees) {
    double d = degrees % 360.0;
    if (d > 180.0) d -= 360.0;
    if (d <= -180.0) d += 360.0;
    return d;
  }

  double _secondsBelow15Kmh(DateTime windowStart, DateTime now) {
    double seconds = 0;
    for (int i = 0; i < _speedSamples.length - 1; i++) {
      final _SpeedSample a = _speedSamples[i];
      final _SpeedSample b = _speedSamples[i + 1];
      if (a.kmh >= 15.0) continue;
      final DateTime start = a.at.isBefore(windowStart) ? windowStart : a.at;
      final DateTime end = b.at.isAfter(now) ? now : b.at;
      final int ms = end.difference(start).inMilliseconds;
      if (ms > 0) seconds += ms / 1000.0;
    }
    return seconds;
  }

  /// Feeds linear acceleration (gravity removed). Motion above
  /// [wakeAccelerationMs2] cancels the idle power saver immediately.
  void observeAcceleration({
    required double linearAccelerationMs2,
    DateTime? timestamp,
  }) {
    if (linearAccelerationMs2.abs() <= wakeAccelerationMs2) return;
    final bool changed = _idlePowerSaver || _idleSince != null;
    _idlePowerSaver = false;
    _idleSince = null;
    if (!changed) return;
    _state = _buildState(
      smoothedKmh: _state.smoothedSpeedKmh,
      score: _state.drivingScore,
      forwardAccel: _state.forwardAccelMs2,
      congestionIndex: _state.congestionIndex,
      heavyTraffic: _state.heavyTraffic,
      ecoIndex: _state.ecoIndex,
      latitude: _lastLat ?? 0,
      longitude: _lastLon ?? 0,
      timestamp: timestamp ?? _lastAcceptedAt ?? DateTime.now(),
    );
    _emit();
  }

  LiveTelemetryState _buildState({
    required double smoothedKmh,
    required double score,
    required double forwardAccel,
    required double congestionIndex,
    required bool heavyTraffic,
    required double ecoIndex,
    required double latitude,
    required double longitude,
    required DateTime timestamp,
  }) {
    double? parkedDistanceKm;
    double? parkedBearingDeg;
    final ParkedCar? parked = _parkedCar;
    if (parked != null) {
      parkedDistanceKm = haversineKm(
        latitude,
        longitude,
        parked.latitude,
        parked.longitude,
      );
      parkedBearingDeg = _bearingDegrees(
        latitude,
        longitude,
        parked.latitude,
        parked.longitude,
      );
    }
    return LiveTelemetryState(
      smoothedSpeedKmh: smoothedKmh,
      distanceKm: _distanceKm,
      drivingScore: score,
      harshBrakeCount: _harshBrakes,
      harshAccelCount: _harshAccels,
      sharpTurnCount: _sharpTurns,
      uTurnCount: _uTurns,
      latestTurn: _latestTurn,
      turnBearingDeltaDeg: _turnDelta,
      turnDetectedAt: _turnAt,
      congestionIndex: congestionIndex,
      heavyTraffic: heavyTraffic,
      ecoIndex: ecoIndex,
      forwardAccelMs2: forwardAccel,
      parkedCar: parked,
      distanceToParkedCarKm: parkedDistanceKm,
      bearingToParkedCarDeg: parkedBearingDeg,
      idlePowerSaver: _idlePowerSaver,
      pollingInterval: pollingInterval,
      lastFixAt: timestamp,
      latitude: _lastLat,
      longitude: _lastLon,
      headingDeg: _lastHeadingDeg,
    );
  }

  void _emitSnapshot() {
    _state = _buildState(
      smoothedKmh: _state.smoothedSpeedKmh,
      score: _state.drivingScore,
      forwardAccel: _state.forwardAccelMs2,
      congestionIndex: _state.congestionIndex,
      heavyTraffic: _state.heavyTraffic,
      ecoIndex: _state.ecoIndex,
      latitude: _lastLat ?? _parkedCar?.latitude ?? 0,
      longitude: _lastLon ?? _parkedCar?.longitude ?? 0,
      timestamp: _lastAcceptedAt ?? DateTime.now(),
    );
    _emit();
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(_state);
  }

  /// Initial compass bearing from point A to point B, degrees `[0, 360)`.
  static double _bearingDegrees(double lat1, double lon1, double lat2, double lon2) {
    final double phi1 = lat1 * math.pi / 180;
    final double phi2 = lat2 * math.pi / 180;
    final double dLambda = (lon2 - lon1) * math.pi / 180;
    final double y = math.sin(dLambda) * math.cos(phi2);
    final double x =
        math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(dLambda);
    final double bearing = math.atan2(y, x) * 180 / math.pi;
    return (bearing + 360) % 360;
  }

  Future<void> dispose() async {
    await _changes.close();
  }
}
