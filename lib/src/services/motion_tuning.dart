import 'dart:math' as math;

import '../core/utils/geo_distance.dart' as geo;

/// The single, dependency-free home for AutoMotion's numeric calibration.
///
/// Everything here is pure Dart: thresholds, score-curve constants, short
/// helpers and the inclusive history windows. No plugin, no Hive, no clocks and
/// no platform channels. The profiler, the scorer, the daily engine and the
/// history store all read their numbers from here so the same maneuver means
/// the same thing in every surface and test.
///
/// Privacy: these helpers only see scalars and timestamps. They never receive
/// coordinates, place names or user content.
abstract final class MotionTuning {
  // --- Driving score -------------------------------------------------------

  /// Percentage debits for one maneuver of each kind.
  ///
  /// Braking and potholes cost more than a turn: a turn is a fact of the road,
  /// while a hard brake is usually a reaction to speed carried into a hazard.
  /// A pothole is not the driver's fault, but it is a road-surface hazard worth
  /// surfacing, so it is priced with the road, not the driver.
  static const double brakingCost = 6;
  static const double accelerationCost = 5;
  static const double potholeCost = 4;
  static const double turnCost = 3;
  static const double bumpCost = 2;

  /// Score ladder boundaries, inclusive lower bounds.
  static const int scoreExcellentMin = 85;
  static const int scoreGoodMin = 70;
  static const int scoreFairMin = 50;

  /// Never return 0: a zero reads as "broken", and even a dreadful trip
  /// deserves a floor to improve from.
  static const int scoreFloor = 5;

  /// Floor for distance normalization. A single event in 200 m must not score
  /// like the same event in 20 m, but very short trips need a sane baseline.
  static const double scoreReferenceKm = 2;

  /// Maximum asymptotic debit and the exponential curve's softness.
  ///
  /// A larger [scoreCurveScale] spreads the fall across a wider range of
  /// events/km: moderate trips lose points steadily instead of dropping
  /// straight to the floor. The asymptote ([scoreMaxDebit] above the floor)
  /// still makes truly punishing trips converge on [scoreFloor].
  static const double scoreMaxDebit = 96;
  static const double scoreCurveScale = 40;

  // --- Maneuver detection --------------------------------------------------

  /// Forward acceleration (m/s²) above which a sustained climb is harsh.
  /// ~0.35 g, the common telematics boundary for an aggressive launch.
  static const double harshAccelerationMps2 = 3.5;

  /// Deceleration (m/s²) beyond which a sustained drop is hard braking.
  /// ~0.4 g, slightly stricter because traffic forces harder slows.
  static const double harshBrakingMps2 = 4;

  /// A speed estimate must stay beyond a threshold this long to count.
  static const Duration minEventDuration = Duration(seconds: 1);

  /// Back-to-back maneuvers closer together are reported as one.
  static const Duration eventCooldown = Duration(seconds: 10);

  /// Overlapping classifier windows closer together than this are the same
  /// maneuver. Kept here (rather than in the isolate) so every cooldown uses
  /// the same symmetric [MotionMath.cooldownAllows] check.
  static const Duration classifierDedupeWindow = Duration(seconds: 2);

  /// Speed deltas closer together only amplify Doppler noise.
  static const Duration minSpeedGap = Duration(milliseconds: 300);

  /// Speed deltas further apart cannot be attributed to one maneuver.
  static const Duration maxSpeedGap = Duration(seconds: 10);

  /// Below this sample window an average speed is meaningless: sub-second GPS
  /// jitter can imply thousands of km/h. Both tracker and classifier use it.
  static const Duration minSpeedSampleWindow = Duration(seconds: 1);

  /// EMA weight of the newest signed speed delta.
  static const double accelEmaAlpha = 0.5;

  /// Residual RMS (m/s²) confirming that the accelerometer saw real dynamics.
  static const double movingVarianceRms = 0.28;

  /// Number of residual samples in the variance window.
  static const int varianceWindowSamples = 32;

  // --- Measurement ---------------------------------------------------------

  /// Speeds below this are treated as stationary noise, not slow travel.
  /// Suppresses phantom distance from GPS jitter while a phone is parked.
  static const double stationarySpeedDeadbandKmh = 1.5;

  /// A fix-to-fix movement shorter than this is too small to trust as travel.
  /// The tracker still applies the stricter geometric/accuracy gate below.
  static const int minTrackStepMeters = 3;

  /// A movement below this is within typical parked-phone GPS wander. Used
  /// with [gpsJitterAccuracyFactor] as a Doppler-independent stationary anchor.
  static const double stationaryJitterMeters = 9;

  /// A step no larger than this multiple of the reported horizontal accuracy
  /// is indistinguishable from position noise, even when Doppler says 2 km/h.
  static const double gpsJitterAccuracyFactor = 2;

  /// Ceiling for any accepted speed. Shared by the tracker and history so a
  /// corrupt fix cannot become a 500 km/h maneuver in one surface but not
  /// another.
  static const double maxPlausibleSpeedKmh = 180;

  /// Restore bounds for one local calendar day. A corrupt Hive value above
  /// these is a glitch, not a 1,000,000 km drive: reject it at the boundary so
  /// it cannot poison history totals or 7/30-day cards.
  static const double maxDailyDistanceKm = 500;
  static const int maxDailyModeDurationSeconds = 24 * 60 * 60;

  // --- Calm-driving recovery ------------------------------------------------

  /// No recovery is credited until the driver has been calm this long. A single
  /// harsh event therefore cannot be "waited out" instantly.
  static const Duration calmRecoveryStart = Duration(seconds: 30);

  /// Time and distance at which calm driving has earned the full credit.
  /// Both must elapse: idling in traffic must not repair a score on its own.
  static const Duration calmRecoveryFull = Duration(minutes: 3);
  static const double calmRecoveryFullKm = 3;

  /// Maximum number of points calm driving may restore to a damaged score.
  /// The score never exceeds 100, so the available headroom is a hard cap.
  static const int calmRecoveryMaxCredit = 20;
}

/// Pure numeric helpers shared by the profiler, scorer and history store.
abstract final class MotionMath {
  /// Scores a pre-computed maneuver [rawDebit] over [distanceKm].
  ///
  /// The curve is distance-normalized and exponential:
  /// `100 − maxDebit·(1 − exp(−(debit / max(distance, referenceKm)) / scale))`.
  /// Non-finite or non-positive debit is a clean trip; a non-finite or zero
  /// distance falls back to the reference floor rather than inventing an
  /// infinite rate.
  static int drivingScore({
    required double rawDebit,
    required double distanceKm,
  }) {
    if (!rawDebit.isFinite || rawDebit <= 0) return 100;
    final double safeKm = distanceKm.isFinite && distanceKm > 0
        ? distanceKm
        : 0;
    final double normalizedKm = safeKm < MotionTuning.scoreReferenceKm
        ? MotionTuning.scoreReferenceKm
        : safeKm;
    final double debitPerKm = rawDebit / normalizedKm;
    final double debit =
        MotionTuning.scoreMaxDebit *
        (1 - math.exp(-debitPerKm / MotionTuning.scoreCurveScale));
    return (100 - debit).round().clamp(MotionTuning.scoreFloor, 100);
  }

  /// Symmetric refractory check: a backwards clock cannot smuggle a duplicate.
  static bool cooldownAllows({
    required DateTime at,
    required Duration cooldown,
    DateTime? last,
  }) {
    if (last == null) return true;
    return (at.difference(last)).abs() >= cooldown;
  }

  /// One bounded first-order exponential step. A non-finite sample is ignored.
  static double ema({
    required double previous,
    required double sample,
    required double alpha,
  }) {
    if (!sample.isFinite) return previous;
    final double clamped = alpha.isFinite ? alpha.clamp(0.0, 1.0) : 0;
    return previous + clamped * (sample - previous);
  }

  /// Signed longitudinal acceleration `a = Δv / Δt` (m/s²).
  ///
  /// Returns `null` for a backwards/frozen clock or a non-finite input, so a
  /// bad fix can never become an infinite maneuver.
  static double? accelerationFromSpeeds({
    required double fromMps,
    required double toMps,
    required Duration elapsed,
  }) {
    if (!fromMps.isFinite || !toMps.isFinite || elapsed <= Duration.zero) {
      return null;
    }
    final double dt = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    if (dt <= 0) return null;
    return (toMps - fromMps) / dt;
  }

  /// Great-circle distance in kilometres. The canonical Haversine lives in
  /// `core/utils/geo_distance.dart`; everything else delegates here so the
  /// tracker, classifier and history measure a metre the same way.
  static double distanceKm({
    required double fromLat,
    required double fromLon,
    required double toLat,
    required double toLon,
  }) => geo.haversineKm(fromLat, fromLon, toLat, toLon);

  /// Average speed in km/h implied by [distanceKm] over [elapsed].
  ///
  /// Returns 0 for a backwards/frozen clock or a non-finite distance, so a bad
  /// timestamp can never produce an infinite speed estimate.
  static double speedKmh({
    required double distanceKm,
    required Duration elapsed,
  }) {
    if (!distanceKm.isFinite || distanceKm < 0 || elapsed <= Duration.zero) {
      return 0;
    }
    final double hours =
        elapsed.inMicroseconds / (Duration.microsecondsPerSecond * 3600);
    if (hours <= 0) return 0;
    final double result = distanceKm / hours;
    return result.isFinite && result >= 0 ? result : 0;
  }

  /// Doppler speed after the stationary deadband and plausibility ceiling.
  ///
  /// A receiver without a real measurement, a glitch above the ceiling and a
  /// parked phone reporting drift all become exactly 0 m/s. The same value is
  /// used for the live readouts and the speed persisted on a track point, so
  /// history classification cannot re-introduce a spike the tracker rejected.
  static double deadbandedSpeedMps(double reportedMps, {bool hasSpeed = true}) {
    if (!hasSpeed || !reportedMps.isFinite || reportedMps < 0) return 0;
    final double kmh = reportedMps * 3.6;
    if (kmh > MotionTuning.maxPlausibleSpeedKmh ||
        kmh < MotionTuning.stationarySpeedDeadbandKmh) {
      return 0;
    }
    return reportedMps;
  }

  /// Points calm driving may restore to a damaged score.
  ///
  /// Recovery requires both elapsed time **and** covered distance: a stationary
  /// phone must not heal its score, and a single fast burst must not erase a
  /// maneuver simply because the clock ticked. The result is capped by the
  /// score's headroom, so the final score always stays in `[floor, 100]`.
  static int calmRecoveryCredit({
    required int currentScore,
    required Duration calm,
    required double calmDistanceKm,
  }) {
    final int headroom = 100 - currentScore.clamp(0, 100);
    if (headroom <= 0) return 0;

    final int calmSeconds = calm.inSeconds;
    final int startSeconds = MotionTuning.calmRecoveryStart.inSeconds;
    final int fullSeconds = MotionTuning.calmRecoveryFull.inSeconds;
    if (calmSeconds <= startSeconds || fullSeconds <= startSeconds) return 0;

    final double timeProgress =
        ((calmSeconds - startSeconds) / (fullSeconds - startSeconds)).clamp(
          0.0,
          1.0,
        );
    final double distanceProgress =
        calmDistanceKm.isFinite && calmDistanceKm > 0
        ? (calmDistanceKm / MotionTuning.calmRecoveryFullKm).clamp(0.0, 1.0)
        : 0.0;
    final double progress = math
        .min(timeProgress, distanceProgress)
        .clamp(0.0, 1.0);
    final int maxCredit = math.min(
      MotionTuning.calmRecoveryMaxCredit,
      headroom,
    );
    return (maxCredit * progress).round().clamp(0, headroom);
  }
}

/// Inclusive local-calendar-day windows used by history and 7/30-day totals.
abstract final class MotionHistoryWindow {
  static const int days7 = 7;
  static const int days30 = 30;

  /// Whether [day] falls in the [days]-day window ending at [endDate].
  static bool contains({
    required DateTime day,
    required DateTime endDate,
    required int days,
  }) {
    if (days <= 0) return false;
    final DateTime end = dateOnly(endDate);
    // Calendar arithmetic, not a 24 h Duration: subtracting hours across a DST
    // change can shift the date and drop/include the wrong day.
    final DateTime start = DateTime(end.year, end.month, end.day - (days - 1));
    final DateTime candidate = dateOnly(day);
    return !candidate.isBefore(start) && !candidate.isAfter(end);
  }

  /// Number of local calendar days in `[start, end]`, inclusive.
  ///
  /// The difference is taken in UTC so a DST transition cannot make a one-day
  /// span look like 23 hours and round down to zero.
  static int inclusiveDays(DateTime start, DateTime end) {
    final DateTime a = dateOnly(start);
    final DateTime b = dateOnly(end);
    if (b.isBefore(a)) return 0;
    final DateTime utcStart = DateTime.utc(a.year, a.month, a.day);
    final DateTime utcEnd = DateTime.utc(b.year, b.month, b.day);
    return utcEnd.difference(utcStart).inDays + 1;
  }

  /// Drops the time component without changing the calendar date.
  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
