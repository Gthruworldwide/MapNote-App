import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/src/data/models/agent_insight.dart';
import 'package:routenote/src/data/models/motion_snapshot.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/services/app_health_logger.dart';
import 'package:routenote/src/services/local_insight_engine.dart';

Place _place({
  required String id,
  required String name,
  bool isLocked = false,
  String notes = '',
  double latitude = 0.0,
  double longitude = 0.0,
}) {
  return Place(
    id: id,
    name: name,
    notes: notes,
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime.utc(2026, 1, 1),
    isLocked: isLocked,
  );
}

void _assertNoInsightOfKind(List<AgentInsight> insights, AgentInsightKind kind) {
  expect(
    insights.where((AgentInsight insight) => insight.kind == kind),
    isEmpty,
    reason: 'Expected no insight of kind $kind',
  );
}

void _assertNoSensitiveParams(List<AgentInsight> insights) {
  const Set<String> sensitiveKeys = <String>{
    'latitude',
    'longitude',
    'name',
    'notes',
    'title',
    'coordinate',
    'vibe',
  };

  for (final AgentInsight insight in insights) {
    for (final String key in insight.params.keys) {
      expect(
        sensitiveKeys.any((String sensitive) => key.toLowerCase().contains(sensitive)),
        isFalse,
        reason: 'Insight ${insight.id} leaks sensitive key "$key"',
      );
    }
  }
}

void main() {
  group('Privacy regression: locked vault places through gateway', () {
    const LocalInsightEngine engine = LocalInsightEngine();

    test('locked vault places never trigger place-derived insights', () {
      final AgentContext context = AgentContext(
        places: <Place>[
          _place(
            id: 'locked-1',
            name: 'Secret Lake',
            isLocked: true,
            latitude: 30.0444,
            longitude: 31.2357,
          ),
        ],
        health: HealthSummary.empty,
        isSignedIn: false,
        motion: MotionSnapshot.none,
      );

      final List<AgentInsight> insights = engine.analyze(context);

      _assertNoInsightOfKind(insights, AgentInsightKind.forgottenGem);
      _assertNoInsightOfKind(insights, AgentInsightKind.explorationRadius);
      _assertNoInsightOfKind(insights, AgentInsightKind.unorganizedPlaces);
      _assertNoSensitiveParams(insights);
    });
  });

  group('Privacy regression: Smart Insights alerts', () {
    test('alerts contain no coordinates, place names, or motion metrics', () {
      final AgentContext context = AgentContext(
        places: <Place>[
          _place(
            id: 'visible-1',
            name: 'Public Park',
            notes: 'classified notes',
            latitude: 30.0444,
            longitude: 31.2357,
          ),
        ],
        health: HealthSummary.empty,
        isSignedIn: false,
        trackingPaused: true,
        motion: const MotionSnapshot(
          walkingKm: 3.5,
          runningKm: 1.2,
          vehicleKm: 8.7,
          steps: 5000,
        ),
      );

      final List<AgentInsight> insights =
          const LocalInsightEngine().analyze(context);

      _assertNoSensitiveParams(insights);
      // Passive motion summaries no longer exist; only actionable alerts do.
      _assertNoInsightOfKind(insights, AgentInsightKind.motionSummary);
      expect(
        insights.map((AgentInsight i) => i.kind),
        containsAll(<AgentInsightKind>[
          AgentInsightKind.notSignedIn,
          AgentInsightKind.trackingPaused,
        ]),
      );
      for (final AgentInsight insight in insights) {
        expect(insight.isActionableAlert, isTrue);
      }
    });
  });
}
