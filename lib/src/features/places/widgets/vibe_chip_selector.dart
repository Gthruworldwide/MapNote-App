import 'package:flutter/material.dart';

import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/features/places/widgets/category_display.dart';

/// A compact three‑chip selector for the optional 1‑Tap [PlaceVibe] signal.
///
/// Tapping the currently selected chip clears the value (`null`), because the
/// vibe is optional — the user must be able to take the signal back without
/// re-opening the screen.
class VibeChipSelector extends StatelessWidget {
  const VibeChipSelector({
    super.key,
    required this.vibe,
    required this.onChanged,
  });

  /// The currently stored vibe, or `null` when the user has not chosen one.
  final PlaceVibe? vibe;

  /// Called with the new value, or `null` when the selection is cleared.
  final ValueChanged<PlaceVibe?> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final TextStyle labelStyle =
        theme.textTheme.labelLarge ?? const TextStyle();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final PlaceVibe option in PlaceVibe.values)
          _VibeChip(
            label: option.label(l10n),
            icon: option.icon,
            isSelected: vibe == option,
            labelStyle: labelStyle,
            colors: colors,
            onSelected: () => onChanged(vibe == option ? null : option),
          ),
      ],
    );
  }
}

class _VibeChip extends StatelessWidget {
  const _VibeChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.labelStyle,
    required this.colors,
    required this.onSelected,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final TextStyle labelStyle;
  final ColorScheme colors;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final Color foreground = isSelected
        ? colors.primary
        : colors.onSurfaceVariant;
    return ChoiceChip(
      selected: isSelected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      avatar: Icon(icon, size: 18, color: foreground),
      label: Text(label, style: labelStyle.copyWith(color: foreground)),
      labelPadding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        side: BorderSide(
          color: isSelected
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
      ),
      backgroundColor: colors.surface,
      selectedColor: colors.primary.withValues(alpha: 0.12),
      disabledColor: colors.surface,
    );
  }
}
