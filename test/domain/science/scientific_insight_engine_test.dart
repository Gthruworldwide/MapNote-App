import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/domain/science/science.dart';

void main() {
  final engine = const ScientificInsightEngine();
  final baseTime = DateTime(2026, 12, 14, 12);

  group('Behavioral Satisfaction Score', () {
    test('returns near 0 for zero dwell, 0 visits, and empty notes', () {
      final place = PlaceBehaviorInput(
        placeId: '1',
        title: 'Test',
        notes: '',
        latitude: 30.0,
        longitude: 31.0,
        visitCount: 0,
        averageDwellTime: Duration.zero,
        lastVisitedAt: baseTime,
      );
      expect(engine.computeBehavioralSatisfaction(place), closeTo(0.0, 0.01));
    });

    test('scores high for long dwell, repeated visits, rich notes, and positive vibe', () {
      final place = PlaceBehaviorInput(
        placeId: '2',
        title: 'Favorite Cafe',
        notes: 'قهوة ممتازة ومكان هادي للشغل والتركيز دايماً بطلب لاتيه هنا',
        latitude: 30.0,
        longitude: 31.0,
        visitCount: 8,
        averageDwellTime: const Duration(minutes: 110),
        lastVisitedAt: baseTime,
        explicitVibe: PlaceVibe.positive,
      );
      expect(engine.computeBehavioralSatisfaction(place), greaterThan(0.85));
    });
  });

  group('Ebbinghaus Revisit Nostalgia', () {
    test('returns 0 if visited within 21 days', () {
      final place = PlaceBehaviorInput(
        placeId: '3',
        title: 'Recent Spot',
        notes: 'مكان جميل جداً',
        latitude: 30.0,
        longitude: 31.0,
        visitCount: 6,
        averageDwellTime: const Duration(minutes: 90),
        lastVisitedAt: baseTime.subtract(const Duration(days: 15)),
        explicitVibe: PlaceVibe.positive,
      );
      expect(engine.computeRevisitNostalgiaScore(place, baseTime), 0.0);
    });

    test('peaks for high-satisfaction place unvisited for 75 days', () {
      final place = PlaceBehaviorInput(
        placeId: '4',
        title: 'Old Gem',
        notes: 'أحلى مشويات في المنطقة وقعدة رايقة',
        latitude: 30.0,
        longitude: 31.0,
        visitCount: 7,
        averageDwellTime: const Duration(minutes: 100),
        lastVisitedAt: baseTime.subtract(const Duration(days: 75)),
        explicitVibe: PlaceVibe.positive,
      );
      expect(engine.computeRevisitNostalgiaScore(place, baseTime), greaterThan(0.60));
    });
  });

  group('Hybrid Place Classification', () {
    test('respects manual lock over keyword inference', () {
      final place = PlaceBehaviorInput(
        placeId: '5',
        title: 'مطعم وكافيه',
        notes: 'غدا وعشا وقهوة',
        latitude: 30.0,
        longitude: 31.0,
        visitCount: 2,
        averageDwellTime: const Duration(minutes: 60),
        lastVisitedAt: baseTime,
        currentCategory: PlaceCategory.work,
        isCategoryLocked: true,
      );
      final result = engine.classifyPlace(place);
      expect(result.category, PlaceCategory.work);
      expect(result.wasManuallyLocked, isTrue);
    });

    test('infers restaurant automatically when confidence >= 0.60', () {
      final place = PlaceBehaviorInput(
        placeId: '6',
        title: 'كبابجي الشرق',
        notes: 'مشويات وغدا ممتاز',
        latitude: 30.0,
        longitude: 31.0,
        visitCount: 3,
        averageDwellTime: const Duration(minutes: 75),
        lastVisitedAt: baseTime,
      );
      final result = engine.classifyPlace(place);
      expect(result.category, PlaceCategory.restaurant);
      expect(result.confidence, greaterThanOrEqualTo(0.60));
    });
  });

  group('Spatial Geometry & Insight Generation', () {
    test('computes Radius of Gyration accurately', () {
      final coords = [
        (lat: 30.0000, lng: 31.0000),
        (lat: 30.1800, lng: 31.0000), // ~20 كم شمالاً
      ];
      expect(engine.computeRadiusOfGyrationKm(coords), closeTo(10.0, 0.3));
    });

    test('generates prioritized insights capped at 4', () {
      final places = [
        PlaceBehaviorInput(
          placeId: '7',
          title: 'كافيه النيل',
          notes: 'مكان هادي ومفضل للقراءة والقهوة',
          latitude: 30.0,
          longitude: 31.0,
          visitCount: 9,
          averageDwellTime: const Duration(minutes: 95),
          lastVisitedAt: baseTime.subtract(const Duration(days: 80)),
          explicitVibe: PlaceVibe.positive,
        ),
      ];
      const motion = MotionRhythmInput(
        walkingKmLast7Days: 22.0,
        walkingKm28DayWeeklyAvg: 12.0,
        drivingTimeLast7Days: Duration(minutes: 180),
        lowSpeedTrafficTimeLast7Days: Duration(minutes: 80),
        recentCoordinates: [
          (lat: 29.96, lng: 30.92),
          (lat: 30.15, lng: 31.20),
        ],
      );

      final insights = engine.generateInsights(
        unlockedPlaces: places,
        motion: motion,
        clock: baseTime,
      );

      expect(insights.length, 4);
      expect(insights.first.relevanceScore, greaterThanOrEqualTo(insights.last.relevanceScore));
    });

    test('filters insights by minRelevance', () {
      final places = [
        PlaceBehaviorInput(
          placeId: '8',
          title: 'كافيه هادئ',
          notes: 'مكان ممتاز للدراسة',
          latitude: 30.0,
          longitude: 31.0,
          visitCount: 5,
          averageDwellTime: const Duration(minutes: 50),
          lastVisitedAt: baseTime,
          explicitVibe: PlaceVibe.positive,
        ),
      ];
      const motion = MotionRhythmInput(
        walkingKmLast7Days: 5.0,
        walkingKm28DayWeeklyAvg: 8.0,
        drivingTimeLast7Days: Duration(minutes: 30),
        lowSpeedTrafficTimeLast7Days: Duration(minutes: 10),
        recentCoordinates: [
          (lat: 30.0, lng: 31.0),
        ],
      );

      // Very low relevance insights should be filtered out with high minRelevance
      final highRelevance =
          engine.generateInsights(unlockedPlaces: places, motion: motion, minRelevance: 0.80);
      expect(highRelevance.length, 0);

      // Lower threshold should include some insights
      final lowRelevance =
          engine.generateInsights(unlockedPlaces: places, motion: motion, minRelevance: 0.30);
      expect(lowRelevance.length, greaterThan(0));
    });
  });
}
