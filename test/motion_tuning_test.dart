import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/src/services/motion_tuning.dart';

void main() {
  group('MotionTuning / MotionMath', () {
    test('driving score starts at 100 and falls monotonically', () {
      expect(MotionMath.drivingScore(rawDebit: 0, distanceKm: 20), 100);
      expect(
        MotionMath.drivingScore(rawDebit: 12, distanceKm: 1),
        greaterThan(MotionMath.drivingScore(rawDebit: 36, distanceKm: 1)),
      );
      expect(
        MotionMath.drivingScore(rawDebit: 36, distanceKm: 1),
        greaterThan(MotionMath.drivingScore(rawDebit: 72, distanceKm: 1)),
      );
    });

    test(
      'a heavy-but-realistic trip degrades without sticking to the floor',
      () {
        // 6 brakes (36) + 4 potholes (16) + 1 bump (2) over 2 km.
        final int score = MotionMath.drivingScore(rawDebit: 54, distanceKm: 2);

        expect(score, lessThan(60));
        expect(score, greaterThan(MotionTuning.scoreFloor + 15));
        expect(score, MotionMath.drivingScore(rawDebit: 54, distanceKm: 2));
      },
    );

    test('punishing trips still converge on the non-zero floor', () {
      expect(
        MotionMath.drivingScore(rawDebit: 100000, distanceKm: 0),
        MotionTuning.scoreFloor,
      );
      expect(MotionMath.drivingScore(rawDebit: double.nan, distanceKm: 2), 100);
      expect(MotionMath.drivingScore(rawDebit: -5, distanceKm: 2), 100);
    });

    test('distance normalization has a reference floor', () {
      expect(
        MotionMath.drivingScore(rawDebit: 36, distanceKm: 2),
        MotionMath.drivingScore(rawDebit: 36, distanceKm: 1),
      );
      expect(
        MotionMath.drivingScore(rawDebit: 36, distanceKm: double.nan),
        MotionMath.drivingScore(rawDebit: 36, distanceKm: 0),
      );
    });

    test('band boundaries are unambiguous', () {
      expect(MotionTuning.scoreExcellentMin, 85);
      expect(MotionTuning.scoreGoodMin, 70);
      expect(MotionTuning.scoreFairMin, 50);
      expect(MotionTuning.scoreFloor, greaterThan(0));
    });

    test('cooldown is symmetric and remembers each key independently', () {
      final DateTime t0 = DateTime.utc(2026, 1, 1, 10);
      const Duration cooldown = Duration(seconds: 10);

      expect(
        MotionMath.cooldownAllows(at: t0, cooldown: cooldown, last: null),
        isTrue,
      );
      expect(
        MotionMath.cooldownAllows(
          at: t0.add(cooldown),
          cooldown: cooldown,
          last: t0,
        ),
        isTrue,
      );
      expect(
        MotionMath.cooldownAllows(
          at: t0.add(const Duration(seconds: 9)),
          cooldown: cooldown,
          last: t0,
        ),
        isFalse,
      );
      // A backwards clock cannot smuggle a duplicate through.
      expect(
        MotionMath.cooldownAllows(
          at: t0.subtract(const Duration(seconds: 9)),
          cooldown: cooldown,
          last: t0,
        ),
        isFalse,
      );
    });

    test('EMA clamps alpha and ignores non-finite samples', () {
      expect(MotionMath.ema(previous: 2, sample: 4, alpha: 0.5), 3);
      expect(MotionMath.ema(previous: 2, sample: 4, alpha: 2), 4);
      expect(MotionMath.ema(previous: 2, sample: 4, alpha: -1), 2);
      expect(MotionMath.ema(previous: 2, sample: double.nan, alpha: 0.5), 2);
    });

    test('accelerationFromSpeeds rejects frozen clocks and bad input', () {
      expect(
        MotionMath.accelerationFromSpeeds(
          fromMps: 5,
          toMps: 9,
          elapsed: const Duration(seconds: 2),
        ),
        2,
      );
      expect(
        MotionMath.accelerationFromSpeeds(
          fromMps: 9,
          toMps: 5,
          elapsed: const Duration(seconds: 2),
        ),
        -2,
      );
      expect(
        MotionMath.accelerationFromSpeeds(
          fromMps: 9,
          toMps: 5,
          elapsed: Duration.zero,
        ),
        isNull,
      );
      expect(
        MotionMath.accelerationFromSpeeds(
          fromMps: double.nan,
          toMps: 5,
          elapsed: const Duration(seconds: 1),
        ),
        isNull,
      );
    });

    test('deadband and plausibility ceiling are applied once, centrally', () {
      expect(MotionMath.deadbandedSpeedMps(0.2), 0); // 0.72 km/h → parked
      expect(MotionMath.deadbandedSpeedMps(1.0), 1.0); // 3.6 km/h → real
      expect(MotionMath.deadbandedSpeedMps(2.0), 2.0);
      expect(MotionMath.deadbandedSpeedMps(60), 0);
      expect(MotionMath.deadbandedSpeedMps(2.0, hasSpeed: false), 0);
      expect(MotionMath.deadbandedSpeedMps(double.nan), 0);
    });

    test('distance and speed helpers reject bad clocks and bad geometry', () {
      final double km = MotionMath.distanceKm(
        fromLat: 30.0444,
        fromLon: 31.2357,
        toLat: 30.0459,
        toLon: 31.2243,
      );
      expect(km, greaterThan(1));
      expect(km, lessThan(2));
      expect(
        MotionMath.speedKmh(distanceKm: km, elapsed: const Duration(hours: 1)),
        closeTo(km, 0.001),
      );
      expect(MotionMath.speedKmh(distanceKm: 1, elapsed: Duration.zero), 0);
      expect(
        MotionMath.speedKmh(
          distanceKm: double.nan,
          elapsed: const Duration(seconds: 1),
        ),
        0,
      );
    });

    test('calm recovery needs time and distance and stays within headroom', () {
      final Duration full = MotionTuning.calmRecoveryFull;
      final double fullKm = MotionTuning.calmRecoveryFullKm;

      expect(
        MotionMath.calmRecoveryCredit(
          currentScore: 60,
          calm: full,
          calmDistanceKm: 0,
        ),
        0,
      );
      expect(
        MotionMath.calmRecoveryCredit(
          currentScore: 60,
          calm: Duration.zero,
          calmDistanceKm: fullKm,
        ),
        0,
      );
      final int credit = MotionMath.calmRecoveryCredit(
        currentScore: 60,
        calm: full,
        calmDistanceKm: fullKm,
      );
      expect(credit, MotionTuning.calmRecoveryMaxCredit);
      expect(credit, lessThanOrEqualTo(100 - 60));
      expect(
        MotionMath.calmRecoveryCredit(
          currentScore: 95,
          calm: full,
          calmDistanceKm: fullKm,
        ),
        5,
      );
      expect(
        MotionMath.calmRecoveryCredit(
          currentScore: 100,
          calm: full,
          calmDistanceKm: fullKm,
        ),
        0,
      );
    });
  });

  group('MotionHistoryWindow', () {
    test('7-day and 30-day windows are inclusive of the end date', () {
      final DateTime end = DateTime(2026, 1, 10, 23, 59);

      expect(
        MotionHistoryWindow.contains(
          day: DateTime(2026, 1, 4, 6),
          endDate: end,
          days: MotionHistoryWindow.days7,
        ),
        isTrue,
      );
      expect(
        MotionHistoryWindow.contains(
          day: DateTime(2026, 1, 3, 6),
          endDate: end,
          days: MotionHistoryWindow.days7,
        ),
        isFalse,
      );
      expect(
        MotionHistoryWindow.contains(
          day: DateTime(2026, 1, 11),
          endDate: end,
          days: MotionHistoryWindow.days7,
        ),
        isFalse,
      );
      expect(
        MotionHistoryWindow.contains(
          day: DateTime(2025, 12, 12),
          endDate: end,
          days: MotionHistoryWindow.days30,
        ),
        isTrue,
      );
      expect(
        MotionHistoryWindow.contains(day: end, endDate: end, days: 0),
        isFalse,
      );
    });
  });
}
