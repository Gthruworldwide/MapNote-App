import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routenote/src/data/local/daily_track_store.dart';
import 'package:routenote/src/data/models/daily_gps_summary.dart';
import 'package:routenote/src/services/daily_track_engine.dart';
import 'package:routenote/src/services/polyline_smoother.dart';
import 'package:routenote/src/services/step_counter_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StepCounterService baseline/delta', () {
    late StreamController<int> feed;
    late int permissionRequests;

    setUp(() {
      permissionRequests = 0;
      feed = StreamController<int>.broadcast();
    });

    tearDown(() async {
      await feed.close();
    });

    StepCounterService service() => StepCounterService(
      stepCounts: () => feed.stream,
      requestPermission: () async {
        permissionRequests += 1;
        return true;
      },
    );

    Future<void> sample(int steps) async {
      feed.add(steps);
      await pumpEventQueue();
    }

    test(
      'first sample is baseline and restart does not inherit old steps',
      () async {
        final StepCounterService meter = service();
        await meter.start();
        expect(permissionRequests, 1);

        await sample(5000); // boot counter baseline
        expect(meter.drain(), 0);

        await sample(5020);
        expect(meter.drain(), 20);

        await meter.stop();
        await sample(5100); // while stopped, ignored

        await meter.start();
        await sample(5105); // new baseline after restart/reset
        expect(meter.drain(), 0);
        await sample(5115);
        expect(meter.drain(), 10);

        await meter.dispose();
      },
    );

    test(
      'permission denied or request failure never crashes and falls back',
      () async {
        final StepCounterService denied = StepCounterService(
          stepCounts: () => feed.stream,
          requestPermission: () async => false,
        );
        await denied.start();
        expect(denied.drain(), isNull);
        await denied.dispose();

        final StepCounterService throwing = StepCounterService(
          stepCounts: () => feed.stream,
          requestPermission: () async =>
              throw PlatformException(code: 'denied'),
        );
        await throwing.start();
        expect(throwing.drain(), isNull);
        await throwing.dispose();
      },
    );
  });

  group('StepCounterService persistence integration', () {
    test('accepted-fix step deltas persist across engine restart', () async {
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
      final DateTime base = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
        10,
        0,
        0,
      );

      feed.add(1020);
      await pumpEventQueue();
      engine.recordPosition(_fix(30.0, 31.0, base, speed: 1.3));
      feed.add(1045);
      await pumpEventQueue();
      engine.recordPosition(
        _fix(30.00045, 31.0, base.add(const Duration(minutes: 1)), speed: 1.3),
      );
      await engine.flush();

      expect(engine.dayTrackPoints.length, 2);
      final DailyGpsSummary day1 = store.all().single;
      expect(day1.stepCount, 45);

      await counter.stop();

      // Simulate app restart: new counter baselines at current boot count.
      final StepCounterService restartedCounter = StepCounterService(
        stepCounts: () => feed.stream,
        requestPermission: () async => true,
      );
      await restartedCounter.start();
      feed.add(1045); // baseline after restart - not attributed
      await pumpEventQueue();
      feed.add(1060);
      await pumpEventQueue();

      final DailyTrackEngine restarted = DailyTrackEngine(
        store: store,
        trackBreakdown: true,
        takeSteps: restartedCounter.drain,
        smoother: const PolylineSmoother(),
      );
      await restarted.resyncFromStore();
      restarted.recordPosition(
        _fix(30.0009, 31.0, base.add(const Duration(minutes: 2)), speed: 1.3),
      );
      await restarted.flush();

      final DailyGpsSummary day2 = store.all().single;
      expect(day2.stepCount, 60);

      await restartedCounter.dispose();
    });
  });

  group('StepCounterService live increments', () {
    test('emits positive deltas only — baseline and reset excluded', () async {
      final StreamController<int> feed = StreamController<int>.broadcast();
      addTearDown(feed.close);
      final StepCounterService counter = StepCounterService(
        stepCounts: () => feed.stream,
        requestPermission: () async => true,
      );
      final List<int> deltas = <int>[];
      final StreamSubscription<int> subscription = counter.increments.listen(
        deltas.add,
      );

      await counter.start();
      feed.add(5000); // boot baseline — never a delta
      await pumpEventQueue();
      feed.add(5007);
      await pumpEventQueue();
      feed.add(5010);
      await pumpEventQueue();
      feed.add(4000); // counter reset — rebase, never negative
      await pumpEventQueue();
      feed.add(4005);
      await pumpEventQueue();

      expect(deltas, <int>[7, 3, 5]);
      expect(counter.totalSteps, 15);

      await subscription.cancel();
      await counter.dispose();
    });

    test('today\'s step counter grows with no accepted GPS fix', () async {
      final _MemoryStore store = _MemoryStore();
      final StreamController<int> feed = StreamController<int>.broadcast();
      final StreamController<Position> positions =
          StreamController<Position>.broadcast();
      addTearDown(feed.close);
      addTearDown(positions.close);

      final StepCounterService counter = StepCounterService(
        stepCounts: () => feed.stream,
        requestPermission: () async => true,
      );
      final DailyTrackEngine engine = DailyTrackEngine(
        store: store,
        trackBreakdown: true,
        takeSteps: counter.drain,
        stepIncrements: counter.increments,
        smoother: const PolylineSmoother(),
      );
      await engine.attach(positions.stream);
      await counter.start();

      feed.add(1000); // baseline
      await pumpEventQueue();
      feed.add(1030); // 30 steps indoors, no fix at all
      await pumpEventQueue();
      feed.add(1045); // 15 more
      await pumpEventQueue();

      expect(engine.dayPath, isEmpty, reason: 'no fix was accepted');
      expect(engine.stepsToday, 45);

      await engine.flush();
      final DailyGpsSummary? saved = store.summaryFor(
        DailyGpsSummary.dayOf(DateTime.now()),
      );
      expect(saved, isNotNull);
      expect(saved!.stepCount, 45);
      expect(saved.totalKm, 0);

      // Detaching must release the feed: further steps belong to no session.
      await engine.detach();
      feed.add(1060);
      await pumpEventQueue();
      expect(engine.stepsToday, 45);

      await counter.dispose();
    });

    test('stored steps re-seed the day on restart and are added to', () async {
      final _MemoryStore store = _MemoryStore();
      final DailyGpsSummary seeded = DailyGpsSummary(
        date: DailyGpsSummary.dayOf(DateTime.now()),
        totalKm: 0,
        maxSpeedKmh: 0,
        stepCount: 1200,
      );
      await store.save(seeded);

      final StreamController<int> feed = StreamController<int>.broadcast();
      final StreamController<Position> positions =
          StreamController<Position>.broadcast();
      addTearDown(feed.close);
      addTearDown(positions.close);
      final StepCounterService counter = StepCounterService(
        stepCounts: () => feed.stream,
        requestPermission: () async => true,
      );
      final DailyTrackEngine engine = DailyTrackEngine(
        store: store,
        trackBreakdown: true,
        takeSteps: counter.drain,
        stepIncrements: counter.increments,
        smoother: const PolylineSmoother(),
      );

      await engine.resyncFromStore();
      expect(engine.stepsToday, 1200);

      await engine.attach(positions.stream);
      await counter.start();
      feed.add(5000); // baseline
      await pumpEventQueue();
      feed.add(5012);
      await pumpEventQueue();

      expect(engine.stepsToday, 1212);
      await engine.detach();
      await counter.dispose();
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

class _MemoryStore implements DailyTrackStore {
  final Map<String, DailyGpsSummary> _map = <String, DailyGpsSummary>{};

  @override
  DailyGpsSummary? summaryFor(DateTime day) =>
      _map[DailyGpsSummary.dayKey(day)];

  @override
  Future<void> save(DailyGpsSummary summary) async {
    _map[DailyGpsSummary.dayKey(summary.date)] = summary;
  }

  List<DailyGpsSummary> all() => _map.values.toList(growable: false);
}
