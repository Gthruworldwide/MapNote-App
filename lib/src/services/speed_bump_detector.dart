import 'dart:async';

import '../data/local/road_hazard_repository.dart';
import '../data/models/road_hazard.dart';
import 'motion_sensor_hub.dart';

/// A GPS coordinate pair returned by a position provider.
typedef RoadPosition = ({double latitude, double longitude});

/// Self-learning Z-axis speed-bump detector.
///
/// Processes high-rate accelerometer samples only while
/// `smoothedSpeedKmh > 12.0`. Gravity is isolated with a low-pass vector
/// estimate:
///
/// ```text
/// a_z = (a · ĝ) - 9.81
/// J_z = |a_{z,t} - a_{z,t-1}| / Δt
/// ```
///
/// A vertical impulse `|a_z| > 3.5 m/s²` followed by an opposite-sign rebound
/// within 150–450 ms records a `RoadHazard(type: speedBump,
/// source: learnedSensor)` at the current GPS position. The repository dedups
/// same-type hazards within 25 m by incrementing confirmations.
class SpeedBumpDetector {
  SpeedBumpDetector({
    required this._repository,
    required this._speedKmhProvider,
    required this._positionProvider,
    DateTime Function()? clock,
    this.onDetected,
  }) : _clock = clock ?? DateTime.now;

  /// Minimum smoothed speed for bump processing.
  static const double speedGateKmh = 12.0;

  /// Minimum vertical acceleration magnitude above 1 g for an impulse.
  static const double impulseThresholdMs2 = 3.5;

  /// Rebound must arrive no sooner than this after the impulse.
  static const Duration minReboundWindow = Duration(milliseconds: 150);

  /// Rebound must arrive no later than this after the impulse.
  static const Duration maxReboundWindow = Duration(milliseconds: 450);

  static const double _gravityAlpha = 0.05;

  final RoadHazardRepository _repository;
  final double Function() _speedKmhProvider;
  final RoadPosition? Function() _positionProvider;
  final DateTime Function() _clock;

  /// Optional listener fired after a learned hazard is persisted/confirmed.
  void Function(RoadHazard hazard)? onDetected;

  final List<RoadHazard> _detected = <RoadHazard>[];
  Future<void> _tail = Future<void>.value();
  DateTime? _lastDetectedAt;

  // Gravity estimate (raw accelerometer axes, includes gravity).
  double? _gx;
  double? _gy;
  double? _gz;

  DateTime? _lastSampleAt;
  double? _lastAz;
  double _lastJerk = 0;

  _PendingImpulse? _pending;

  /// Latest computed vertical jerk magnitude, m/s³ (0 until two samples).
  double get lastVerticalJerk => _lastJerk;

  /// Timestamp of the most recent learned bump trigger, if any.
  DateTime? get lastDetectedAt => _lastDetectedAt;

  /// Bumps learned during this session (single instance, unmodifiable).
  List<RoadHazard> get detected =>
      List<RoadHazard>.unmodifiable(_detected);

  /// Number of learned speed bumps in this session.
  int get detectionCount => _detected.length;

  /// Consumes one raw accelerometer sample. Safe to call on every hub event.
  void observeSample(AccelerometerSample sample) {
    final double ax = sample.x;
    final double ay = sample.y;
    final double azRaw = sample.z;
    if (!ax.isFinite || !ay.isFinite || !azRaw.isFinite) return;

    final double speedKmh = _speedKmhProvider();
    if (!speedKmh.isFinite || speedKmh <= speedGateKmh) {
      _resetTransient();
      return;
    }

    if (_gx == null || _gy == null || _gz == null) {
      _gx = ax;
      _gy = ay;
      _gz = azRaw;
    }
    final double gx = _gx!;
    final double gy = _gy!;
    final double gz = _gz!;
    final double gMag = _sqrt(gx * gx + gy * gy + gz * gz);
    double az = 0;
    if (gMag > 1e-6) {
      final double projection =
          (ax * gx + ay * gy + azRaw * gz) / gMag;
      az = projection - 9.81;
    }

    final DateTime? previousAt = _lastSampleAt;
    if (previousAt != null && _lastAz != null) {
      final double dtSeconds =
          sample.at.difference(previousAt).inMicroseconds / 1e6;
      if (dtSeconds > 0) {
        _lastJerk = (az - _lastAz!).abs() / dtSeconds;
      }
    }
    _lastSampleAt = sample.at;
    _lastAz = az;

    // Update the low-pass gravity estimate after isolating the impulse.
    _gx = gx + (ax - gx) * _gravityAlpha;
    _gy = gy + (ay - gy) * _gravityAlpha;
    _gz = gz + (azRaw - gz) * _gravityAlpha;

    if (az.abs() > impulseThresholdMs2) {
      final int sign = az > 0 ? 1 : -1;
      final _PendingImpulse? pending = _pending;
      if (pending == null) {
        _pending = _PendingImpulse(at: sample.at, sign: sign, peak: az);
      } else {
        final Duration elapsed = sample.at.difference(pending.at);
        if (sign == pending.sign) {
          if (elapsed <= maxReboundWindow) {
            _pending = _PendingImpulse(
              at: pending.at,
              sign: sign,
              peak: az.abs() > pending.peak.abs() ? az : pending.peak,
            );
          } else {
            _pending = _PendingImpulse(at: sample.at, sign: sign, peak: az);
          }
        } else if (elapsed >= minReboundWindow &&
            elapsed <= maxReboundWindow) {
          _pending = null;
          _trigger(sample.at);
        } else if (elapsed > maxReboundWindow) {
          _pending = _PendingImpulse(at: sample.at, sign: sign, peak: az);
        }
        // An opposite kick sooner than 150 ms is suspension/noise; keep the
        // pending impulse so a valid rebound can still complete the pair.
      }
    } else if (_pending != null &&
        sample.at.difference(_pending!.at) > maxReboundWindow) {
      _pending = null;
    }
  }

  /// Records a user-entered hazard (any [RoadHazardType]) with 25 m dedup.
  Future<RoadHazard> recordManualHazard(
    double latitude,
    double longitude,
    RoadHazardType type,
  ) {
    return _repository.addOrConfirm(
      type: type,
      latitude: latitude,
      longitude: longitude,
      source: RoadHazardSource.manual,
      at: _clock(),
    );
  }

  /// Waits for every queued learned-bump persistence write to finish.
  Future<void> flush() => _tail;

  /// Clears transient impulse/gravity state (e.g. when a trip ends).
  void reset() => _resetTransient();

  void _trigger(DateTime at) {
    final RoadPosition? position = _positionProvider();
    if (position == null) return;
    _lastDetectedAt = at;
    final double latitude = position.latitude;
    final double longitude = position.longitude;
    _tail = _tail
        .then((_) async {
          final RoadHazard saved = await _repository.addOrConfirm(
            type: RoadHazardType.speedBump,
            latitude: latitude,
            longitude: longitude,
            source: RoadHazardSource.learnedSensor,
            at: at,
          );
          _detected.add(saved);
          onDetected?.call(saved);
        })
        .catchError((Object _) {
          // Persistence failures must never break the sensor stream.
        });
  }

  void _resetTransient() {
    _pending = null;
    _gx = null;
    _gy = null;
    _gz = null;
    _lastSampleAt = null;
    _lastAz = null;
    _lastJerk = 0;
  }

  static double _sqrt(double value) {
    if (value <= 0) return 0;
    double guess = value;
    // Newton iteration avoids importing dart:math just for sqrt.
    for (int i = 0; i < 12; i++) {
      guess = 0.5 * (guess + value / guess);
    }
    return guess;
  }
}

class _PendingImpulse {
  const _PendingImpulse({
    required this.at,
    required this.sign,
    required this.peak,
  });

  final DateTime at;
  final int sign;
  final double peak;
}
