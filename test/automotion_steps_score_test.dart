import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routenote/src/data/local/daily_track_store.dart';
import 'package:routenote/src/data/models/daily_gps_summary.dart';
import 'package:routenote/src/services/daily_track_engine.dart';
import 'package:routenote/src/services/motion_profiler.dart';
import 'package:routenote/src/services/motion_score.dart';
import 'package:routenote/src/services/polyline_smoother.dart';
import 'package:routenote/src/services/step_counter_service.dart';

class _MemoryStore implements DailyTrackStore {
  final Map<String, DailyGpsSummary> byDay = <String, DailyGpsSummary>{};

  @override
  DailyGpsSummary? summaryFor(DateTime day) =>
      byDay[DailyGpsSummary.dayKey(day)];

  @override
  Future<void> save(DailyGpsSummary summary) async {
    byDay[DailyGpsSummary.dayKey(summary.date)] = summary;
  }
}

DrivingEvent _event(DrivingEventType type, DateTime at, {double peak = 5}) {
  return DrivingEvent(
    type: type,
    peakMps2: peak,
    startedAt: at,
    duration: const Duration(seconds: 1),
  );
}

void main() {
  group('MotionScore thresholds', () {
    final DateTime t0 = DateTime.utc(2026, 1, 1, 8);

    test('normal driving keeps a high deterministic score', () {
      final MotionScore score = MotionScore.from(<DrivingEvent>[
        _event(DrivingEventType.harshAcceleration, t0, peak: 3.8),
        _event(
          DrivingEventType.harshBraking,
          t0.add(const Duration(minutes: 5)),
          peak: -4.2,
        ),
      ], distanceKm: 20);

      expect(score.total, 2);
      expect(score.score, greaterThanOrEqualTo(85));
      expect(score.band, MotionScoreBand.excellent);
    });

    test('heavy events and bumps reduce score deterministically', () {
      final List<DrivingEvent> heavy = <DrivingEvent>[
        for (int i = 0; i < 6; i++)
          _event(
            DrivingEventType.harshBraking,
            t0.add(Duration(minutes: i)),
            peak: -5.5,
          ),
        for (int i = 0; i < 4; i++)
          _event(
            DrivingEventType.pothole,
            t0.add(Duration(minutes: 10 + i)),
            peak: 4.0,
          ),
        _event(
          DrivingEventType.speedBump,
          t0.add(const Duration(minutes: 20)),
          peak: 2.5,
        ),
      ];

      final MotionScore score = MotionScore.from(heavy, distanceKm: 2);
      final MotionScore same = MotionScore.from(heavy, distanceKm: 2);

      expect(score.score, lessThan(60));
      expect(score.band, isNot(MotionScoreBand.excellent));
      expect(same.score, score.score);
      expect(same.total, score.total);
      expect(same.band, score.band);
    });
  });

  group('Step updates', () {
    test(
      'step counter drain reflects updates immediately and deterministically',
      () async {
        final StepCounterService service = StepCounterService(
          stepCounts: () async* {
            yield 100;
            yield 108;
          },
        );
        await service.start();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(service.hasSensor, isTrue);
        expect(service.drain(), 8);
        expect(service.drain(), 0);

        await service.dispose();
      },
    );

    test(
      'accepted fixes persist measured steps across engine restart',
      () async {
        final _MemoryStore store = _MemoryStore();
        final StreamController<int> feed = StreamController<int>.broadcast();
        addTearDown(feed.close);

        final StepCounterService counter = StepCounterService(
          stepCounts: () => feed.stream,
          requestPermission: () async => true,
        );
        await counter.start();
        feed.add(1000); // baseline
        await pumpEventQueue();

        final DailyTrackEngine engine = DailyTrackEngine(
          store: store,
          trackBreakdown: true,
          takeSteps: counter.drain,
          smoother: const PolylineSmoother(),
        );
        final DateTime base = DateTime(2026, 1, 1, 10);
        feed.add(1020);
        await pumpEventQueue();
        engine.recordPosition(_fix(30.0, 31.0, base, speed: 1.3));
        feed.add(1045);
        await pumpEventQueue();
        engine.recordPosition(
          _fix(
            30.00045,
            31.0,
            base.add(const Duration(minutes: 1)),
            speed: 1.3,
          ),
        );
        await engine.flush();

        final DailyGpsSummary? saved = store.summaryFor(
          DailyGpsSummary.dayOf(base),
        );
        expect(saved, isNotNull);
        expect(saved!.stepCount, 45);

        final DailyTrackEngine restarted = DailyTrackEngine(
          store: store,
          trackBreakdown: true,
        );
        await restarted.resyncFromStore();
        expect(
          restarted.store.summaryFor(DailyGpsSummary.dayOf(base))?.stepCount,
          45,
        );
        await counter.dispose();
      },
    );
  });

  group('MotionBehaviorAnalyzer resume', () {
    test('realignAfterResume prevents stale delta spike', () {
      final DateTime t0 = DateTime.utc(2026, 1, 1, 12);
      final MotionBehaviorAnalyzer analyzer = MotionBehaviorAnalyzer(
        gateOnVehicle: false,
      );
      analyzer.observeSpeed(10, at: t0);
      analyzer.realignAfterResume();
      // After a long background gap, the next reading should anchor, not
      // produce a huge braking/accel event from stale timeline.
      analyzer.observeSpeed(0, at: t0.add(const Duration(minutes: 30)));
      analyzer.observeSpeed(
        0,
        at: t0.add(const Duration(minutes: 30, seconds: 2)),
      );
      expect(analyzer.events, isEmpty);
      expect(analyzer.instantAccelerationMps2, isNotNull);
      expect(analyzer.instantAccelerationMps2!.abs(), lessThan(0.5));
    });
  });

  group('Event cooldown', () {
    test('per-type cooldown does not suppress different maneuver type', () {
      final DateTime t0 = DateTime.utc(2026, 1, 1, 10);
      final MotionBehaviorAnalyzer analyzer = MotionBehaviorAnalyzer(
        gateOnVehicle: false,
        eventCooldown: const Duration(seconds: 30),
      );

      final bool brake = analyzer.observeDrivingEvent(
        DrivingEvent(
          type: DrivingEventType.harshBraking,
          peakMps2: -5,
          startedAt: t0,
          duration: const Duration(seconds: 1),
        ),
      );
      final bool pothole = analyzer.observeDrivingEvent(
        DrivingEvent(
          type: DrivingEventType.pothole,
          peakMps2: 6,
          startedAt: t0.add(const Duration(seconds: 2)),
          duration: const Duration(milliseconds: 200),
        ),
      );

      expect(brake, isTrue);
      expect(pothole, isTrue);
      expect(analyzer.events, hasLength(2));
    });
  });
}

Position _fix(double lat, double lon, DateTime timestamp, {double speed = 0}) {
  return Position.fromMap(<String, Object?>{
    'latitude': lat,
    'longitude': lon,
    'timestamp': timestamp.toUtc().millisecondsSinceEpoch,
    'accuracy': 5.0,
    'altitude': 0.0,
    'altitude_accuracy': 0.0,
    'heading': 0.0,
    'heading_accuracy': 0.0,
    'speed': speed,
    'speed_accuracy': 0.0,
  });
}
