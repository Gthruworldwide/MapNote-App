import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/src/core/utils/speed_smoother.dart';
import 'package:routenote/src/data/local/parked_car_store.dart';
import 'package:routenote/src/services/live_telemetry_engine.dart';

void main() {
  final DateTime base = DateTime(2026, 1, 1, 12);

  group('SpeedSmoother', () {
    test('rejects fixes with accuracy worse than 25 m', () {
      final SpeedSmoother smoother = SpeedSmoother();
      final DateTime at = base;
      expect(
        smoother.add(
          speedMs: 10,
          accuracyMeters: 26,
          timestamp: at,
        ),
        isNull,
      );
      expect(smoother.smoothedMps, isNull);

      final double? accepted = smoother.add(
        speedMs: 10,
        accuracyMeters: 5,
        timestamp: at,
      );
      expect(accepted, 10);
    });

    test('rejects acceleration spikes under 5 s apart', () {
      final SpeedSmoother smoother = SpeedSmoother();
      expect(
        smoother.add(
          speedMs: 10,
          accuracyMeters: 5,
          timestamp: base,
        ),
        10,
      );
      // 15 m/s change in 1 s → 15 m/s² > 7 m/s²: rejected.
      expect(
        smoother.add(
          speedMs: 25,
          accuracyMeters: 5,
          timestamp: base.add(const Duration(seconds: 1)),
        ),
        isNull,
      );
      expect(smoother.smoothedMps, 10);
      // Next good fix is still blended against the last accepted 10 m/s.
      final double? next = smoother.add(
        speedMs: 12,
        accuracyMeters: 5,
        timestamp: base.add(const Duration(seconds: 2)),
      );
      expect(next, closeTo(0.3 * 12 + 0.7 * 10, 1e-9));
    });

    test('EMA gives 90 -> 91 -> 92 for a steady climb', () {
      final SpeedSmoother smoother = SpeedSmoother();
      final double raw1 = 90 / 3.6;
      final double raw2 = (91 - 0.7 * 90) / 0.3 / 3.6;
      final double raw3 = (92 - 0.7 * 91) / 0.3 / 3.6;
      final double? s1 = smoother.add(
        speedMs: raw1,
        accuracyMeters: 5,
        timestamp: base,
      );
      final double? s2 = smoother.add(
        speedMs: raw2,
        accuracyMeters: 5,
        timestamp: base.add(const Duration(seconds: 1)),
      );
      final double? s3 = smoother.add(
        speedMs: raw3,
        accuracyMeters: 5,
        timestamp: base.add(const Duration(seconds: 2)),
      );
      expect(s1! * 3.6, closeTo(90, 1e-6));
      expect(s2! * 3.6, closeTo(91, 1e-6));
      expect(s3! * 3.6, closeTo(92, 1e-6));
    });

    test('snaps to zero when stationary', () {
      final SpeedSmoother smoother = SpeedSmoother();
      expect(
        smoother.add(
          speedMs: 0.2,
          accuracyMeters: 5,
          timestamp: base,
        ),
        0.0,
      );
    });
  });

  group('LiveTelemetryEngine turns', () {
    Future<LiveTelemetryState> fix(
      LiveTelemetryEngine engine,
      int second,
      double speedKmh,
      double heading, {
      double? lateralG,
    }) {
      return engine.observeFix(
        latitude: 30,
        longitude: 31,
        speedKmh: speedKmh,
        timestamp: base.add(Duration(seconds: second)),
        headingDeg: heading,
        lateralG: lateralG,
      );
    }

    test('detects right, left and U-turns from 2 s bearing delta', () async {
      final LiveTelemetryEngine right = LiveTelemetryEngine();
      await fix(right, 0, 50, 0);
      await fix(right, 1, 50, 0);
      final LiveTelemetryState r = await fix(
        right,
        2,
        50,
        70,
        lateralG: 0.35,
      );
      expect(r.latestTurn, TurnKind.right);
      expect(r.sharpTurnCount, 1);

      final LiveTelemetryEngine left = LiveTelemetryEngine();
      await fix(left, 0, 50, 0);
      await fix(left, 1, 50, 0);
      final LiveTelemetryState l = await fix(left, 2, 50, -70);
      expect(l.latestTurn, TurnKind.left);

      final LiveTelemetryEngine uTurn = LiveTelemetryEngine();
      await fix(uTurn, 0, 50, 0);
      await fix(uTurn, 1, 50, 0);
      final LiveTelemetryState u = await fix(uTurn, 2, 50, 170);
      expect(u.latestTurn, TurnKind.uTurn);
      expect(u.uTurnCount, 1);
    });

    test('suppresses a turn when lateral G is below the threshold', () async {
      final LiveTelemetryEngine engine = LiveTelemetryEngine();
      await fix(engine, 0, 50, 0);
      await fix(engine, 1, 50, 0);
      final LiveTelemetryState state = await fix(
        engine,
        2,
        50,
        70,
        lateralG: 0.02,
      );
      expect(state.latestTurn, isNull);
    });
  });

  group('Driving score and eco index', () {
    Future<LiveTelemetryState> fix(
      LiveTelemetryEngine engine,
      int second,
      double speedKmh,
    ) {
      return engine.observeFix(
        latitude: 30,
        longitude: 31,
        speedKmh: speedKmh,
        timestamp: base.add(Duration(seconds: second)),
      );
    }

    test('counts harsh accel and applies the fair score formula', () async {
      final LiveTelemetryEngine engine = LiveTelemetryEngine();
      await fix(engine, 0, 25);
      final LiveTelemetryState state = await fix(engine, 1, 40);
      expect(state.harshAccelCount, 1);
      expect(
        state.drivingScore,
        closeTo(
          100 * math.exp(-0.15 * 1.5 / (state.distanceKm + 1.0)),
          1e-9,
        ),
      );
    });

    test('counts harsh brake at driving speed', () async {
      final LiveTelemetryEngine engine = LiveTelemetryEngine();
      await fix(engine, 0, 40);
      final LiveTelemetryState state = await fix(engine, 1, 22);
      expect(state.harshBrakeCount, 1);
      expect(
        state.drivingScore,
        closeTo(
          100 * math.exp(-0.15 * 2.0 / (state.distanceKm + 1.0)),
          1e-9,
        ),
      );
    });

    test('gates harsh events below 15 km/h and on >= 3 s gaps', () async {
      final LiveTelemetryEngine slow = LiveTelemetryEngine();
      await fix(slow, 0, 5);
      final LiveTelemetryState slowState = await fix(slow, 1, 20);
      expect(slowState.harshAccelCount, 0);

      final LiveTelemetryEngine gap = LiveTelemetryEngine();
      await fix(gap, 0, 25);
      final LiveTelemetryState gapState = await fix(gap, 3, 65);
      expect(gapState.harshAccelCount, 0);
    });

    test('computes eco index E_factor', () async {
      final LiveTelemetryEngine engine = LiveTelemetryEngine();
      await fix(engine, 0, 100);
      final LiveTelemetryState state = await fix(engine, 1, 100);
      expect(state.ecoIndex, closeTo(1.0 + 0.012 * 400 / 100.0, 1e-9));
    });
  });

  group('Congestion index', () {
    Future<LiveTelemetryState> fix(
      LiveTelemetryEngine engine,
      int second,
      double speedKmh,
    ) {
      return engine.observeFix(
        latitude: 30,
        longitude: 31,
        speedKmh: speedKmh,
        timestamp: base.add(Duration(seconds: second)),
      );
    }

    test('stays light at 100 s below 15 km/h and turns heavy past 0.65',
        () async {
      final LiveTelemetryEngine engine = LiveTelemetryEngine();
      LiveTelemetryState state = await fix(engine, 0, 10);
      for (int s = 1; s <= 100; s++) {
        state = await fix(engine, s, 10);
      }
      expect(state.congestionIndex, closeTo(100 / 180.0, 0.01));
      expect(state.heavyTraffic, isFalse);

      for (int s = 101; s <= 125; s++) {
        state = await fix(engine, s, 10);
      }
      expect(state.congestionIndex, greaterThan(0.65));
      expect(state.heavyTraffic, isTrue);
    });
  });

  group('Adaptive idle power saver', () {
    test('relaxes to 30 s after two stationary minutes and wakes on motion',
        () async {
      final LiveTelemetryEngine engine = LiveTelemetryEngine();
      Future<LiveTelemetryState> fix(int second) => engine.observeFix(
        latitude: 30,
        longitude: 31,
        speedKmh: 0,
        timestamp: base.add(Duration(seconds: second)),
      );
      await fix(0);
      await fix(60);
      expect(engine.state.idlePowerSaver, isFalse);
      expect(engine.state.pollingInterval, const Duration(seconds: 1));

      await fix(120);
      expect(engine.state.idlePowerSaver, isTrue);
      expect(engine.state.pollingInterval, const Duration(seconds: 30));

      engine.observeAcceleration(
        linearAccelerationMs2: 1.2,
        timestamp: base.add(const Duration(seconds: 121)),
      );
      expect(engine.state.idlePowerSaver, isFalse);
      expect(engine.state.pollingInterval, const Duration(seconds: 1));
    });
  });

  group('Auto-parking Hive persistence', () {
    late Directory tempDir;
    late Box<dynamic> box;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mapnote_telemetry');
      Hive.init(tempDir.path);
      box = await Hive.openBox<dynamic>('auto_motion_box');
    });

    tearDown(() async {
      await box.close();
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('parks after 60 s stationary + walking cadence and persists',
        () async {
      final HiveParkedCarStore store = HiveParkedCarStore(box);
      final LiveTelemetryEngine engine = LiveTelemetryEngine(
        store: store,
        areaNameResolver: (double lat, double lon) => 'Downtown',
      );

      // Drive fast to arm the auto-parking state machine.
      await engine.observeFix(
        latitude: 30.0444,
        longitude: 31.2357,
        speedKmh: 30,
        timestamp: base,
      );
      // Stop 2 s later.
      await engine.observeFix(
        latitude: 30.0445,
        longitude: 31.2358,
        speedKmh: 0,
        timestamp: base.add(const Duration(seconds: 2)),
      );
      // Walking cadence at 2 Hz: 1 step every 0.5 s.
      await engine.observeSteps(1, base.add(const Duration(milliseconds: 2500)));
      await engine.observeSteps(1, base.add(const Duration(seconds: 3)));

      await engine.observeFix(
        latitude: 30.0445,
        longitude: 31.2358,
        speedKmh: 0,
        timestamp: base.add(const Duration(seconds: 50)),
      );
      expect(engine.state.parkedCar, isNull);

      await engine.observeFix(
        latitude: 30.0445,
        longitude: 31.2358,
        speedKmh: 0,
        timestamp: base.add(const Duration(seconds: 62)),
      );
      final ParkedCar? parked = engine.state.parkedCar;
      expect(parked, isNotNull);
      expect(parked!.areaName, 'Downtown');
      expect(parked.latitude, closeTo(30.0445, 1e-6));
      expect(parked.longitude, closeTo(31.2358, 1e-6));
      expect(engine.state.distanceToParkedCarKm, closeTo(0, 1e-9));
      expect(engine.state.bearingToParkedCarDeg, isNotNull);

      final Object? stored = box.get(HiveParkedCarStore.key);
      expect(stored, isA<Map<Object?, Object?>>());
      final Map<Object?, Object?> map = stored! as Map<Object?, Object?>;
      expect(map['latitude'], closeTo(30.0445, 1e-6));
      expect(map['longitude'], closeTo(31.2358, 1e-6));
      expect(map['areaName'], 'Downtown');
      expect(map['parkedAt'], isA<String>());

      // A fresh engine restores the persisted car from the same Hive box.
      final LiveTelemetryEngine restored = LiveTelemetryEngine(store: store);
      await restored.restore();
      expect(restored.state.parkedCar?.areaName, 'Downtown');
      expect(restored.state.parkedCar?.latitude, closeTo(30.0445, 1e-6));
    });

    test('does not park without walking cadence', () async {
      final HiveParkedCarStore store = HiveParkedCarStore(box);
      final LiveTelemetryEngine engine = LiveTelemetryEngine(store: store);

      await engine.observeFix(
        latitude: 30.0444,
        longitude: 31.2357,
        speedKmh: 30,
        timestamp: base,
      );
      await engine.observeFix(
        latitude: 30.0445,
        longitude: 31.2358,
        speedKmh: 0,
        timestamp: base.add(const Duration(seconds: 2)),
      );
      await engine.observeFix(
        latitude: 30.0445,
        longitude: 31.2358,
        speedKmh: 0,
        timestamp: base.add(const Duration(seconds: 70)),
      );

      expect(engine.state.parkedCar, isNull);
      expect(box.get(HiveParkedCarStore.key), isNull);
    });
  });
}
