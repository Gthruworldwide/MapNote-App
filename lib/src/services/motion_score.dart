import '../features/motion_analytics/domain/entities/motion_event.dart';
import 'motion_profiler.dart';
import 'motion_tuning.dart';

/// Where a trip's driving score sits on the quality ladder.
enum MotionScoreBand {
  /// A calm trip: almost no harsh input for the distance covered.
  excellent,

  /// Moderately smooth: the odd maneuver, nothing alarming.
  good,

  /// Rough: several harsh maneuvers, or a high rate for the distance.
  fair,

  /// Punishing: maneuver-rich driving over a short distance.
  poor,
}

/// The current trip's driving score and per-kind maneuver tallies.
///
/// A **presentation-only** summary computed from the location-free
/// [DrivingEvent] log. It carries no coordinates, no identity and nothing that
/// could describe where a maneuver happened — the same discipline the events
/// themselves follow (AGENT_SKILLS.md §5).
class MotionScore {
  const MotionScore({
    required this.score,
    required this.band,
    required this.total,
    required this.tallies,
    this.recoveryCredit = 0,
  });

  /// 0–100, higher is smoother. Starts at 100 and is debited per maneuver.
  final int score;

  /// Which [MotionScoreBand] [score] falls in.
  final MotionScoreBand band;

  /// How many maneuvers the trip recorded.
  final int total;

  /// Maneuvers by kind. Every [DrivingEventType] maps to a count (possibly 0)
  /// so the summary sheet can render a stable row per kind.
  final Map<DrivingEventType, int> tallies;

  /// Points restored by sustained calm driving since the last maneuver.
  /// Reported separately so diagnostics can tell a naturally high score from
  /// one that has recovered after earlier harsh input.
  final int recoveryCredit;

  /// A trip with no maneuvers at all.
  static const MotionScore empty = MotionScore(
    score: 100,
    band: MotionScoreBand.excellent,
    total: 0,
    tallies: <DrivingEventType, int>{},
  );

  /// Whether any maneuver was recorded.
  bool get isClean => total == 0;

  /// Returns a copy with the calm-driving credit earned since the last event.
  ///
  /// The credit is derived in [MotionMath] and capped by the headroom to 100,
  /// so the result is always a valid `[floor, 100]` score with a matching band.
  MotionScore withRecovery({
    required Duration calm,
    required double calmDistanceKm,
  }) {
    final int credit = MotionMath.calmRecoveryCredit(
      currentScore: score,
      calm: calm,
      calmDistanceKm: calmDistanceKm,
    );
    if (credit <= 0) return this;
    final int recovered = (score + credit).clamp(MotionTuning.scoreFloor, 100);
    return MotionScore(
      score: recovered,
      band: _bandOf(recovered),
      total: total,
      tallies: tallies,
      recoveryCredit: recoveryCredit + (recovered - score),
    );
  }

  /// Every cost, curve constant and band boundary lives in [MotionTuning] so
  /// the score means the same thing in the gauge, the sheet and the tests.

  /// Scores a trip's maneuvers over its recorded distance.
  ///
  /// [distanceKm] normalizes debit by trip distance (events/km) and applies a
  /// smooth exponential/logistic curve in [0, 100] to avoid abrupt clamping.
  static MotionScore from(
    List<DrivingEvent> events, {
    required double distanceKm,
  }) {
    final Map<DrivingEventType, int> tallies = <DrivingEventType, int>{
      for (final DrivingEventType type in DrivingEventType.values) type: 0,
    };
    double rawDebit = 0;
    for (final DrivingEvent event in events) {
      tallies[event.type] = (tallies[event.type] ?? 0) + 1;
      rawDebit += _costOf(event.type);
    }

    final int total = events.length;
    if (total == 0) {
      return MotionScore(
        score: 100,
        band: MotionScoreBand.excellent,
        total: 0,
        tallies: tallies,
      );
    }

    final int score = MotionMath.drivingScore(
      rawDebit: rawDebit,
      distanceKm: distanceKm,
    );
    return MotionScore(
      score: score,
      band: _bandOf(score),
      total: total,
      tallies: tallies,
    );
  }

  /// The same score computed from the on-device [MotionEvent] taxonomy, for
  /// callers that have not been mapped into [DrivingEvent] yet.
  static MotionScore fromMotionEvents(
    List<MotionEvent> events, {
    required double distanceKm,
  }) {
    // `smoothDrive` is a driving state, not a maneuver, and is never tallied.
    final List<DrivingEvent> mapped = <DrivingEvent>[
      for (final MotionEvent event in events)
        if (event.kind != MotionEventKind.smoothDrive)
          DrivingEvent(
            type: _drivingTypeOf(event.kind),
            peakMps2: event.peakMps2,
            startedAt: event.startedAt,
            duration: Duration.zero,
          ),
    ];
    return from(mapped, distanceKm: distanceKm);
  }

  static DrivingEventType _drivingTypeOf(MotionEventKind kind) =>
      switch (kind) {
        MotionEventKind.hardBrake => DrivingEventType.harshBraking,
        MotionEventKind.hardAccel => DrivingEventType.harshAcceleration,
        MotionEventKind.sharpTurn => DrivingEventType.sharpTurn,
        MotionEventKind.speedBump => DrivingEventType.speedBump,
        MotionEventKind.pothole => DrivingEventType.pothole,
        MotionEventKind.smoothDrive => DrivingEventType.harshAcceleration,
      };

  static double _costOf(DrivingEventType type) => switch (type) {
    DrivingEventType.harshBraking => MotionTuning.brakingCost,
    DrivingEventType.harshAcceleration => MotionTuning.accelerationCost,
    DrivingEventType.pothole => MotionTuning.potholeCost,
    DrivingEventType.sharpTurn => MotionTuning.turnCost,
    DrivingEventType.speedBump => MotionTuning.bumpCost,
  };

  static MotionScoreBand _bandOf(int score) {
    if (score >= MotionTuning.scoreExcellentMin) {
      return MotionScoreBand.excellent;
    }
    if (score >= MotionTuning.scoreGoodMin) return MotionScoreBand.good;
    if (score >= MotionTuning.scoreFairMin) return MotionScoreBand.fair;
    return MotionScoreBand.poor;
  }

  @override
  bool operator ==(Object other) =>
      other is MotionScore &&
      other.score == score &&
      other.total == total &&
      other.band == band &&
      other.recoveryCredit == recoveryCredit;

  @override
  int get hashCode => Object.hash(score, total, band, recoveryCredit);
}
