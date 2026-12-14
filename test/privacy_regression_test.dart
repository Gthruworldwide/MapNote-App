
import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/services/local_insight_engine.dart';
import 'package:routenote/src/data/models/agent_insight.dart';
import 'package:routenote/src/services/app_health_logger.dart';

/// Helper to create a [Place] with the given properties.
Place _place({
  required String id,
  required String name,
  bool isLocked = false,
  bool isPinned = false,
  bool isHidden = false,
  String? notes,
  double? latitude,
  double? longitude,
}) {
  return Place(
    id: id,
    name: name,
    notes: notes ?? '',
    latitude: latitude ?? 0.0,
    longitude: longitude ?? 0.0,
    timestamp: DateTime.utc(2026, 1, 1),
    isPinned: isPinned,
    isHidden: isHidden,
    isLocked: isLocked,
  );
}

/// Verifies that [AgentInsight]s of the given [kind] do NOT appear in the
/// generated insights list.
void _assertNoInsightOfKind(
  List<AgentInsight> insights,
  AgentInsightKind kind, {
  String? errorMessage,
}) {
  final found = insights
      .where((insight) => insight.kind == kind)
      .toList();
  if (found.isNotEmpty) {
    fail(
      errorMessage ??=
          'Expected no insights of kind $kind, but found ${found.length} '
          'insight(s): ${found.map((i) => i.id).join(', ')}',
    );
  }
}

/// Verifies that no [AgentInsight] params contain restricted keys such as
/// coordinate-related or place-content keys.
void _assertNoSensitiveParams(List<AgentInsight> insights) {
  final sensitiveKeys = <String>{'latitude', 'longitude', 'name', 'notes',
    'title', 'coordinate', 'vibe'};

  for (final insight in insights) {
    final params = insight.params;
    for (final key in sensitiveKeys) {
      if (params.keys.any((k) => k.toLowerCase().contains(key))) {
        fail(
          'Insight ${insight.id} (${insight.kind}) leaks sensitive key "$key" '
          'in params: $params',
        );
      }
    }
  }
}

void main() {
  group('Privacy regression: locked vault places through gateway', () {
    final LocalInsightEngine engine = LocalInsightEngine();

    test('locked vault places never trigger forgottenGem insight with title/coords',
        () {
      // Given a locked place (isLocked=true) that would be masked by the gateway
      final Place lockedPlace = _place(
        id: 'locked-1',
        name: 'Secret Lake',
        isLocked: true,
        latitude: 30.0444,
        longitude: 31.2357,
      );

      // When places are passed through - the gateway masks locked places so
      // only id + empty displayLabel are emitted. We simulate this by passing
      // the raw place but marking it as locked and not authenticated.
      final List<Place> places = [lockedPlace];

      // Then the LocalInsightEngine should not produce forbidden insights.
      // Locked places in AgentContext should be treated as inaccessible,
      // so no forgottenGem or explorationRadius insights should reference
      // their title/coordinates.
      final AgentContext context = AgentContext(
        places: places,
        health: HealthSummary.empty,
        isSignedIn: false,
        motion: MotionSnapshot.none,
      );

      final List<AgentInsight> insights = engine.analyze(context);

      // No forgottenGem should reference the place title
      _assertNoInsightOfKind(
        insights,
        AgentInsightKind.forgottenGem,
        errorMessage:
            'Locked vault places must not trigger forgottenGem with place title',
      );

      // No explorationRadius should be triggered by locked place coordinates
      _assertNoInsightOfKind(
        insights,
        AgentInsightKind.explorationRadius,
        errorMessage:
            'Locked vault places must not trigger explorationRadius with coordinates',
      );

      // No sensitive keys should leak in insight params
      _assertNoSensitiveParams(insights);
    });

    test('locked vault places never trigger explorationRadius with coordinates',
        () {
      // Given multiple locked places
      final Place lockedPlace1 = _place(
        id: 'locked-2',
        name: 'Hidden Cave',
        isLocked: true,
        latitude: 40.0,
        longitude: 40.0,
      );
      final Place lockedPlace2 = _place(
        id: 'locked-3',
        name: 'Secret Garden',
        isLocked: true,
        latitude: 41.0,
        longitude: 41.0,
      );

      final List<Place> places = [lockedPlace1, lockedPlace2];

      final AgentContext context = AgentContext(
        places: places,
        health: HealthSummary.empty,
        isSignedIn: false,
        motion: MotionSnapshot.none,
      );

      final List<AgentInsight> insights = engine.analyze(context);

      // Even with motion active, locked places must not leak into
      // forgottenGem or explorationRadius
      _assertNoInsightOfKind(
        insights,
        AgentInsightKind.forgottenGem,
        errorMessage:
            'Locked vault places must not trigger forgottenGem even with motion',
      );

      _assertNoInsightOfKind(
        insights,
        AgentInsightKind.explorationRadius,
        errorMessage:
            'Locked vault places must not trigger explorationRadius even with motion',
      );

      _assertNoSensitiveParams(insights);
    });
  });

  group('Privacy regression: MotionSnapshot insights', () {
    test('MotionSnapshot insights never contain coordinates or timestamps',
        () {
      // Given a context with motion and places
      final Place visiblePlace = _place(
        id: 'visible-1',
        name: 'Public Park',
        isLocked: false,
        latitude: 30.0444,
        longitude: 31.2357,
      );

      final AgentContext context = AgentContext(
        places: [visiblePlace],
        health: HealthSummary.empty,
        isSignedIn: false,
        motion: const MotionSnapshot(
          walkingKm: 3.5,
          runningKm: 1.2,
          vehicleKm: 8.7,
          steps: 5000,
        ),
      );

      final List<AgentInsight> insights =
          LocalInsightEngine().analyze(context);

      // Motion summary should only contain distance/step counts, no coords
      final AgentInsight motionInsight = insights
          .firstWhere(
            (insight) => insight.kind == AgentInsightKind.motionSummary,
            orElse: () =>
                AgentInsight(
                  id: 'missing',
                  kind: AgentInsightKind.motionSummary,
                  severity: AgentInsightSeverity.info,
                  params: const <String, Object?>{},
                ),
          );

      // Verify no coordinate-related keys in params
      for (final key in motionInsight.params.keys) {
        final lower = key.toLowerCase();
        // Check that key does not contain sensitive substrings
        expect(
          lower,
          isNot(contains('lat')),
          reason:
              'motionSummary params must not contain lat key: $key',
        );
        expect(
          lower,
          isNot(contains('lng')),
          reason:
              'motionSummary params must not contain lng key: $key',
        );
        expect(
          lower,
          isNot(contains('coord')),
          reason:
              'motionSummary params must not contain coord key: $key',
        );
        expect(
          lower,
          isNot(contains('timestamp')),
          reason:
              'motionSummary params must not contain timestamp key: $key',
        );
      }

      // Verify the params only contain expected keys
      expect(
        motionInsight.params.keys,
        containsAll(['walkingKm', 'runningKm', 'vehicleKm', 'steps']),
      );
      expect(
        motionInsight.params.keys,
        isNot(contains('latitude')),
      );
      expect(
        motionInsight.params.keys,
        isNot(contains('longitude')),
      );
    });

    test('forgottenGem and explorationRadius insights do not leak place data',
        () {
      // Place with full data - but engine should filter based on lock state
      final Place lockedPlace = _place(
        id: 'locked-4',
        name: 'Undercover Site',
        isLocked: true,
        latitude: 35.6895,
        longitude: 139.6917,
        notes: 'classified notes',
      );

      final Place unLockedPlace = _place(
        id: 'unlocked-1',
        name: 'Open Cafe',
        isLocked: false,
        latitude: 34.0522,
        longitude: -118.2437,
        notes: 'public notes',
      );

      // Test 1: locked place should not produce forbidden insights
      final AgentContext lockedContext = AgentContext(
        places: [lockedPlace],
        health: HealthSummary.empty,
        isSignedIn: false,
        motion: const MotionSnapshot(
          walkingKm: 5.0,
          runningKm: 2.0,
          vehicleKm: 10.0,
          steps: 8000,
        ),
      );

      final List<AgentInsight> lockedInsights =
          LocalInsightEngine().analyze(lockedContext);

      _assertNoSensitiveParams(lockedInsights);

      // Test 2: unlocked place with motion should produce valid insights
      // but without leaking restricted data in unexpected ways
      final AgentContext unlockedContext = AgentContext(
        places: [unLockedPlace],
        health: HealthSummary.empty,
        isSignedIn: false,
        motion: const MotionSnapshot(
          walkingKm: 5.0,
          runningKm: 2.0,
          vehicleKm: 10.0,
          steps: 8000,
        ),
      );

      final List<AgentInsight> unlockedInsights =
          LocalInsightEngine().analyze(unlockedContext);

      // Should not contain sensitive keys like raw coordinates in param keys
      _assertNoSensitiveParams(unlockedInsights);

      // Should still produce motion summary with only numeric metrics
      final AgentInsight motionInsight = unlockedInsights
          .firstWhere(
            (insight) => insight.kind == AgentInsightKind.motionSummary,
            orElse: () =>
                AgentInsight(
                  id: 'missing',
                  kind: AgentInsightKind.motionSummary,
                  severity: AgentInsightSeverity.info,
                  params: const <String, Object?>{},
                ),
          );

      expect(
        motionInsight.params.keys,
        containsAll(['walkingKm', 'runningKm', 'vehicleKm', 'steps']),
      );
      expect(
        motionInsight.params.keys,
        isNot(contains('latitude')),
      );
      expect(
        motionInsight.params.keys,
        isNot(contains('longitude')),
      );
    });
  });
}