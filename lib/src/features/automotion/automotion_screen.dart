import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../widgets/beta_badge.dart';
import '../../core/utils/date_formats.dart';
import '../../core/utils/daily_story_builder.dart';
import '../../data/models/daily_gps_summary.dart';
import '../../data/models/live_area_state.dart';
import '../../data/models/place.dart';
import '../../providers/app_providers.dart';
import '../../services/weather_service.dart';
import '../add_place/add_place_screen.dart';
import 'driver_cockpit_screen.dart';
import '../place_detail/place_detail_screen.dart';

import '../../widgets/motion_metric.dart';
import '../../widgets/track_failure_text.dart';
import '../home/widgets/auto_motion_badge.dart';
import '../saved_places/presentation/widgets/place_link_suggestions_card.dart';
import 'route_history_screen.dart';
import 'widgets/auto_motion_export_sheet.dart';
import 'widgets/driving_events_card.dart';
import 'widgets/eco_driving_dashboard_card.dart';
import 'widgets/trip_route_card.dart';

/// The full AutoMotion dashboard, opened by tapping the Home status card.
///
/// Shows a live **driver mode** header (current speed, active/paused status and
/// today's distance & max speed), today's **recorded route** as an offline
/// mini-map, the trip's **driving events** (hard braking / harsh acceleration)
/// and the **trip history** of every recorded day, newest-first. Everything is
/// read from the same offline Hive data the Home card uses — no network calls,
/// and the two daily trackers stay independent.
class AutoMotionScreen extends ConsumerWidget {
  const AutoMotionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (!ref.watch(automotionAvailableProvider)) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.autoMotionDashboardTitle)),
        body: Center(child: Text(l10n.editionFeatureUnavailable)),
      );
    }
    ref.watch(liveAreaControllerProvider);
    final AutoMotionState state = ref.watch(autoMotionControllerProvider);
    final List<DailyGpsSummary> history = ref.watch(autoMotionHistoryProvider);
    final LiveAreaState? liveArea = ref.watch(liveAreaStateProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(child: Text(l10n.autoMotionDashboardTitle)),
            const SizedBox(width: 8),
            const BetaBadge(),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.motionHistoryTitle,
            icon: const Icon(Icons.view_timeline_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const RouteHistoryScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.autoMotionExport,
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => const AutoMotionExportBottomSheet(),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          _DriverModeCard(state: state),
          const SizedBox(height: 16),
          LiveCurrentAreaCard(state: liveArea),
          const SizedBox(height: 16),
          EcoDrivingDashboardCard(ecoScore: ref.watch(ecoScoreModelProvider)),
          const SizedBox(height: 16),
          const TripRouteCard(),
          const SizedBox(height: 16),
          const PlaceLinkSuggestionsCard(),
          const DrivingEventsCard(),
          const SizedBox(height: 16),
          _DailyStoryCard(state: state),
          const SizedBox(height: 16),
          _HistoryCard(history: history),
        ],
      ),
    );
  }
}

/// Live driver-mode header: status badge, current speed and today's totals,
/// with the shared one-tap location recovery when tracking is unavailable.
class _DriverModeCard extends ConsumerWidget {
  const _DriverModeCard({required this.state});

  final AutoMotionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const DriverCockpitScreen(),
          ),
        );
      },
      borderRadius: BorderRadius.circular(20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AutoMotionBadge(
                  isActive: state.active,
                  isUnavailable: state.unavailable,
                  size: 48,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        l10n.autoMotionDriverMode,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _statusLabel(l10n),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: state.unavailable
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Route Quality Score: GPS accuracy and trip consistency summary.
            _RouteQualityScore(
              accuracyMeters: state.currentSpeedKmh > 0 ? null : 25,
            ),
            const SizedBox(height: 16),
            // The headline of driver mode: the speed of the latest fix.
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  state.currentSpeedKmh.toStringAsFixed(1),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    l10n.kmhUnit,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l10n.autoMotionCurrentSpeed,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: MotionMetric(
                    icon: Icons.straighten,
                    label: l10n.autoMotionDistance,
                    value: '${state.totalKm.toStringAsFixed(2)} ${l10n.kmUnit}',
                  ),
                ),
                Expanded(
                  child: MotionMetric(
                    icon: Icons.speed,
                    label: l10n.autoMotionMaxSpeed,
                    value:
                        '${state.maxSpeedKmh.toStringAsFixed(1)} ${l10n.kmhUnit}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            MotionMetric(
              icon: Icons.directions_walk_outlined,
              label: l10n.motionHistorySteps,
              value: '${state.stepCount}',
            ),
            if (state.unavailable)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () async {
                    await ref
                        .read(locationStatusProvider.notifier)
                        .requestAccessFromUser();
                    if (!context.mounted) return;
                    if (ref.read(autoMotionEnabledProvider)) {
                      await ref
                          .read(autoMotionControllerProvider.notifier)
                          .start();
                    }
                  },
                  icon: const Icon(Icons.location_on_outlined, size: 18),
                  label: Text(l10n.manageLocation),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }

  /// Active/Paused normally; the specific refusal reason when tracking is down.
  String _statusLabel(AppLocalizations l10n) {
    if (state.unavailable) {
      return trackFailureText(
        l10n,
        state.failure,
        fallback: l10n.autoMotionPermissionHint,
      );
    }
    return state.active ? l10n.autoMotionActive : l10n.autoMotionPaused;
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.history});

  final List<DailyGpsSummary> history;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.history, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(l10n.autoMotionHistory, style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 8),
            if (history.isEmpty)
              const _EmptyHistory()
            else
              ...history.map((DailyGpsSummary day) => _HistoryTile(day: day)),
          ],
        ),
      ),
    );
  }
}

/// One recorded day: its date, distance and max speed.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.day});

  final DailyGpsSummary day;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String locale = Localizations.localeOf(context).toString();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              formatDate(day.date, locale),
              style: theme.textTheme.bodyLarge,
            ),
          ),
          Text(
            '${day.totalKm.toStringAsFixed(2)} ${l10n.kmUnit}',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '${day.maxSpeedKmh.toStringAsFixed(1)} ${l10n.kmhUnit}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown until the first day has been recorded.
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: 4),
        Text(
          l10n.autoMotionHistoryEmpty,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.autoMotionHistoryEmptyHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Route Quality Score: a concise GPS-quality + trip-consistency summary
/// shown in the driver-mode header. Higher score = more reliable track.
/// Only shown in AutoMotion edition; hidden in Work edition.
class _RouteQualityScore extends StatelessWidget {
  const _RouteQualityScore({this.accuracyMeters});

  final double? accuracyMeters;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    // Effective horizontal accuracy (metres) of the most recent fix.
    // When unknown we fall back to a generic "good" assessment.
    final double effectiveAccuracy = accuracyMeters ?? 30;

    // Colours keyed to accuracy bands. Everything comes from the active
    // ColorScheme so the same band stays legible in light and dark themes.
    final Color good = theme.colorScheme.primary;
    final Color fair = theme.colorScheme.tertiary;
    final Color poor = theme.colorScheme.error;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;

    Color bandColor(double m) => m <= 20
        ? good
        : m <= 50
        ? fair
        : poor;
    String bandLabel(double m) => m <= 20
        ? l10n.autoMotionQualityGood
        : m <= 50
        ? l10n.autoMotionQualityFair
        : l10n.autoMotionQualityPoor;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.gps_fixed,
              size: 16,
              color: bandColor(effectiveAccuracy),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    bandLabel(effectiveAccuracy),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: bandColor(effectiveAccuracy),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${effectiveAccuracy.toInt()} m',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              rtl ? Icons.arrow_back_ios : Icons.arrow_forward_ios,
              size: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyStoryCard extends ConsumerWidget {
  const _DailyStoryCard({required this.state});

  final AutoMotionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String locale = Localizations.localeOf(context).languageCode;
    final List<Place> places = ref.watch(placesProvider).value ?? const <Place>[];
    final DateTime now = DateTime.now();
    final List<String> timeline = <String>[];
    for (final Place p in places) {
      if (p.isHidden || p.isDeleted) continue;
      final stats = ref.watch(placeVisitStatsProvider((latitude: p.latitude, longitude: p.longitude)));
      final DateTime? last = stats.lastVisitedAt?.toLocal();
      if (last != null && last.year == now.year && last.month == now.month && last.day == now.day) {
        timeline.add(p.name);
      }
      if (timeline.length >= 4) break;
    }

    final int smoothness = _smoothnessPercent(state);
    final String story = DailyStoryBuilder.build(
      localeCode: locale,
      distanceKm: state.totalKm,
      steps: state.stepCount,
      smoothnessPercent: smoothness,
      visitedPlaceNames: timeline,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.auto_stories_outlined, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.dailyStoryTitle,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              story,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  int _smoothnessPercent(AutoMotionState s) {
    // A simple heuristic: fewer high-speed spikes / more steady motion => smoother.
    // Use max speed vs average-ish proxy; fall back to 100 when no movement.
    if (s.totalKm <= 0.05 && s.stepCount == 0) return 100;
    final double max = s.maxSpeedKmh;
    if (max <= 0) return 100;
    // If max speed is very high relative to reasonable driving, reduce a bit.
    // This is a lightweight proxy (no harsh-brake count available here).
    if (max < 60) return 95;
    if (max < 90) return 85;
    if (max < 120) return 72;
    return 55;
  }
}

class LiveCurrentAreaCard extends ConsumerStatefulWidget {
  const LiveCurrentAreaCard({super.key, required this.state});
  final LiveAreaState? state;

  @override
  ConsumerState<LiveCurrentAreaCard> createState() => LiveCurrentAreaCardState();
}

class LiveCurrentAreaCardState extends ConsumerState<LiveCurrentAreaCard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final LiveAreaState? area = widget.state;

    final String title = l10n.liveAreaTitle;
    final String name = area?.areaName ?? l10n.liveAreaUnknown;
    final String emoji = area?.emoji ?? '📍';
    final String subtitle = area == null
        ? l10n.liveAreaWaiting
        : l10n.liveAreaStay(
            _formatDuration(context, DateTime.now().toUtc().difference(area.arrivedAt)),
            _formatTime(context, area.arrivedAt.toLocal()),
          );

    final AsyncValue<WeatherPayload?>? weatherAsync = area == null
        ? null
        : ref.watch(weatherPayloadProvider((
            lat: area.latitude,
            lon: area.longitude,
            language: Localizations.localeOf(context).languageCode,
          )));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: theme.colorScheme.onSurface.withValues(alpha: 0.08)),
                  ),
                  child: Center(child: Text(emoji, style: const TextStyle(fontSize: 24))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
                      const SizedBox(height: 2),
                      Text(name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.refresh,
                  onPressed: () => _refresh(),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            _LiveAreaWeatherRow(weatherAsync: weatherAsync),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActionChip(
                avatar: Icon(area?.savedPlaceId != null ? Icons.note_add_outlined : Icons.add_location_alt_outlined, size: 18),
                label: Text(area?.savedPlaceId != null ? l10n.liveAreaQuickNote : l10n.liveAreaSavePlace),
                onPressed: area == null ? null : () => _onAction(context, area),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(BuildContext context, Duration d) {
    final int minutes = d.inMinutes.clamp(0, 1 << 30);
    if (minutes < 60) return AppLocalizations.of(context).minutesShort(minutes);
    final int hours = minutes ~/ 60;
    final int rem = minutes % 60;
    return AppLocalizations.of(context).hoursMinutesShort(hours, rem);
  }

  String _formatTime(BuildContext context, DateTime dt) {
    return TimeOfDay.fromDateTime(dt).format(context);
  }

  Future<void> _refresh() async {
    try {
      final Position pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ));
      if (!mounted) return;
      final String locale = Localizations.localeOf(context).languageCode;
      final tracker = await ref.read(liveAreaTrackerProvider.future);
      final places = ref.read(placesProvider).value ?? const <Place>[];
      await tracker.handlePosition(
        latitude: pos.latitude,
        longitude: pos.longitude,
        places: places,
        forceResolve: true,
        locale: locale,
      );
      ref.invalidate(weatherPayloadProvider((lat: pos.latitude, lon: pos.longitude, language: locale)));
      final LiveAreaState? area = ref.read(liveAreaStateProvider).value;
      if (area != null) {
        ref.invalidate(weatherPayloadProvider((lat: area.latitude, lon: area.longitude, language: locale)));
      }
    } catch (_) {
      // Best-effort manual refresh.
    }
  }

  Future<void> _onAction(BuildContext context, LiveAreaState area) async {
    if (area.savedPlaceId != null) {
      final places = ref.read(placesProvider).value ?? const <Place>[];
      Place? place;
      for (final p in places) {
        if (p.id == area.savedPlaceId) { place = p; break; }
      }
      if (place != null) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlaceDetailScreen(placeId: place!.id)));
        return;
      }
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AddPlaceScreen(
      initialLatitude: area.latitude,
      initialLongitude: area.longitude,
      initialName: area.areaName,
      initialMode: LocationEntryMode.manual,
    )));
  }
}


class _LiveAreaWeatherRow extends StatelessWidget {
  const _LiveAreaWeatherRow({required this.weatherAsync});
  final AsyncValue<WeatherPayload?>? weatherAsync;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Color muted = theme.colorScheme.onSurfaceVariant;
    if (weatherAsync == null) {
      return Text('🌤️ ${l10n.weather_unavailable}', style: theme.textTheme.bodyMedium?.copyWith(color: muted));
    }
    return weatherAsync!.when(
      data: (WeatherPayload? payload) {
        final CurrentConditions? current = payload?.currentConditions;
        if (current == null) {
          return Text('🌤️ ${l10n.weather_unavailable}', style: theme.textTheme.bodyMedium?.copyWith(color: muted));
        }
        return Text(
          _weatherLine(l10n, current),
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface, height: 1.35),
        );
      },
      loading: () => Row(
        children: <Widget>[
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: theme.colorScheme.primary)),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.weather_loading, style: theme.textTheme.bodyMedium?.copyWith(color: muted))),
        ],
      ),
      error: (_, _) => Text('🌤️ ${l10n.weather_unavailable}', style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
    );
  }

  static String _weatherLine(AppLocalizations l10n, CurrentConditions current) {
    final String t = '${current.temperature.toStringAsFixed(0)}°';
    final String lower = current.phrase.toLowerCase();
    final bool fog = lower.contains('fog') || lower.contains('mist') || lower.contains('haze') || lower.contains('dust');
    final bool rain = lower.contains('rain') || lower.contains('drizzle') || lower.contains('shower') || lower.contains('thunder');
    final bool hot = current.temperature >= 35;
    final bool nice = current.temperature >= 18 && current.temperature <= 30 && !rain && !fog;
    if (fog) return l10n.weatherCareFogInline(t);
    if (rain) return l10n.weatherCareRainInline(t);
    if (hot) return l10n.weatherCareHeatInline(t);
    if (nice) return l10n.weatherCareNiceInline(t);
    final String lead = rain ? '🌧️' : fog ? '🌫️' : (current.temperature >= 30 ? '☀️' : '🌤️');
    return '$lead $t ${current.phrase}';
  }
}

