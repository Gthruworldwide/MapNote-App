import 'package:flutter/material.dart';

import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/features/places/widgets/category_display.dart';

/// A compact, pill‑shaped badge showing a place's [PlaceCategory] icon and
/// localized label, with an optional lock indicator when the category was
/// chosen manually by the user.
///
/// All colours resolve through [ColorScheme] / [AppColors] and all spacing uses
/// directional insets, so the badge mirrors correctly in Arabic.
class CategoryIconBadge extends StatelessWidget {
  const CategoryIconBadge({
    super.key,
    required this.category,
    this.isLocked = false,
    this.onTap,
    this.dense = false,
  });

  /// The category to present.
  final PlaceCategory category;

  /// Whether the category is pinned by the user (shows a lock glyph).
  final bool isLocked;

  /// When non-null the badge becomes tappable (opens the category picker).
  final VoidCallback? onTap;

  /// A smaller variant for list rows.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final double iconSize = dense ? 14 : 16;

    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(category.icon, size: iconSize, color: colors.primary),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            category.label(l10n),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (isLocked) ...<Widget>[
          const SizedBox(width: 4),
          Icon(
            Icons.lock_rounded,
            size: dense ? 11 : 12,
            color: colors.primary,
            semanticLabel: l10n.categoryLocked,
          ),
        ],
      ],
    );

    final BorderRadius radius = BorderRadius.circular(AppRadii.pill);
    final Widget badge = Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.10),
        borderRadius: radius,
        border: Border.all(color: colors.primary.withValues(alpha: 0.22)),
      ),
      child: content,
    );

    if (onTap == null) return badge;

    return Semantics(
      button: true,
      label: l10n.selectCategory,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: badge,
        ),
      ),
    );
  }
}
