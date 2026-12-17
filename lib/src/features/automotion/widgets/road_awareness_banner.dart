import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/app_providers.dart';
import '../../../services/road_awareness_engine.dart';

/// Subtle, non-blocking banner for road-awareness alerts (speed bumps,
/// roundabouts, forward saved places and fatigue reminders).
///
/// Mounted above the navigator from `MaterialApp.builder`, so it never
/// disturbs the current route or interrupts audio. Auto-hides after a few
/// seconds.
class RoadAwarenessBanner extends ConsumerStatefulWidget {
  const RoadAwarenessBanner({super.key});

  static const Duration visibleDuration = Duration(seconds: 6);

  @override
  ConsumerState<RoadAwarenessBanner> createState() =>
      _RoadAwarenessBannerState();
}

class _RoadAwarenessBannerState extends ConsumerState<RoadAwarenessBanner> {
  RoadAlert? _visible;
  Timer? _hideTimer;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _show(RoadAlert alert) {
    _hideTimer?.cancel();
    setState(() => _visible = alert);
    _hideTimer = Timer(RoadAwarenessBanner.visibleDuration, () {
      if (!mounted) return;
      setState(() => _visible = null);
    });
  }

  String _message(AppLocalizations l10n, RoadAlert alert) {
    final int distance = alert.distanceMeters.round();
    switch (alert.type) {
      case RoadAlertType.speedBump:
        return l10n.roadAlertSpeedBump(distance);
      case RoadAlertType.roundabout:
        return l10n.roadAlertRoundabout(distance);
      case RoadAlertType.pothole:
        return l10n.roadAlertPothole(distance);
      case RoadAlertType.speedCamera:
        return l10n.roadAlertSpeedCamera(distance);
      case RoadAlertType.savedPlace:
        return l10n.roadAlertPlaceAhead(
          alert.placeEmoji ?? '📍',
          alert.placeName ?? '',
          distance,
        );
      case RoadAlertType.fatigue:
        return l10n.roadAlertFatigue;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(automotionAvailableProvider)) {
      return const SizedBox.shrink();
    }
    ref.listen<RoadAwarenessState>(roadAwarenessProvider, (
      RoadAwarenessState? previous,
      RoadAwarenessState next,
    ) {
      final RoadAlert? alert = next.activeAlert;
      if (alert == null) return;
      final RoadAlert? previousAlert = previous?.activeAlert;
      if (previousAlert != null && identical(previousAlert, alert)) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _show(alert);
      });
    });

    final RoadAlert? alert = _visible;
    if (alert == null) return const SizedBox.shrink();

    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
        child: Align(
          alignment: AlignmentDirectional.topCenter,
          child: Semantics(
            liveRegion: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppRadii.row),
                border: Border.all(color: colors.outlineVariant),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: theme.shadowColor.withValues(alpha: 0.16),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
                child: Text(
                  _message(l10n, alert),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
