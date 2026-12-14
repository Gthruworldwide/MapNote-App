/// التصنيفات الأساسية للأماكن في حياة المستخدم
enum PlaceCategory {
  restaurant,
  cafe,
  work,
  home,
  shopping,
  fitnessHealth,
  outdoorsTravel,
  general,
}

/// إشارة التقييم السريعة الاختيارية (1-Tap Vibe)
enum PlaceVibe {
  positive(1.0),
  neutral(0.5),
  negative(0.0);

  final double weight;
  const PlaceVibe(this.weight);
}

/// مدخلات السلوك لمكان واحد (تُمرر فقط للأماكن غير المقفلة من SafePlacesGateway)
class PlaceBehaviorInput {
  final String placeId;
  final String title;
  final String notes;
  final double latitude;
  final double longitude;
  final int visitCount;
  final Duration averageDwellTime;
  final DateTime lastVisitedAt;
  final PlaceCategory currentCategory;
  final bool isCategoryLocked; // true إذا اختارها المستخدم يدوياً
  final PlaceVibe? explicitVibe;

  const PlaceBehaviorInput({
    required this.placeId,
    required this.title,
    required this.notes,
    required this.latitude,
    required this.longitude,
    required this.visitCount,
    required this.averageDwellTime,
    required this.lastVisitedAt,
    this.currentCategory = PlaceCategory.general,
    this.isCategoryLocked = false,
    this.explicitVibe,
  });
}

/// ملخص بيانات الحركة من AutoMotion للمقارنة بين الأسبوع الحالي والمتوسط الشهري
class MotionRhythmInput {
  final double walkingKmLast7Days;
  final double walkingKm28DayWeeklyAvg;
  final Duration drivingTimeLast7Days;
  final Duration lowSpeedTrafficTimeLast7Days; // سرعة < 10 كم/س
  final List<({double lat, double lng})> recentCoordinates;

  const MotionRhythmInput({
    required this.walkingKmLast7Days,
    required this.walkingKm28DayWeeklyAvg,
    required this.drivingTimeLast7Days,
    required this.lowSpeedTrafficTimeLast7Days,
    required this.recentCoordinates,
  });
}

/// نتيجة التصنيف الهجين (تلقائي / يدوي)
class CategoryClassificationResult {
  final PlaceCategory category;
  final double confidence; // من 0.0 إلى 1.0
  final bool wasManuallyLocked;

  const CategoryClassificationResult({
    required this.category,
    required this.confidence,
    required this.wasManuallyLocked,
  });
}

enum PersonalInsightType {
  favoriteSpot, // مكان ذو رضا سلوكي عالي
  forgottenGem, // مكان مفضل لم يُزر منذ فترة
  movementPace, // تغير إيقاع المشي والحركة
  explorationRadius, // توسع نطاق الاستكشاف الجغرافي
  trafficFriction, // كفاءة الوقت في القيادة والزحمة
}

/// بطاقة الرؤية الشخصية النهائية الجاهزة للعرض في الواجهة.
/// تُملأ حقل الـ params بالمعلومات الرقمية المطلوبة، وترفع طبقة الواجهة
/// الترجمة من خلال `app_en.arb` / `app_ar.arb` باستخدام هذه المفاتيح.
class PersonalInsight {
  final String id;
  final PersonalInsightType type;
  final Map<String, dynamic> params; // مثل: {'percent': 35, 'days': 78, 'placeTitle': '...'}
  final double relevanceScore; // من 0.0 إلى 1.0، لترتيب أهم 3-4 رؤى فقط
  final String? relatedPlaceId;

  const PersonalInsight({
    required this.id,
    required this.type,
    required this.params,
    required this.relevanceScore,
    this.relatedPlaceId,
  });
}
