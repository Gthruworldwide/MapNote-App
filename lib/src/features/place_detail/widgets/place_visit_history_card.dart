import 'package:flutter/material.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/date_formats.dart';
import '../../../services/daily_track_engine.dart';

/// A compact summary of how often AutoMotion recorded the device stopping at
/// this saved place.
///
/// Shown on the place detail screen with a clear empty state when no stopover
/// has landed inside the visit geofence yet.
class PlaceVisitHistoryCard extends StatelessWidget {
  const PlaceVisitHistoryCard({super.key, required this.stats});

  final PlaceVisitStats stats;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final DateTime? lastVisited = stats.lastVisitedAt;

    return Card(
      key: const ValueKey<String>('place-visit-history'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.history_rounded, size: 22, color: colors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.visitHistoryTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  if (!stats.hasVisits)
                    Text(
                      l10n.visitHistoryEmpty,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  else ...<Widget>[
                    Text(
                      l10n.visitHistoryCount(stats.totalVisits),
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (lastVisited != null) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        l10n.visitHistoryLastVisited(
                          formatDateTime(
                            lastVisited,
                            Localizations.localeOf(context).toString(),
                          ),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
