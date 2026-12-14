import 'dart:math' as math;
import 'behavioral_models.dart';

/// محرك الذكاء العلمي والسلوكي (Pure Dart - بدون اعتماديات خارجية)
class ScientificInsightEngine {
  const ScientificInsightEngine();

  /// 1. معادلة مؤشر الرضا السلوكي (Behavioral Satisfaction Score: 0.0 -> 1.0)
  /// يدمج: مدة البقاء + تكرار العودة + ثراء الملاحظات + التقييم السريع (إن وجد)
  double computeBehavioralSatisfaction(PlaceBehaviorInput place) {
    // إشارة البقاء: تتشبع عند 90 دقيقة (دالة أسية ناعمة)
    final dwellMinutes = place.averageDwellTime.inMinutes.clamp(0, 240);
    final dwellSignal = 1.0 - math.exp(-dwellMinutes / 45.0);

    // إشارة العودة: لوغاريتمية عشان الزيارة الثانية والثالثة تفرقوا بقوة
    final revisitSignal = (math.log(1 + place.visitCount) / math.log(10)).clamp(0.0, 1.0);

    // إشارة عمق الملاحظة المكتوبة
    final noteLength = place.notes.trim().length;
    final noteSignal = (noteLength / 80.0).clamp(0.0, 1.0);

    // الدمج الموزون
    double score = (0.35 * dwellSignal) + (0.40 * revisitSignal) + (0.25 * noteSignal);

    // إذا أعطى المستخدم إشارة سريعة (1-Tap Vibe)، ندمجها كمعامل تصحيح
    if (place.explicitVibe != null) {
      score = (0.65 * score) + (0.35 * place.explicitVibe!.weight);
    }

    return score.clamp(0.0, 1.0);
  }

  /// 2. معادلة الحنين والأماكن المنسية ذات القيمة (Ebbinghaus Spatial Nostalgia)
  double computeRevisitNostalgiaScore(PlaceBehaviorInput place, DateTime now) {
    final satisfaction = computeBehavioralSatisfaction(place);
    if (satisfaction < 0.45) return 0.0; // لا نقترح أماكن لم تعجب المستخدم

    final daysSinceLastVisit = now.difference(place.lastVisitedAt).inDays;
    if (daysSinceLastVisit < 21) return 0.0; // زاره قريباً بالفعل

    // منحنى التلاشي الزمني يبلغ ذروته بين 45 و 120 يوماً
    const lambda = 0.018;
    final timeDecayFactor = 1.0 - math.exp(-lambda * daysSinceLastVisit);

    return (satisfaction * timeDecayFactor).clamp(0.0, 1.0);
  }

  /// 3. التصنيف الهجين للأماكن (يحترم القفل اليدوي أولاً، ثم يستنتج تلقائياً)
  CategoryClassificationResult classifyPlace(PlaceBehaviorInput place) {
    if (place.isCategoryLocked) {
      return CategoryClassificationResult(
        category: place.currentCategory,
        confidence: 1.0,
        wasManuallyLocked: true,
      );
    }

    final text = '${place.title} ${place.notes}'.toLowerCase();
    final scores = <PlaceCategory, double>{
      PlaceCategory.restaurant: _keywordScore(text, const [
        'مطعم', 'أكل', 'اكل', 'غدا', 'عشا', 'مشويات', 'بيتزا', 'برجر', 'شاورما',
        'كشري', 'سمك', 'فطار', 'restaurant', 'dinner', 'lunch', 'food', 'burger', 'pizza'
      ]),
      PlaceCategory.cafe: _keywordScore(text, const [
        'كافيه', 'قهوة', 'قهوه', 'لاتيه', 'اسبريسو', 'شاي', 'قعدة', 'موكا',
        'cafe', 'coffee', 'espresso', 'latte', 'bakery'
      ]),
      PlaceCategory.work: _keywordScore(text, const [
        'شغل', 'مكتب', 'شركة', 'شركه', 'اجتماع', 'عميل', 'فرع', 'محطة', 'محطه',
        'work', 'office', 'meeting', 'client', 'branch', 'hq'
      ]),
      PlaceCategory.fitnessHealth: _keywordScore(text, const [
        'جيم', 'تمرين', 'نادي', 'صيدلية', 'صيدليه', 'دكتور', 'عيادة', 'مستشفى',
        'gym', 'workout', 'club', 'pharmacy', 'clinic', 'hospital'
      ]),
      PlaceCategory.shopping: _keywordScore(text, const [
        'مول', 'سوبر ماركت', 'ماركت', 'محل', 'شراء', 'تسوق',
        'mall', 'market', 'store', 'shop', 'supermarket'
      ]),
      PlaceCategory.home: _keywordScore(text, const [
        'البيت', 'بيتي', 'المنزل', 'سكن', 'عمارة', 'شقة',
        'home', 'house', 'apartment'
      ]),
    };

    // تعزيز التصنيف بمدة البقاء (Dwell Time)
    final mins = place.averageDwellTime.inMinutes;
    if (mins >= 360) {
      scores[PlaceCategory.work] = (scores[PlaceCategory.work] ?? 0) + 0.35;
      scores[PlaceCategory.home] = (scores[PlaceCategory.home] ?? 0) + 0.35;
    } else if (mins >= 45 && mins <= 150) {
      scores[PlaceCategory.restaurant] = (scores[PlaceCategory.restaurant] ?? 0) + 0.2;
      scores[PlaceCategory.cafe] = (scores[PlaceCategory.cafe] ?? 0) + 0.2;
    }

    PlaceCategory bestCategory = PlaceCategory.general;
    double bestScore = 0.0;

    scores.forEach((cat, score) {
      if (score > bestScore) {
        bestScore = score;
        bestCategory = cat;
      }
    });

    // عتبة الثقة: لا نغير الأيقونة إلا إذا كانت الثقة >= 0.60
    if (bestScore < 0.60) {
      return const CategoryClassificationResult(
        category: PlaceCategory.general,
        confidence: 0.0,
        wasManuallyLocked: false,
      );
    }

    return CategoryClassificationResult(
      category: bestCategory,
      confidence: bestScore.clamp(0.0, 1.0),
      wasManuallyLocked: false,
    );
  }

  /// 4. حساب نصف قطر الاستكشاف الجغرافي (Radius of Gyration بالكيلومتر)
  double computeRadiusOfGyrationKm(List<({double lat, double lng})> coords) {
    if (coords.length < 2) return 0.0;

    double sumLat = 0.0;
    double sumLng = 0.0;
    for (final c in coords) {
      sumLat += c.lat;
      sumLng += c.lng;
    }
    final centerLat = sumLat / coords.length;
    final centerLng = sumLng / coords.length;

    double sumSqDist = 0.0;
    for (final c in coords) {
      final d = _haversineKm(c.lat, c.lng, centerLat, centerLng);
      sumSqDist += d * d;
    }

    return math.sqrt(sumSqDist / coords.length);
  }

  /// 5. توليد أهم بطاقات الرؤى الشخصية المرتبة بالأولوية (حد أقصى 4 بطاقات)
  List<PersonalInsight> generateInsights({
    required List<PlaceBehaviorInput> unlockedPlaces,
    required MotionRhythmInput motion,
    DateTime? clock,
    double minRelevance = 0.45,
    int maxResults = 4,
  }) {
    final now = clock ?? DateTime.now();
    final insights = <PersonalInsight>[];

    // أ) تحليل إيقاع المشي الأسبوعي (Delta Pace)
    if (motion.walkingKm28DayWeeklyAvg > 0.5) {
      final delta = ((motion.walkingKmLast7Days - motion.walkingKm28DayWeeklyAvg) /
              motion.walkingKm28DayWeeklyAvg) *
          100;
      if (delta.abs() >= 20) {
        final isHigher = delta > 0;
        insights.add(PersonalInsight(
          id: 'pace_delta',
          type: PersonalInsightType.movementPace,
          params: {
            'percent': delta.round(),
            'isHigher': isHigher,
          },
          relevanceScore: (delta.abs() / 100.0).clamp(0.5, 0.95),
        ));
      }
    }

    // ب) تحليل نطاق الاستكشاف (Radius of Gyration)
    final rgKm = computeRadiusOfGyrationKm(motion.recentCoordinates);
    if (rgKm >= 8.0) {
      insights.add(PersonalInsight(
        id: 'exploration_rg',
        type: PersonalInsightType.explorationRadius,
        params: {
          'radiusKm': rgKm.toStringAsFixed(1),
        },
        relevanceScore: (rgKm / 25.0).clamp(0.55, 0.90),
      ));
    }

    // ج) مؤشر الاحتكاك المروري (Traffic Friction)
    final totalDriveMins = motion.drivingTimeLast7Days.inMinutes;
    if (totalDriveMins >= 60) {
      final friction = motion.lowSpeedTrafficTimeLast7Days.inMinutes / totalDriveMins;
      if (friction >= 0.35) {
        insights.add(PersonalInsight(
          id: 'traffic_friction',
          type: PersonalInsightType.trafficFriction,
          params: {
            'percent': (friction * 100).round(),
          },
          relevanceScore: friction.clamp(0.5, 0.88),
        ));
      }
    }

    // د) الأماكن المنسية ذات الرضا السلوكي العالي (Nostalgia)
    PlaceBehaviorInput? topNostalgiaPlace;
    double topNostalgiaScore = 0.0;

    for (final place in unlockedPlaces) {
      final score = computeRevisitNostalgiaScore(place, now);
      if (score > topNostalgiaScore) {
        topNostalgiaScore = score;
        topNostalgiaPlace = place;
      }
    }

    if (topNostalgiaPlace != null && topNostalgiaScore >= minRelevance) {
      final days = now.difference(topNostalgiaPlace.lastVisitedAt).inDays;
      insights.add(PersonalInsight(
        id: 'nostalgia_${topNostalgiaPlace.placeId}',
        type: PersonalInsightType.forgottenGem,
        params: {
          'days': days,
          'placeTitle': topNostalgiaPlace.title,
        },
        relevanceScore: topNostalgiaScore,
        relatedPlaceId: topNostalgiaPlace.placeId,
      ));
    }

    // filtrer and sort
    final filtered = insights
        .where((i) => i.relevanceScore >= minRelevance)
        .toList()
      ..sort((a, b) => b.relevanceScore.compareTo(a.relevanceScore))
      ..take(maxResults);

    return filtered;
  }

  double _keywordScore(String text, List<String> keywords) {
    int hits = 0;
    for (final kw in keywords) {
      if (text.contains(kw)) hits++;
    }
    if (hits == 0) return 0.0;
    return (0.65 + (hits - 1) * 0.15).clamp(0.0, 1.0);
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  double _degToRad(double deg) => deg * (math.pi / 180.0);
}
