/// Outlier rejection + exponential smoothing for GPS Doppler speed.
///
/// Phase 2 smooth GPS: raw receiver speed is noisy (urban canyon multipath,
/// indoor drift) and spikes must not leak into driving telemetry. The
/// smoother is deliberately pure Dart — no plugins, no clocks — so every rule
/// is deterministic and unit-testable.
///
/// Rules:
/// - Reject fixes whose accuracy is worse than [maxAccuracyMeters] (25 m).
/// - Reject spikes where `|v_raw - v_prev| / dt > maxAccelMs2` (7.0 m/s²)
///   on fixes less than [spikeWindow] (5 s) apart.
/// - Otherwise blend `v_smooth = alpha * v_raw + (1 - alpha) * v_prev`, with
///   [alpha] = 0.30 (recent weight) and 0.70 carried from the previous smooth.
/// - Snap to `0.0` when the device is stationary (raw speed below
///   [stationarySpeedMs], ≈ 1.5 km/h).
///
/// All public speeds are metres per second; [smoothedKmh] converts.
class SpeedSmoother {
  SpeedSmoother({
    this.maxAccuracyMeters = 25.0,
    this.maxAccelMs2 = 7.0,
    this.spikeWindow = const Duration(seconds: 5),
    this.alpha = 0.30,
    this.stationarySpeedMs = 0.42,
  }) : assert(alpha > 0 && alpha <= 1),
       assert(maxAccuracyMeters > 0),
       assert(maxAccelMs2 > 0);

  /// Fixes reporting a larger horizontal accuracy are discarded outright.
  final double maxAccuracyMeters;

  /// Maximum plausible speed change between two consecutive fixes (m/s²).
  final double maxAccelMs2;

  /// Window inside which [maxAccelMs2] is enforced.
  final Duration spikeWindow;

  /// Weight of the newest raw sample in the EMA (0.30).
  final double alpha;

  /// Raw speeds below this are treated as stationary and snap to zero.
  /// 0.42 m/s ≈ 1.5 km/h, matching the adaptive idle-power threshold.
  final double stationarySpeedMs;

  double? _smoothedMps;
  double? _previousRawMps;
  DateTime? _previousAt;

  /// Last accepted smoothed speed, m/s. `null` before the first valid fix.
  double? get smoothedMps => _smoothedMps;

  /// Last accepted smoothed speed, km/h. `null` before the first valid fix.
  double? get smoothedKmh =>
      _smoothedMps == null ? null : _smoothedMps! * 3.6;

  /// Feeds one raw fix.
  ///
  /// Returns the smoothed speed in m/s, or `null` when the fix was rejected
  /// (poor accuracy or an acceleration spike). A rejected fix leaves the
  /// previous smoothed value and timing untouched, so the next good fix is
  /// judged against the last accepted one.
  double? add({
    required double speedMs,
    required double accuracyMeters,
    required DateTime timestamp,
  }) {
    if (!speedMs.isFinite || speedMs < 0) return null;
    if (!accuracyMeters.isFinite || accuracyMeters > maxAccuracyMeters) {
      return null;
    }

    final double? previousRaw = _previousRawMps;
    final DateTime? previousAt = _previousAt;
    if (previousRaw != null && previousAt != null) {
      final double dtSeconds = timestamp.difference(previousAt).inMilliseconds /
          1000.0;
      if (dtSeconds < 0) return null;
      if (dtSeconds > 0 && dtSeconds < spikeWindow.inSeconds) {
        final double accel = (speedMs - previousRaw).abs() / dtSeconds;
        if (accel > maxAccelMs2) return null;
      }
    }

    final double? previousSmooth = _smoothedMps;
    final double next;
    if (speedMs <= stationarySpeedMs) {
      next = 0.0;
    } else if (previousSmooth == null) {
      // Seed with the first good reading so a steady speed reads "90" right
      // away instead of ramping from zero.
      next = speedMs;
    } else {
      next = alpha * speedMs + (1 - alpha) * previousSmooth;
    }

    _smoothedMps = next;
    _previousRawMps = speedMs;
    _previousAt = timestamp;
    return next;
  }

  /// Clears all history (new trip / new recording session).
  void reset() {
    _smoothedMps = null;
    _previousRawMps = null;
    _previousAt = null;
  }
}
