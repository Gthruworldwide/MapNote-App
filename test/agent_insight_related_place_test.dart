import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/src/data/models/agent_insight.dart';
import 'package:routenote/src/data/models/motion_snapshot.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/services/app_health_logger.dart';
import 'package:routenote/src/services/local_insight_engine.dart';

void main() {
  test('passive forgottenGem suggestions are no longer emitted', () {
    final DateTime now = DateTime.now();
    final Place oldPinned = Place(
      id: 'old-1',
      name: 'Old Cafe',
      notes: '',
      latitude: 30.0,
      longitude: 31.0,
      timestamp: now.subtract(const Duration(days: 150)),
      isPinned: true,
    );
    final Place other = Place(
      id: 'other-1',
      name: 'Other Place',
      notes: '',
      latitude: 30.1,
      longitude: 31.1,
      timestamp: now,
    );

    final AgentContext context = AgentContext(
      places: <Place>[oldPinned, other],
      health: HealthSummary.empty,
      isSignedIn: true,
      now: now,
      lastSynced: now,
      motion: const MotionSnapshot(
        walkingKm: 2.0,
        runningKm: 0.0,
        vehicleKm: 0.0,
        steps: 100,
      ),
    );

    final List<AgentInsight> insights =
        const LocalInsightEngine().analyze(context);
    expect(
      insights.where(
        (AgentInsight insight) => insight.kind == AgentInsightKind.forgottenGem,
      ),
      isEmpty,
    );
  });

  test('copyWith preserves relatedPlaceId for legacy model callers', () {
    final AgentInsight insight = AgentInsight(
      id: 'forgotten-gem-p1',
      kind: AgentInsightKind.forgottenGem,
      relatedPlaceId: 'p1',
    );
    final AgentInsight copy = insight.copyWith(
      severity: AgentInsightSeverity.info,
    );
    expect(copy.relatedPlaceId, 'p1');
  });

  test('insights without a related place keep it null', () {
    final AgentInsight insight = AgentInsight(
      id: 'welcome',
      kind: AgentInsightKind.welcome,
    );
    expect(insight.relatedPlaceId, isNull);
  });
}
