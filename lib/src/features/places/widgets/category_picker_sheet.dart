import 'package:flutter/material.dart';

import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/features/places/widgets/category_display.dart';

/// The outcome of [showCategoryPickerSheet].
class CategoryPickerResult {
  const CategoryPickerResult({required this.category, required this.isLocked});

  /// The category the user picked (or the auto‑detected one).
  final PlaceCategory category;

  /// `false` means "reset to auto": the engine is free to re‑classify the place
  /// on the next save. `true` means the user pinned this category.
  final bool isLocked;
}

/// Shows the hybrid category picker.
///
/// The first row resets the place to **auto** classification; the eight rows
/// below pin a category manually (which sets `isCategoryLocked`). Returns
/// `null` when the sheet is dismissed without a choice.
Future<CategoryPickerResult?> showCategoryPickerSheet({
  required BuildContext context,
  required PlaceCategory currentCategory,
  required PlaceCategory autoCategory,
  required bool isCategoryLocked,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final ThemeData theme = Theme.of(context);
  final bool isAuto = !isCategoryLocked;

  return showModalBottomSheet<CategoryPickerResult>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 8),
                child: Text(l10n.selectCategory, style: theme.textTheme.titleMedium),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsetsDirectional.only(bottom: 8),
                  children: <Widget>[
                    _CategoryTile(
                      icon: Icons.auto_awesome_outlined,
                      label: l10n.categoryAuto,
                      subtitle: autoCategory.label(l10n),
                      isSelected: isAuto,
                      onTap: () => Navigator.of(sheetContext).pop(
                        CategoryPickerResult(
                          category: autoCategory,
                          isLocked: false,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    for (final PlaceCategory category in PlaceCategory.values)
                      _CategoryTile(
                        icon: category.icon,
                        label: category.label(l10n),
                        isSelected: !isAuto && category == currentCategory,
                        onTap: () => Navigator.of(sheetContext).pop(
                          CategoryPickerResult(
                            category: category,
                            isLocked: true,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final String? subtitleText = subtitle;

    return ListTile(
      leading: Icon(icon, color: isSelected ? colors.primary : null),
      title: Text(
        label,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: isSelected ? colors.primary : null,
          fontWeight: isSelected ? FontWeight.w600 : null,
        ),
      ),
      subtitle: subtitleText == null ? null : Text(subtitleText),
      trailing: isSelected
          ? Icon(Icons.check_rounded, color: colors.primary)
          : null,
      onTap: onTap,
    );
  }
}
