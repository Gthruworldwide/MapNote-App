import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo_distance.dart';
import '../../../data/models/place.dart';
import '../../../providers/app_providers.dart';
import '../../../services/polyline_smoother.dart';
import '../../../services/route_milestones.dart';
import 'motion_format.dart';
import 'route_map_view.dart';
import 'route_timeline.dart';
import 'trip_path_painter.dart';

/// Today's recorded route as a **dual preview**: the day's route on real
/// OpenStreetMap tiles (auto-fitted to the whole trip) plus the milestone
/// timeline narrating when and where the day stopped.
///
/// The vertices come from `AutoMotionService.smoothedPath` — every accepted
/// fix already jitter-filtered by `PolylineSmoother` on its way here (and on
/// its way to trip history) — so raw GPS noise is never drawn. The card
/// rebuilds on every accepted fix ([autoMotionFixesProvider]) as a repaint /
/// refit trigger.
///
/// The map is adaptive:
///
///  * **Stationary start (single vertex):** a compact 130 px map with a chip
///    naming the nearest saved place (or the start coordinates when no saved
///    place exists yet).
///  * **Recorded route (polyline):** a taller 210 px map auto-fitted around
///    the whole trip, with a bottom pill summarising total distance and the
///    recorded duration.
///
/// Offline-first is preserved by construction: the tile map sits above the
/// grid-only `TripPathPainter` with a transparent background, so with no
/// tiles available the card renders the tinted grid, the polyline and the
/// markers — today's offline mini-map — without a single network-sourced
/// widget disappearing. Milestone names degrade the same way (kind labels).
class TripRouteCard extends ConsumerWidget {
  const TripRouteCard({super.key});

  /// Height of the map while only a single stationary start point exists.
  static const double compactMapHeight = 130;

  /// Height of the map once a route polyline (2+ vertices) is recorded.
  static const double expandedMapHeight = 210;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Repaint trigger: a broadcast of accepted fixes / midnight rollovers.
    ref.watch(autoMotionFixesProvider);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<RoutePoint> path = ref.watch(
      autoMotionServiceProvider,
    ).smoothedPath;
    final List<RouteMilestone> milestones = ref.watch(
      routeMilestonesProvider,
    );
    final bool isStationary = path.length == 1;
    final double mapHeight = isStationary
        ? compactMapHeight
        : expandedMapHeight;

    // The compact stationary state names the nearest saved place (skipping
    // locked/vaulted entries), falling back to plain coordinates when no place
    // is nearby or saved.
    final String? stationaryLabel = isStationary
        ? _stationaryLabel(ref, path.first)
        : null;
    final String? summaryLabel = path.length > 1
        ? l10n.motionHistoryDriveStats(
            _routeDistanceKm(path).toStringAsFixed(2),
            formatMotionDuration(_routeDuration(path), l10n),
          )
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.route,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(l10n.autoMotionRoute, style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 12),
            if (path.isEmpty)
              Text(
                l10n.autoMotionRouteEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else ...<Widget>[
              SizedBox(
                height: mapHeight,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.input),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // Offline layer: the tinted grid (routeVisible: false —
                      // the map draws the route itself, so nothing doubles).
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: TripPathPainter(
                            points: path,
                            scheme: theme.colorScheme,
                            isDark: theme.brightness == Brightness.dark,
                            routeVisible: false,
                          ),
                        ),
                      ),
                      // Online layer: real tiles, polyline, markers. Transparent
                      // where tiles never arrive (offline fallback above).
                      RouteMapView(points: path, milestones: milestones),
                      if (stationaryLabel != null)
                        Align(
                          alignment: AlignmentDirectional.bottomStart,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 8,
                              bottom: 8,
                            ),
                            child: _MapOverlayChip(
                              icon: Icons.place_outlined,
                              label: stationaryLabel,
                              key: const ValueKey<String>(
                                'stationary-place-chip',
                              ),
                            ),
                          ),
                        ),
                      if (summaryLabel != null)
                        Align(
                          alignment: AlignmentDirectional.bottomStart,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 8,
                              bottom: 8,
                            ),
                            child: _MapOverlayChip(
                              icon: Icons.route_outlined,
                              label: summaryLabel,
                              key: const ValueKey<String>(
                                'route-summary-pill',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              const RouteTimeline(),
            ],
          ],
        ),
      ),
    );
  }

  /// Nearest saved place's name, or the start coordinates when none is saved.
  String _stationaryLabel(WidgetRef ref, RoutePoint point) {
    final List<Place> places =
        ref.watch(placesProvider).value ?? const <Place>[];
    final String? nearestName = _nearestPlaceName(places, point);
    if (nearestName != null) return nearestName;
    return '${point.latitude.toStringAsFixed(5)}, '
        '${point.longitude.toStringAsFixed(5)}';
  }

  String? _nearestPlaceName(List<Place> places, RoutePoint point) {
    Place? nearest;
    double nearestKm = double.infinity;
    for (final Place place in places) {
      if (place.isLocked) continue;
      final double km = haversineKm(
        point.latitude,
        point.longitude,
        place.latitude,
        place.longitude,
      );
      if (km < nearestKm) {
        nearestKm = km;
        nearest = place;
      }
    }
    final String name = nearest?.name.trim() ?? '';
    return name.isEmpty ? null : name;
  }

  /// Total polyline length in kilometres, summed over the smoothed vertices.
  double _routeDistanceKm(List<RoutePoint> path) {
    double total = 0;
    for (int i = 1; i < path.length; i++) {
      total += haversineKm(
        path[i - 1].latitude,
        path[i - 1].longitude,
        path[i].latitude,
        path[i].longitude,
      );
    }
    return total;
  }

  /// Recorded span from the first to the last timed fix, or zero when the
  /// route vertices carry no timestamps (a legacy stored path).
  Duration _routeDuration(List<RoutePoint> path) {
    final DateTime? start = path.first.at;
    final DateTime? end = path.last.at;
    if (start == null || end == null) return Duration.zero;
    final Duration span = end.difference(start);
    return span.isNegative ? Duration.zero : span;
  }
}

/// A compact floating chip used over the map (stationary place label and the
/// route's distance/duration summary pill).
class _MapOverlayChip extends StatelessWidget {
  const _MapOverlayChip({required this.icon, required this.label, super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 230),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.14),
            blurRadius: 6,
            offset: Offset.zero,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurface,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
