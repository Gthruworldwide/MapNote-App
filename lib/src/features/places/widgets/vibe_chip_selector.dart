import 'package:flutter/material.dart';

import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/theme/app_theme.dart';

/// Compact emoji mood chips for the optional 1‑Tap [PlaceVibe] signal.
///
/// Tapping the currently selected chip clears the value (`null`).
class VibeChipSelector extends StatelessWidget {
  const VibeChipSelector({
    super.key,
    required this.vibe,
    required this.onChanged,
  });

  final PlaceVibe? vibe;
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
          _MoodChip(
            label: _label(l10n, option),
            isSelected: vibe == option,
            labelStyle: labelStyle,
            colors: colors,
            onSelected: () => onChanged(vibe == option ? null : option),
          ),
      ],
    );
  }

  static String _label(AppLocalizations l10n, PlaceVibe vibe) {
    switch (vibe) {
      case PlaceVibe.positive:
        return l10n.moodSmooth;
      case PlaceVibe.neutral:
        return l10n.moodOkay;
      case PlaceVibe.negative:
        return l10n.moodCrowded;
    }
  }
}

class _MoodChip extends StatelessWidget {
  const _MoodChip({
    required this.label,
    required this.isSelected,
    required this.labelStyle,
    required this.colors,
    required this.onSelected,
  });

  final String label;
  final bool isSelected;
  final TextStyle labelStyle;
  final ColorScheme colors;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final Color foreground = isSelected ? colors.primary : colors.onSurfaceVariant;
    return ChoiceChip(
      selected: isSelected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      label: Text(label, style: labelStyle.copyWith(color: foreground)),
      labelPadding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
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
    );
  }
}
