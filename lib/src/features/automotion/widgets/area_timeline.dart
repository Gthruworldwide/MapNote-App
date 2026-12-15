import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../data/models/place.dart';
import '../../../data/models/trip_segment.dart';
import '../../../providers/app_providers.dart';
import '../../../services/area_resolver_service.dart';
import 'motion_format.dart';
import 'motion_presentation.dart';

/// Chronological area/neighborhood timeline derived from trip segments (no map).
class AreaTimeline extends ConsumerStatefulWidget {
  const AreaTimeline({super.key, required this.segments, this.maxItems = 12});

  final List<TripSegment> segments;
  final int maxItems;

  @override
  ConsumerState<AreaTimeline> createState() => _AreaTimelineState();
}

class _AreaTimelineState extends ConsumerState<AreaTimeline> {
  late Future<List<_AreaStop>> _future;
  String _signature = '';

  @override
  void initState() {
    super.initState();
    _future = _resolve();
  }

  @override
  void didUpdateWidget(covariant AreaTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String sig = _sig(widget.segments);
    if (sig != _signature) {
      _future = _resolve();
    }
  }

  String _sig(List<TripSegment> segments) {
    if (segments.isEmpty) return 'empty';
    final TripSegment first = segments.first;
    final TripSegment last = segments.last;
    return '${segments.length}|${first.startTime.millisecondsSinceEpoch}|${last.endTime.millisecondsSinceEpoch}|${last.points.length}';
  }

  Future<List<_AreaStop>> _resolve() async {
    final List<TripSegment> segments = widget.segments;
    _signature = _sig(segments);
    if (segments.isEmpty) return const <_AreaStop>[];

    final AreaResolverService resolver;
    try {
      resolver = await ref.read(areaResolverServiceProvider.future);
    } catch (_) {
      return const <_AreaStop>[];
    }
    final List<Place> places = ref.read(placesProvider).value ?? const <Place>[];
    final String locale = WidgetsBinding.instance.platformDispatcher.locale.languageCode;

    // Build stops: start of first segment, each stopover, and end of last segment.
    final List<_AreaStopSeed> seeds = <_AreaStopSeed>[];
    for (final TripSegment s in segments) {
      if (s.points.isEmpty) continue;
      if (s.type == MotionType.stationary) {
        final p = s.points[s.points.length ~/ 2];
        seeds.add(_AreaStopSeed(
          lat: p.latitude,
          lon: p.longitude,
          at: s.startTime,
          duration: s.duration,
          isStopover: true,
          motion: s.type,
        ));
      } else {
        // add start point of moving segment
        final p = s.points.first;
        seeds.add(_AreaStopSeed(
          lat: p.latitude,
          lon: p.longitude,
          at: s.startTime,
          duration: s.duration,
          isStopover: false,
          motion: s.type,
          distanceKm: s.distanceKm,
        ));
      }
    }
    // Ensure last point is represented.
    final TripSegment last = segments.last;
    if (last.points.isNotEmpty) {
      final p = last.points.last;
      final _AreaStopSeed tail = _AreaStopSeed(
        lat: p.latitude,
        lon: p.longitude,
        at: last.endTime,
        duration: Duration.zero,
        isStopover: last.type == MotionType.stationary,
        motion: last.type,
      );
      if (seeds.isEmpty || _far(seeds.last.lat, seeds.last.lon, tail.lat, tail.lon)) {
        seeds.add(tail);
      }
    }

    // Deduplicate nearby consecutive seeds.
    final List<_AreaStopSeed> compact = <_AreaStopSeed>[];
    for (final seed in seeds) {
      if (compact.isEmpty) {
        compact.add(seed);
        continue;
      }
      final lastSeed = compact.last;
      final double meters = AreaResolverService.distanceMeters(lastSeed.lat, lastSeed.lon, seed.lat, seed.lon);
      if (meters < 150) {
        // keep the more informative one (stopover) or extend duration
        if (seed.isStopover && !lastSeed.isStopover) {
          compact[compact.length - 1] = seed;
        }
        continue;
      }
      compact.add(seed);
    }

    final List<_AreaStopSeed> limited = compact.length > widget.maxItems
        ? compact.sublist(compact.length - widget.maxItems)
        : compact;

    final List<_AreaStop> out = <_AreaStop>[];
    for (final seed in limited) {
      final String name = await resolver.resolve(
        lat: seed.lat,
        lon: seed.lon,
        locale: locale,
        savedPlaces: places,
      );
      out.add(_AreaStop(
        name: name,
        at: seed.at,
        duration: seed.duration,
        isStopover: seed.isStopover,
        motion: seed.motion,
        distanceKm: seed.distanceKm,
      ));
    }
    return out;
  }

  static bool _far(double aLat, double aLon, double bLat, double bLon) {
    // quick approx; 150m threshold
    final double dLat = (aLat - bLat).abs();
    final double dLon = (aLon - bLon).abs();
    return (dLat + dLon) > 0.0015;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (widget.segments.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          l10n.areaTimelineEmpty,
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    return FutureBuilder<List<_AreaStop>>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<List<_AreaStop>> snap) {
        if (snap.hasError) {
          return Text(l10n.areaTimelineEmpty,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant));
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
                ),
                const SizedBox(width: 10),
                Text(l10n.areaTimelineLoading, style: theme.textTheme.bodySmall),
              ],
            ),
          );
        }
        final List<_AreaStop> stops = snap.data ?? const <_AreaStop>[];
        if (stops.isEmpty) {
          return Text(l10n.areaTimelineEmpty,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant));
        }
        return Column(
          children: <Widget>[
            for (int i = 0; i < stops.length; i++)
              _AreaTimelineRow(
                stop: stops[i],
                isFirst: i == 0,
                isLast: i == stops.length - 1,
              ),
          ],
        );
      },
    );
  }
}

class _AreaStopSeed {
  const _AreaStopSeed({
    required this.lat,
    required this.lon,
    required this.at,
    required this.duration,
    required this.isStopover,
    required this.motion,
    this.distanceKm = 0,
  });
  final double lat;
  final double lon;
  final DateTime at;
  final Duration duration;
  final bool isStopover;
  final MotionType motion;
  final double distanceKm;
}

class _AreaStop {
  const _AreaStop({
    required this.name,
    required this.at,
    required this.duration,
    required this.isStopover,
    required this.motion,
    this.distanceKm = 0,
  });
  final String name;
  final DateTime at;
  final Duration duration;
  final bool isStopover;
  final MotionType motion;
  final double distanceKm;
}

class _AreaTimelineRow extends StatelessWidget {
  const _AreaTimelineRow({required this.stop, required this.isFirst, required this.isLast});
  final _AreaStop stop;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String time = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(stop.at.toLocal()));
    final String detail = stop.isStopover
        ? '${l10n.motionTypeStopover} • ${formatMotionDuration(stop.duration, l10n)}'
        : stop.distanceKm > 0
            ? '${stop.motion.label(l10n)} • ${stop.distanceKm.toStringAsFixed(2)} ${l10n.kmUnit}'
            : stop.motion.label(l10n);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: 28,
            child: Column(
              children: <Widget>[
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: isFirst || isLast ? scheme.primary : scheme.outline,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 2, color: scheme.outlineVariant),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    stop.name,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$time • $detail',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
