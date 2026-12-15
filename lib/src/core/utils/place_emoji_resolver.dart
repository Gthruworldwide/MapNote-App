import '../../data/models/place.dart';
import '../../../domain/science/behavioral_models.dart';

/// Resolves a display emoji for a [Place].
///
/// Priority: user-chosen [Place.emoji] > inferred from name/category > 📍.
class PlaceEmojiResolver {
  const PlaceEmojiResolver._();

  /// Emojis offered in the picker (curated, expressive, small).
  static const List<String> pickerEmojis = <String>[
    '📍', '🏠', '🏢', '⛽', '☕', '🍔', '🛠️', '🕌', '🏥', '🏫',
    '🛒', '🏋️', '💊', '🏦', '🚗', '🌳', '🏨', '🍕', '📦', '⭐',
  ];

  /// Emoji used when nothing matches.
  static const String fallback = '📍';

  /// Returns the emoji to display for [place].
  static String resolve(Place place) {
    final String? chosen = place.emoji?.trim();
    if (chosen != null && chosen.isNotEmpty) return chosen;
    return inferFromNameAndCategory(name: place.name, category: place.category);
  }

  /// Infers an emoji from a place [name] (Arabic/English) and optional [category].
  static String inferFromNameAndCategory({
    required String name,
    PlaceCategory category = PlaceCategory.general,
  }) {
    final String n = name.toLowerCase().trim();

    // Fuel stations (check before generic place words).
    if (_containsAny(n, const <String>[
      'محطة', 'محطه', 'بنزين', 'بنزينة', 'وقود', 'سولار', 'ديزل',
      'سي بي سي', 'سيبيسي', 'cbc', 'بترومين', 'petromin', 'وطنية', 'وطنيه',
      'اولي انرجي', 'أولي إنرجي', 'اولي إنرجي', 'اولى انرجي', 'ola energy',
      'شل', 'shell', 'توتال', 'total', 'موبيل', 'mobil', 'كالتكس', 'caltex',
      'gas station', 'fuel', 'petrol',
    ])) {
      return '⛽';
    }

    // Home.
    if (_containsAny(n, const <String>[
      'البيت', 'منزل', 'بيتي', 'دار', 'home', 'house',
    ])) {
      return '🏠';
    }

    // Work / office.
    if (_containsAny(n, const <String>[
      'شركة', 'شركه', 'مكتب', 'عمل', 'الشغل', 'office', 'work', 'company',
    ])) {
      return '🏢';
    }

    // Coffee / cafe.
    if (_containsAny(n, const <String>[
      'قهوة', 'قهوه', 'كافيه', 'كافيه', 'coffee', 'cafe', 'café', 'starbucks', 'ستاربكس',
    ])) {
      return '☕';
    }

    // Mechanic / service.
    if (_containsAny(n, const <String>[
      'صيانة', 'صيانه', 'ميكانيكي', 'ميكانكي', 'ورشة', 'ورشه', 'تصليح',
      'mechanic', 'service', 'repair', 'workshop',
    ])) {
      return '🛠️';
    }

    // Restaurant / food.
    if (_containsAny(n, const <String>[
      'مطعم', 'أكل', 'اكل', 'restaurant', 'food', 'burger', 'برجر', 'pizza', 'بيتزا',
    ])) {
      return '🍔';
    }

    // Mosque.
    if (_containsAny(n, const <String>['مسجد', 'جامع', 'mosque'])) {
      return '🕌';
    }

    // Hospital / clinic.
    if (_containsAny(n, const <String>[
      'مستشفى', 'مستشفي', 'عيادة', 'عياده', 'دكتور', 'hospital', 'clinic',
    ])) {
      return '🏥';
    }

    // School / university.
    if (_containsAny(n, const <String>[
      'مدرسة', 'مدرسه', 'جامعة', 'جامعه', 'school', 'university', 'college',
    ])) {
      return '🏫';
    }

    // Supermarket / grocery.
    if (_containsAny(n, const <String>[
      'سوبر', 'ماركت', 'بقالة', 'بقاله', 'market', 'grocery', 'supermarket',
    ])) {
      return '🛒';
    }

    // Pharmacy.
    if (_containsAny(n, const <String>['صيدلية', 'صيدليه', 'pharmacy'])) {
      return '💊';
    }

    // Gym.
    if (_containsAny(n, const <String>['جيم', 'نادي', 'gym', 'fitness'])) {
      return '🏋️';
    }

    // Category-based fallback when name gives no clue.
    switch (category) {
      case PlaceCategory.home:
        return '🏠';
      case PlaceCategory.cafe:
        return '☕';
      case PlaceCategory.restaurant:
        return '🍔';
      case PlaceCategory.shopping:
        return '🛒';
      case PlaceCategory.work:
        return '🏢';
      case PlaceCategory.fitnessHealth:
        return '🏋️';
      case PlaceCategory.outdoorsTravel:
        return '🌳';
      case PlaceCategory.general:
        return fallback;
    }
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final String needle in needles) {
      if (haystack.contains(needle)) return true;
    }
    return false;
  }

  /// Whether [place] matches the emoji filter chip [filter].
  ///
  /// Mood filters (`😍`, `😐`, `😤`) match by [Place.vibe]. Other filters match
  /// by the resolved place emoji.
  static bool matchesEmojiFilter(Place place, String? filter) {
    if (filter == null) return true;
    if (filter == '😍') return place.vibe == PlaceVibe.positive;
    if (filter == '😐') return place.vibe == PlaceVibe.neutral;
    if (filter == '😤') return place.vibe == PlaceVibe.negative;
    return resolve(place) == filter;
  }
}
