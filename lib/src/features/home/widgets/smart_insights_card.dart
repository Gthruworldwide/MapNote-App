import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/config/app_config.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/data/models/agent_insight.dart';
import 'package:routenote/src/features/home/widgets/smart_insights_widget.dart';
import 'package:routenote/src/features/place_detail/place_detail_screen.dart';
import 'package:routenote/src/features/settings/account_settings_screen.dart';
import 'package:routenote/src/features/settings/location_settings_screen.dart';
import 'package:routenote/src/providers/app_providers.dart';

/// A "Smart Insights" card for the Home screen that surfaces **only actionable
/// status alerts** (not signed in / backup issue / tracking paused).
///
/// Each alert is tappable and opens the exact settings screen that fixes it.
/// When there are zero active alerts the card is completely hidden.
class SmartInsightsCard extends ConsumerWidget {
  const SmartInsightsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Work Edition surfaces fleet/operations metrics (stations, manager contact
    // coverage, pending admin approvals) instead of personal alerts.
    if (ref.watch(appEditionProvider) == AppEdition.work) {
      return const SmartInsightsWidget();
    }

    final List<AgentInsight> insights = _alertsFrom(
      ref.watch(agentProvider).value,
    );
    if (insights.isEmpty) return const SizedBox.shrink();

    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    return Card(
      margin: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 8),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.auto_awesome,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.smartInsightsTitle,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: l10n.smartInsightsRefresh,
                  onPressed: () => ref.read(agentProvider.notifier).refresh(),
                  icon: const Icon(Icons.refresh, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsetsDirectional.only(end: 8),
              child: SmartInsightsList(),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bare list of actionable alert tiles, used inside the Home card and the
/// Settings section (which supplies its own header). Renders nothing when no
/// alerts are active.
class SmartInsightsList extends ConsumerWidget {
  const SmartInsightsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AgentInsight> insights = _alertsFrom(
      ref.watch(agentProvider).value,
    );
    if (insights.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: insights
          .map((AgentInsight insight) => _InsightTile(insight: insight))
          .toList(growable: false),
    );
  }
}

List<AgentInsight> _alertsFrom(List<AgentInsight>? raw) {
  return (raw ?? const <AgentInsight>[])
      .where((AgentInsight insight) => insight.isActionableAlert)
      .toList(growable: false);
}

class _InsightTile extends StatelessWidget {
  const _InsightTile({required this.insight});

  final AgentInsight insight;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ({String title, String body}) text = _resolveText(l10n, insight);
    final (IconData, Color) style = _severityStyle(
      theme,
      insight.severity,
      insight.kind,
    );
    final IconData icon = style.$1;
    final Color color = style.$2;
    final VoidCallback? onTap = _onTapFor(context, insight);

    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(text.title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  text.body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, top: 2),
              child: Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadii.row),
      onTap: onTap,
      child: content,
    );
  }
}

VoidCallback? _onTapFor(BuildContext context, AgentInsight insight) {
  final bool opensAccount =
      insight.action == AgentInsightAction.openAccount ||
      insight.action == AgentInsightAction.openSettings ||
      insight.action == AgentInsightAction.syncNow ||
      insight.kind == AgentInsightKind.notSignedIn ||
      insight.kind == AgentInsightKind.staleBackup ||
      insight.kind == AgentInsightKind.syncIssues ||
      insight.kind == AgentInsightKind.networkWarning;
  if (opensAccount) {
    return () => _push(context, const AccountSettingsScreen());
  }

  final bool opensLocation =
      insight.action == AgentInsightAction.openLocation ||
      insight.kind == AgentInsightKind.trackingPaused;
  if (opensLocation) {
    return () => _push(context, const LocationSettingsScreen());
  }

  final String? relatedPlaceId = insight.relatedPlaceId;
  if (relatedPlaceId != null) {
    return () => _push(context, PlaceDetailScreen(placeId: relatedPlaceId));
  }
  return null;
}

void _push(BuildContext context, Widget screen) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

({String title, String body}) _resolveText(
  AppLocalizations l10n,
  AgentInsight insight,
) {
  switch (insight.kind) {
    case AgentInsightKind.custom:
      return (title: insight.customTitle ?? '', body: insight.customBody ?? '');
    case AgentInsightKind.notSignedIn:
      return (
        title: l10n.insightNotSignedInTitle,
        body: l10n.insightNotSignedInBody,
      );
    case AgentInsightKind.trackingPaused:
      return (
        title: l10n.insightTrackingPausedTitle,
        body: l10n.insightTrackingPausedBody,
      );
    case AgentInsightKind.welcome:
      return (title: l10n.insightWelcomeTitle, body: l10n.insightWelcomeBody);
    case AgentInsightKind.nearbyDuplicates:
      return (
        title: l10n.insightNearbyDuplicatesTitle,
        body: l10n.insightNearbyDuplicatesBody(_int(insight, 'count', 2)),
      );
    case AgentInsightKind.unorganizedPlaces:
      return (
        title: l10n.insightUnorganizedTitle,
        body: l10n.insightUnorganizedBody(_int(insight, 'count', 0)),
      );
    case AgentInsightKind.syncIssues:
      return (
        title: l10n.insightSyncIssuesTitle,
        body: l10n.insightSyncIssuesBody(_int(insight, 'count', 1)),
      );
    case AgentInsightKind.networkWarning:
      return (
        title: l10n.insightNetworkWarningTitle,
        body: l10n.insightNetworkWarningBody,
      );
    case AgentInsightKind.parseIssues:
      return (
        title: l10n.insightParseIssuesTitle,
        body: l10n.insightParseIssuesBody(_int(insight, 'count', 2)),
      );
    case AgentInsightKind.staleBackup:
      final int days = _int(insight, 'days', 0);
      return (
        title: l10n.insightStaleBackupTitle,
        body: days <= 0
            ? l10n.insightStaleBackupNeverBody
            : l10n.insightStaleBackupBody(days),
      );
    case AgentInsightKind.pinFavorites:
      return (
        title: l10n.insightPinFavoritesTitle,
        body: l10n.insightPinFavoritesBody(_int(insight, 'count', 0)),
      );
    case AgentInsightKind.optimization:
      return (
        title: l10n.insightOptimizationTitle,
        body: l10n.insightOptimizationBody,
      );
    case AgentInsightKind.motionSummary:
      // Weather-driven care alerts reuse this kind; render them with
      // conversational emoji-rich copy.
      final String wid = insight.id;
      if (wid == 'imminent-rain') {
        return (title: l10n.weatherCareTitle, body: l10n.weatherCareRainImminent);
      }
      if (wid == 'low-visibility' || wid.startsWith('lv-hour-')) {
        return (title: l10n.weatherCareTitle, body: l10n.weatherCareFog);
      }
      if (wid == 'extreme-heat' || wid.startsWith('eh-hour-') || wid.startsWith('extreme-daily-')) {
        final double t = _double(insight, 'temperatureC', 0);
        return (title: l10n.weatherCareTitle, body: l10n.weatherCareHeat(t.toStringAsFixed(0)));
      }
      if (wid == 'rain-snow-wind') {
        return (title: l10n.weatherCareTitle, body: l10n.weatherCareRainWind);
      }
      if (wid == 'cold-drop' || wid.startsWith('cd-hour-') || wid.startsWith('cold-daily-')) {
        final double t = _double(insight, 'temperatureC', 0);
        return (title: l10n.weatherCareTitle, body: l10n.weatherCareCold(t.toStringAsFixed(0)));
      }
      if (wid.startsWith('severe-')) {
        final String desc = (insight.params['alertDescription'] as String?) ?? '';
        return (title: l10n.weatherCareTitle, body: l10n.weatherCareSevere(desc));
      }
      // The distances are measured numbers, never estimates: the tracker
      // persists walk / run / vehicle kilometres and the day's step total, and
      // the card only restates them.
      String km(String key) =>
          '${_double(insight, key, 0).toStringAsFixed(1)} ${l10n.kmUnit}';
      final int steps = _int(insight, 'steps', 0);
      return (
        title: l10n.insightMotionSummaryTitle,
        body: steps > 0
            ? l10n.insightMotionSummaryBodySteps(
                km('walkingKm'),
                km('runningKm'),
                km('vehicleKm'),
                steps,
              )
            : l10n.insightMotionSummaryBody(
                km('walkingKm'),
                km('runningKm'),
                km('vehicleKm'),
              ),
      );
    case AgentInsightKind.forgottenGem:
      final String placeName = insight.params['placeName'] as String;
      final int days = _int(insight, 'days', 0);
      return (
        title: l10n.forgottenGemTitle,
        body: l10n.forgottenGemBody(placeName, days),
      );
    case AgentInsightKind.explorationRadius:
      final double radiusKm = _double(insight, 'radiusKm', 0.0);
      return (
        title: l10n.explorationRadiusTitle,
        body: l10n.explorationRadiusBody(radiusKm.toStringAsFixed(1)),
      );
    case AgentInsightKind.movementPace:
      final int activePercent = _int(insight, 'activePercent', 0);
      final double activeKm = _double(insight, 'activeKm', 0.0);
      final int steps = _int(insight, 'steps', 0);
      return (
        title: l10n.movementPaceTitle,
        body: l10n.movementPaceBody(activePercent, activeKm.toStringAsFixed(1), steps),
      );
  }
}

int _int(AgentInsight insight, String key, int fallback) {
  final Object? value = insight.params[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  return fallback;
}

double _double(AgentInsight insight, String key, double fallback) {
  final Object? value = insight.params[key];
  if (value is num) return value.toDouble();
  return fallback;
}

(IconData, Color) _severityStyle(
  ThemeData theme,
  AgentInsightSeverity severity,
  AgentInsightKind kind,
) {
  // The personal-science insights carry their own glyph so the three of them
  // are distinguishable at a glance instead of all sharing a lightbulb.
  final IconData? kindIcon = switch (kind) {
    AgentInsightKind.notSignedIn => Icons.login,
    AgentInsightKind.trackingPaused => Icons.location_off_outlined,
    AgentInsightKind.forgottenGem => Icons.history_toggle_off,
    AgentInsightKind.explorationRadius => Icons.explore_outlined,
    AgentInsightKind.movementPace => Icons.directions_walk,
    AgentInsightKind.motionSummary => Icons.directions_run,
    AgentInsightKind.nearbyDuplicates => Icons.copy_all_outlined,
    AgentInsightKind.pinFavorites => Icons.push_pin_outlined,
    AgentInsightKind.syncIssues => Icons.cloud_off_outlined,
    AgentInsightKind.staleBackup => Icons.backup_outlined,
    AgentInsightKind.parseIssues => Icons.content_paste_off_outlined,
    AgentInsightKind.networkWarning => Icons.wifi_off_outlined,
    AgentInsightKind.unorganizedPlaces => Icons.edit_note_outlined,
    AgentInsightKind.optimization => Icons.auto_fix_high_outlined,
    AgentInsightKind.welcome || AgentInsightKind.custom => null,
  };

  final (IconData, Color) fallback = switch (severity) {
    AgentInsightSeverity.warning => (
      Icons.warning_amber_rounded,
      theme.colorScheme.error,
    ),
    AgentInsightSeverity.suggestion => (
      Icons.lightbulb_outline,
      theme.colorScheme.primary,
    ),
    AgentInsightSeverity.info => (
      Icons.info_outline,
      theme.colorScheme.tertiary,
    ),
  };

  return (kindIcon ?? fallback.$1, fallback.$2);
}
