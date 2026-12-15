class DailyStoryBuilder {
  const DailyStoryBuilder._();

  /// Builds a warm, conversational story in Arabic or English.
  static String build({
    required String localeCode,
    required double distanceKm,
    required int steps,
    required int smoothnessPercent,
    required List<String> visitedPlaceNames,
  }) {
    final bool ar = localeCode.toLowerCase().startsWith('ar');
    final bool moved = distanceKm >= 0.05 || steps > 0;
    final String km = distanceKm.toStringAsFixed(1);
    final String timeline = visitedPlaceNames
        .where((String n) => n.trim().isNotEmpty)
        .take(4)
        .join(' ← ');

    if (!moved) {
      return ar
          ? '🌙 يوم هادي لحد دلوقتي... مفيش حركة كتير. لما تتحرك هحكيلك حكاية يومك هنا 😉'
          : "🌙 Quiet day so far... not much movement yet. Once you get going, I'll tell your day story here 😉";
    }

    final String smoothnessLine = _smoothnessLine(ar, smoothnessPercent);
    final String stepsPart = steps > 0
        ? (ar ? '، وعملت $steps خطوة 👣' : ', and you took $steps steps 👣')
        : '';

    if (timeline.isNotEmpty) {
      return ar
          ? '🚗 النهاردة اتحركت $km كم، وعدّيت على $timeline$stepsPart. $smoothnessLine'
          : '🚗 Today you moved $km km, passing by $timeline$stepsPart. $smoothnessLine';
    }

    return ar
        ? '🚗 النهاردة اتحركت $km كم$stepsPart. $smoothnessLine'
        : '🚗 Today you moved $km km$stepsPart. $smoothnessLine';
  }

  static String _smoothnessLine(bool ar, int smoothnessPercent) {
    if (smoothnessPercent >= 90) {
      return ar
          ? 'وسواقتك كانت رايقة جداً 🧘‍♂️ ($smoothnessPercent%).'
          : 'Your driving was super smooth 🧘‍♂️ ($smoothnessPercent%).';
    }
    if (smoothnessPercent >= 70) {
      return ar
          ? 'سواقتك كانت كويسة وهادية 🙂 ($smoothnessPercent%).'
          : 'Your driving was calm and steady 🙂 ($smoothnessPercent%).';
    }
    if (smoothnessPercent >= 50) {
      return ar
          ? 'في شوية زحمة وفرامل زيادة شوية 😅 ($smoothnessPercent%).'
          : 'A bit of stop-and-go today 😅 ($smoothnessPercent%).';
    }
    return ar
        ? 'الطريق كان متعب وفيه فرامل كتير 😤 ($smoothnessPercent%) — خليك على مهلك.'
        : 'Tough road with lots of braking 😤 ($smoothnessPercent%) — take it easy.';
  }
}
