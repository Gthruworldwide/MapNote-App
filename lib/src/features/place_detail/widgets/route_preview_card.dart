import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/plus_code.dart';
import '../../../data/models/place.dart';
import '../../../providers/app_providers.dart';
import '../../../services/location_service.dart';

/// Compact distance & direction summary for a saved place (no map, no API).
/// Shows distance from current location, compass bearing/direction, and Plus Code.
class RoutePreviewCard extends ConsumerStatefulWidget {
  const RoutePreviewCard({
    super.key,
    required this.place,
    this.height,
    this.interactive = true,
  });

  final Place place;
  final double? height;
  final bool interactive;

  @override
  ConsumerState<RoutePreviewCard> createState() => _RoutePreviewCardState();
}

class _RoutePreviewCardState extends ConsumerState<RoutePreviewCard> {
  _DeviceFix? _current;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _locate();
    });
  }

  Future<void> _locate() async {
    try {
      final LocationResult result =
          await ref.read(locationServiceProvider).determinePosition();
      if (!mounted) return;
      setState(() {
        if (result is LocationSuccess) {
          _current = _DeviceFix(result.latitude, result.longitude);
        } else {
          _unavailable = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _unavailable = true);
    }
  }

  double? get _distanceMeters {
    final _DeviceFix? c = _current;
    if (c == null) return null;
    return Geolocator.distanceBetween(
      c.latitude,
      c.longitude,
      widget.place.latitude,
      widget.place.longitude,
    );
  }

  double? get _bearingDegrees {
    final _DeviceFix? c = _current;
    if (c == null) return null;
    return _bearing(c.latitude, c.longitude, widget.place.latitude, widget.place.longitude);
  }

  static double _bearing(double lat1, double lon1, double lat2, double lon2) {
    final double dLon = _rad(lon2 - lon1);
    final double y = math.sin(dLon) * math.cos(_rad(lat2));
    final double x = math.cos(_rad(lat1)) * math.sin(_rad(lat2)) -
        math.sin(_rad(lat1)) * math.cos(_rad(lat2)) * math.cos(dLon);
    final double brng = math.atan2(y, x) * 180 / math.pi;
    return (brng + 360) % 360;
  }

  static double _rad(double d) => d * math.pi / 180;

  String _directionLabel(double bearing, AppLocalizations l10n) {
    // 8-way compass
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final int idx = ((bearing + 22.5) ~/ 45) % 8;
    return dirs[idx];
  }

  String _formatDistance(double meters, AppLocalizations l10n) {
    if (meters < 1000) return '${meters.round()} m';
    final double km = meters / 1000;
    return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double? meters = _distanceMeters;
    final double? bearing = _bearingDegrees;
    final String plusCode = PlusCode.encode(widget.place.latitude, widget.place.longitude);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.near_me_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.distanceAndDirectionTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (meters != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(color: scheme.primary.withValues(alpha: 0.20)),
                    ),
                    child: Text(
                      l10n.distanceAway(_formatDistance(meters, l10n)),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _InfoPill(
                  icon: Icons.straighten,
                  label: meters == null ? l10n.distanceUnknown : _formatDistance(meters, l10n),
                ),
                _InfoPill(
                  iconWidget: bearing == null
                      ? Icon(Icons.explore_outlined, size: 16, color: scheme.primary)
                      : Transform.rotate(
                          angle: bearing * math.pi / 180,
                          child: Icon(Icons.navigation, size: 16, color: scheme.primary),
                        ),
                  label: bearing == null
                      ? l10n.directionUnknown
                      : '${_directionLabel(bearing, l10n)} ${bearing.round()}°',
                ),
                _InfoPill(
                  icon: Icons.location_on_outlined,
                  label: plusCode,
                ),
              ],
            ),
            if (_unavailable && meters == null) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Icon(Icons.location_disabled_outlined, size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.enableLocationForRoute,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeviceFix {
  const _DeviceFix(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({this.icon, this.iconWidget, required this.label});
  final IconData? icon;
  final Widget? iconWidget;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          iconWidget ?? Icon(icon, size: 16, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurface,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
