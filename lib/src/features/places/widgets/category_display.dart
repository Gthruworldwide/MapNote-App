import 'package:flutter/material.dart';

import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';

/// Single source of truth for how a [PlaceCategory] is presented.
///
/// Keeping the icon and the localized label in one place means the home card,
/// the add screen and the detail screen can never disagree about what a
/// category looks like.
extension PlaceCategoryPresentation on PlaceCategory {
  /// The outline icon that represents this category.
  ///
  /// Icons are direction agnostic, so they need no RTL mirroring.
  IconData get icon => switch (this) {
    PlaceCategory.restaurant => Icons.restaurant_outlined,
    PlaceCategory.cafe => Icons.local_cafe_outlined,
    PlaceCategory.work => Icons.work_outline,
    PlaceCategory.home => Icons.home_outlined,
    PlaceCategory.shopping => Icons.shopping_bag_outlined,
    PlaceCategory.fitnessHealth => Icons.fitness_center_outlined,
    PlaceCategory.outdoorsTravel => Icons.terrain_outlined,
    PlaceCategory.general => Icons.place_outlined,
  };

  /// The localized label for this category.
  String label(AppLocalizations l10n) => switch (this) {
    PlaceCategory.restaurant => l10n.categoryRestaurant,
    PlaceCategory.cafe => l10n.categoryCafe,
    PlaceCategory.work => l10n.categoryWork,
    PlaceCategory.home => l10n.categoryHome,
    PlaceCategory.shopping => l10n.categoryShopping,
    PlaceCategory.fitnessHealth => l10n.categoryFitnessHealth,
    PlaceCategory.outdoorsTravel => l10n.categoryOutdoorsTravel,
    PlaceCategory.general => l10n.categoryGeneral,
  };
}

/// The localized label for a [PlaceVibe].
extension PlaceVibePresentation on PlaceVibe {
  String label(AppLocalizations l10n) => switch (this) {
    PlaceVibe.positive => l10n.vibePositive,
    PlaceVibe.neutral => l10n.vibeNeutral,
    PlaceVibe.negative => l10n.vibeNegative,
  };

  /// The sentiment icon for this vibe. Colour is never the only cue: the icon
  /// and the localized label carry the meaning on their own.
  IconData get icon => switch (this) {
    PlaceVibe.positive => Icons.sentiment_satisfied_alt_outlined,
    PlaceVibe.neutral => Icons.sentiment_neutral_outlined,
    PlaceVibe.negative => Icons.sentiment_dissatisfied_outlined,
  };
}
