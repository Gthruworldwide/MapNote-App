import '../data/models/agent_insight.dart';
import '../data/models/place.dart';
import 'app_health_logger.dart';

/// Anonymised snapshot of everything the agent reasons about.
class AgentContext {
  const AgentContext({
    required this.places,
    required this.health,
    this.lastSynced,
    this.isSignedIn = false,
    this.now,
    this.motion = MotionSnapshot.none,
    this.trackingPaused = false,
  });

  final List<Place> places;
  final HealthSummary health;

  /// Last successful sync, or null when the device has never synced.
  final DateTime? lastSynced;

  final bool isSignedIn;

  /// Today's measured motion. Kept on the context for callers/tests that
  /// snapshot tracker state; actionable Smart Insights no longer surface a
  /// passive motion-summary card.
  final MotionSnapshot motion;

  /// Whether location / motion tracking is currently paused by the user (or
  /// unavailable on this edition). Produces the actionable tracking alert.
  final bool trackingPaused;

  /// Injectable clock for deterministic tests.
  final DateTime? now;

  DateTime get _now => (now ?? DateTime.now()).toUtc();
}

/// Today's measured motion, as the insight engine sees it.
///
/// A plain numeric snapshot — distances in kilometres plus a step count — so the
/// engine stays pure and the numbers can only be the ones the tracker actually
/// persisted (`DailyGpsSummary.walkKm` / `runKm` / `vehicleKm`, and the day's
/// recorded step total). No coordinate, place name or timestamp reaches this
/// type, which keeps a motion insight free of anything that could identify
/// where the user went (AGENT_SKILLS.md §5).
class MotionSnapshot {
  const MotionSnapshot({
    this.walkingKm = 0,
    this.runningKm = 0,
    this.vehicleKm = 0,
    this.steps = 0,
  });

  /// Nothing measured — the default for every existing caller.
  static const MotionSnapshot none = MotionSnapshot();

  /// Distance walked, measured by the step counter.
  final double walkingKm;

  /// Distance run, measured by the step counter.
  final double runningKm;

  /// Distance covered in a vehicle, measured from the GPS track.
  final double vehicleKm;

  /// Steps counted today (0 when the device has no step sensor).
  final int steps;

  /// Total distance across all three categories, in kilometres.
  double get totalKm => walkingKm + runningKm + vehicleKm;

  /// Whether the day measured no motion at all.
  bool get isEmpty => totalKm <= 0;

  @override
  bool operator ==(Object other) =>
      other is MotionSnapshot &&
      other.walkingKm == walkingKm &&
      other.runningKm == runningKm &&
      other.vehicleKm == vehicleKm &&
      other.steps == steps;

  @override
  int get hashCode => Object.hash(walkingKm, runningKm, vehicleKm, steps);

  @override
  String toString() =>
      'MotionSnapshot(walk ${walkingKm.toStringAsFixed(2)} km, '
      'run ${runningKm.toStringAsFixed(2)} km, '
      'vehicle ${vehicleKm.toStringAsFixed(2)} km, $steps steps)';
}

/// Pure, offline insight engine for **actionable status alerts only**.
///
/// It inspects the user's local sync/account/tracking state and produces
/// explainable, rule-based [AgentInsight]s that each point at a concrete fix
/// (open Account settings, or open Location settings). Passive tips, place
/// summaries and behavioral science cards are deliberately not produced: the
/// Smart Insights surface stays empty/hidden until something actually needs
/// attention.
class LocalInsightEngine {
  const LocalInsightEngine();

  /// A backup older than this, while signed in, is considered overdue.
  static const Duration staleBackupAfter = Duration(days: 7);

  List<AgentInsight> analyze(AgentContext context) {
    final List<AgentInsight> insights = <AgentInsight>[];

    if (!context.isSignedIn) {
      insights.add(
        const AgentInsight(
          id: 'not-signed-in',
          kind: AgentInsightKind.notSignedIn,
          severity: AgentInsightSeverity.warning,
          action: AgentInsightAction.openAccount,
        ),
      );
    } else {
      // Backup / sync health. A run of failures is the strongest signal.
      final int syncFailures = context.health.syncFailed;
      if (syncFailures >= 2) {
        insights.add(
          AgentInsight(
            id: 'network',
            kind: AgentInsightKind.networkWarning,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'count': syncFailures},
            action: AgentInsightAction.openAccount,
          ),
        );
      } else if (syncFailures == 1) {
        insights.add(
          AgentInsight(
            id: 'sync-issues',
            kind: AgentInsightKind.syncIssues,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'count': syncFailures},
            action: AgentInsightAction.openAccount,
          ),
        );
      }

      final DateTime? lastSynced = context.lastSynced?.toUtc();
      if (lastSynced == null ||
          context._now.difference(lastSynced) > staleBackupAfter) {
        final int days = lastSynced == null
            ? 0
            : context._now.difference(lastSynced).inDays;
        insights.add(
          AgentInsight(
            id: 'stale-backup',
            kind: AgentInsightKind.staleBackup,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'days': days},
            action: AgentInsightAction.openAccount,
          ),
        );
      }
    }

    if (context.trackingPaused) {
      insights.add(
        const AgentInsight(
          id: 'tracking-paused',
          kind: AgentInsightKind.trackingPaused,
          severity: AgentInsightSeverity.warning,
          action: AgentInsightAction.openLocation,
        ),
      );
    }

    insights.sort((AgentInsight a, AgentInsight b) {
      final int bySeverity = _sortValue(a).compareTo(_sortValue(b));
      return bySeverity != 0 ? bySeverity : a.id.compareTo(b.id);
    });
    return insights;
  }

  static int _sortValue(AgentInsight insight) {
    final int severity = switch (insight.severity) {
      AgentInsightSeverity.warning => 0,
      AgentInsightSeverity.suggestion => 1,
      AgentInsightSeverity.info => 2,
    };
    return severity;
  }
}
