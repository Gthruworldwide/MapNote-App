import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/src/data/models/agent_insight.dart';
import 'package:routenote/src/data/models/motion_snapshot.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/services/app_health_logger.dart';
import 'package:routenote/src/services/local_insight_engine.dart';

Place _place({
  required String id,
  required double latitude,
  required double longitude,
  String notes = 'note',
  bool pinned = false,
}) {
  return Place(
    id: id,
    name: 'Place $id',
    notes: notes,
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime.utc(2026, 1, 1),
    isPinned: pinned,
  );
}

HealthSummary _health({
  int syncFailed = 0,
  int syncSucceeded = 0,
  int parseFailures = 0,
  int shortLinkFailures = 0,
}) {
  return HealthSummary(
    totalEvents: 1,
    appLaunches: 1,
    appResumes: 0,
    syncSucceeded: syncSucceeded,
    syncFailed: syncFailed,
    syncSkipped: 0,
    parseFailures: parseFailures,
    shortLinkFailures: shortLinkFailures,
    placeSaves: 0,
  );
}

void main() {
  const LocalInsightEngine engine = LocalInsightEngine();
  final DateTime now = DateTime.utc(2026, 2, 1);
  final DateTime recentSync = DateTime.utc(2026, 1, 30);

  test('not signed in produces an actionable account alert', () {
    final List<AgentInsight> insights = engine.analyze(
      const AgentContext(places: <Place>[], health: HealthSummary.empty),
    );
    expect(insights, hasLength(1));
    final AgentInsight alert = insights.single;
    expect(alert.kind, AgentInsightKind.notSignedIn);
    expect(alert.severity, AgentInsightSeverity.warning);
    expect(alert.action, AgentInsightAction.openAccount);
    expect(alert.isActionableAlert, isTrue);
  });

  test('signed in with a recent backup and nothing wrong produces no alerts', () {
    final List<AgentInsight> insights = engine.analyze(
      AgentContext(
        places: <Place>[
          _place(id: 'a', latitude: 30.0, longitude: 31.0, notes: ''),
          _place(id: 'b', latitude: 30.0001, longitude: 31.0001),
        ],
        health: HealthSummary.empty,
        isSignedIn: true,
        now: now,
        lastSynced: recentSync,
        motion: const MotionSnapshot(
          walkingKm: 5,
          runningKm: 3,
          vehicleKm: 20,
          steps: 12000,
        ),
      ),
    );

    // No welcome tip, duplicate warning, unorganized note tip, motion summary
    // or behavioral-science card: passive insights are never emitted.
    expect(insights, isEmpty);
  });

  test('flags an overdue backup when signed in', () {
    final List<AgentInsight> insights = engine.analyze(
      AgentContext(
        places: const <Place>[],
        health: HealthSummary.empty,
        isSignedIn: true,
        now: now,
        lastSynced: DateTime.utc(2026, 1, 1),
      ),
    );
    final AgentInsight backup = insights.singleWhere(
      (AgentInsight i) => i.kind == AgentInsightKind.staleBackup,
    );
    expect(backup.action, AgentInsightAction.openAccount);
    expect(backup.params['days'], 31);
  });

  test('flags never-backed-up when signed in without a last sync', () {
    final List<AgentInsight> insights = engine.analyze(
      AgentContext(
        places: const <Place>[],
        health: HealthSummary.empty,
        isSignedIn: true,
        now: now,
      ),
    );
    final AgentInsight backup = insights.singleWhere(
      (AgentInsight i) => i.kind == AgentInsightKind.staleBackup,
    );
    expect(backup.params['days'], 0);
    expect(backup.action, AgentInsightAction.openAccount);
  });

  test('warns after repeated sync failures and a single failure', () {
    final List<AgentInsight> repeated = engine.analyze(
      AgentContext(
        places: const <Place>[],
        health: _health(syncFailed: 3),
        isSignedIn: true,
        now: now,
        lastSynced: recentSync,
      ),
    );
    final AgentInsight warning = repeated.single;
    expect(warning.kind, AgentInsightKind.networkWarning);
    expect(warning.severity, AgentInsightSeverity.warning);
    expect(warning.action, AgentInsightAction.openAccount);

    final List<AgentInsight> single = engine.analyze(
      AgentContext(
        places: const <Place>[],
        health: _health(syncFailed: 1),
        isSignedIn: true,
        now: now,
        lastSynced: recentSync,
      ),
    );
    expect(single.single.kind, AgentInsightKind.syncIssues);
    expect(single.single.action, AgentInsightAction.openAccount);
  });

  test('a recovered sync run stops raising the sync issue', () {
    final AppHealthLogger logger = AppHealthLogger(null);
    bool raisesSyncIssue() => engine
        .analyze(
          AgentContext(
            places: const <Place>[],
            health: logger.summary(),
            isSignedIn: true,
            now: now,
            lastSynced: recentSync,
          ),
        )
        .any((AgentInsight i) => i.kind == AgentInsightKind.syncIssues);

    logger.log(HealthEventType.syncFailed, message: 'timeout');
    expect(raisesSyncIssue(), isTrue);

    logger.log(HealthEventType.syncSucceeded);
    expect(raisesSyncIssue(), isFalse);
  });

  test('tracking paused produces an actionable location alert', () {
    final List<AgentInsight> insights = engine.analyze(
      AgentContext(
        places: const <Place>[],
        health: HealthSummary.empty,
        isSignedIn: true,
        now: now,
        lastSynced: recentSync,
        trackingPaused: true,
      ),
    );
    final AgentInsight alert = insights.single;
    expect(alert.kind, AgentInsightKind.trackingPaused);
    expect(alert.action, AgentInsightAction.openLocation);
    expect(alert.isActionableAlert, isTrue);
  });

  test('legacy passive kinds are not actionable alerts', () {
    for (final AgentInsightKind kind in <AgentInsightKind>[
      AgentInsightKind.welcome,
      AgentInsightKind.nearbyDuplicates,
      AgentInsightKind.unorganizedPlaces,
      AgentInsightKind.parseIssues,
      AgentInsightKind.pinFavorites,
      AgentInsightKind.optimization,
      AgentInsightKind.motionSummary,
      AgentInsightKind.forgottenGem,
      AgentInsightKind.explorationRadius,
      AgentInsightKind.movementPace,
      AgentInsightKind.custom,
    ]) {
      final AgentInsight insight = AgentInsight(id: 'x', kind: kind);
      expect(insight.isActionableAlert, isFalse, reason: '$kind');
    }
  });

  group('MotionSnapshot', () {
    test('compares by value and reports totals', () {
      const MotionSnapshot a = MotionSnapshot(
        walkingKm: 0.4,
        runningKm: 0.7,
        steps: 1400,
      );
      const MotionSnapshot b = MotionSnapshot(
        walkingKm: 0.4,
        runningKm: 0.7,
        steps: 1400,
      );
      const MotionSnapshot c = MotionSnapshot(
        walkingKm: 0.4,
        runningKm: 0.7,
        steps: 1401,
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(a.totalKm, closeTo(1.1, 1e-9));
      expect(a.isEmpty, isFalse);
      expect(MotionSnapshot.none.isEmpty, isTrue);
      expect(a.toString(), contains('steps:1400'));
    });
  });
}
