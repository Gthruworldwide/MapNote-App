import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/core/utils/haptics.dart';
import 'package:routenote/src/core/utils/quick_note_formatter.dart';
import 'package:routenote/src/data/models/live_area_state.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/road_hazard.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/live_telemetry_engine.dart';
import 'package:routenote/src/services/road_awareness_engine.dart';

/// Landscape driver cockpit HUD screen.
/// Shows a 3-column automotive HMI cockpit with:
/// - Left: Context & road info (area, weather, compass)
/// - Center: Speedometer + live event radar banner
/// - Right: Telemetry, quick notes & HUD controls
/// Orients to landscape on enter and keeps the screen awake during driving.
/// Restores portrait mode on dispose.
class DriverCockpitScreen extends ConsumerStatefulWidget {
  const DriverCockpitScreen({super.key});

  @override
  ConsumerState<DriverCockpitScreen> createState() => _DriverCockpitScreenState();
}

class _DriverCockpitScreenState extends ConsumerState<DriverCockpitScreen> {
  bool _hudMirrored = false;
  String? _lastAction;

  @override
  void initState() {
    super.initState();
    // Lock to landscape orientations
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    try { WakelockPlus.enable().then<void>((_) {}, onError: (_) {}); } catch (_) {}
  }

  @override
  void dispose() {
    // Release wakelock and restore portrait orientation
    try { WakelockPlus.disable().then<void>((_) {}, onError: (_) {}); } catch (_) {}
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    setState(() => _lastAction = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _handleQuickNote(String emoji, String label) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    Haptics.light();
    final LiveTelemetryState telemetry = ref.read(liveTelemetryProvider);
    final LiveAreaState? area = ref.read(liveAreaStateProvider).value;
    final double? lat = telemetry.latitude ?? area?.latitude;
    final double? lon = telemetry.longitude ?? area?.longitude;
    final String areaName = area?.areaName ?? 'Current area';
    final DateTime now = DateTime.now();

    final List<Place> places = ref.read(placesProvider).value ?? const <Place>[];
    Place? target;
    if (lat != null && lon != null && places.isNotEmpty) {
      double bestMeters = double.infinity;
      for (final Place p in places) {
        final double dLat = (p.latitude - lat);
        final double dLon = (p.longitude - lon);
        // cheap squared-degree proximity is enough for "active/nearby" pick
        final double approx = dLat * dLat + dLon * dLon;
        if (approx < bestMeters) {
          bestMeters = approx;
          target = p;
        }
      }
      // ~0.002 degrees ~ 200m; if not nearby, don't attach to a far place.
      if (bestMeters > (0.002 * 0.002)) {
        target = null;
      }
    }

    final String line = QuickNoteFormatter.formatLine(emoji: emoji, note: label, now: now);
    if (target != null) {
      final String updatedNotes = QuickNoteFormatter.append(
        existingNotes: target.notes,
        emoji: emoji,
        note: label,
        now: now,
      );
      await ref.read(placesProvider.notifier).save(target.copyWith(notes: updatedNotes));
    } else {
      final Box<String> box = Hive.isBoxOpen('cockpit_quick_notes_box')
          ? Hive.box<String>('cockpit_quick_notes_box')
          : await Hive.openBox<String>('cockpit_quick_notes_box');
      final String day = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final String key = '$areaName|$day';
      final String existing = box.get(key) ?? '';
      final String updated = existing.trim().isEmpty ? line : '$existing\n$line';
      await box.put(key, updated);
    }

    if (!mounted) return;
    _showFeedback(l10n.quickNoteAdded(line));
  }

  Future<void> _handleManualSpeedBump() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    Haptics.light();
    final LiveTelemetryState telemetry = ref.read(liveTelemetryProvider);
    final LiveAreaState? area = ref.read(liveAreaStateProvider).value;
    final double? lat = telemetry.latitude ?? area?.latitude;
    final double? lon = telemetry.longitude ?? area?.longitude;
    if (lat == null || lon == null) {
      _showFeedback('⚠️');
      return;
    }
    await ref.read(roadAwarenessEngineProvider).recordManualHazard(
          lat,
          lon,
          RoadHazardType.speedBump,
        );
    if (!mounted) return;
    _showFeedback(l10n.quickNoteAdded('⚠️ Speed bump'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    final LiveTelemetryState telemetry = ref.watch(liveTelemetryProvider);
    final RoadAwarenessState road = ref.watch(roadAwarenessProvider);
    final LiveAreaState? liveArea = ref.watch(liveAreaStateProvider).value;

    final double? wxLat = telemetry.latitude ?? liveArea?.latitude;
    final double? wxLon = telemetry.longitude ?? liveArea?.longitude;
    final String lang = Localizations.localeOf(context).languageCode;
    final weatherAsync = (wxLat != null && wxLon != null)
        ? ref.watch(weatherPayloadProvider((lat: wxLat, lon: wxLon, language: lang)))
        : null;
    final String weatherLabel = weatherAsync?.when(
          data: (p) {
            if (p == null) return '🌤️ --°';
            final current = p.currentConditions;
            if (current == null) return '🌤️ --°';
            final int t = current.temperature.round();
            final String desc = current.phrase;
            return '🌤️ $t° $desc';
          },
          loading: () => '🌤️ …',
          error: (e, st) => '🌤️ --°',
        ) ??
        '🌤️ --°';

    final Color bg = theme.colorScheme.surface;
    final Color textPrimary = theme.colorScheme.onSurface;
    final Color textSecondary = theme.colorScheme.onSurfaceVariant;

    Widget body = SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: <Widget>[
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: _LeftColumn(
                      liveArea: liveArea,
                      road: road,
                      telemetry: telemetry,
                      weatherLabel: weatherLabel,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _CenterColumn(
                      telemetry: telemetry,
                      road: road,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RightColumn(
                      telemetry: telemetry,
                      road: road,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      hudMirrored: _hudMirrored,
                      onToggleHud: () => setState(() => _hudMirrored = !_hudMirrored),
                      onQuickNote: (String emoji, String label) => _handleQuickNote(emoji, label),
                    ),
                  ),
                ],
              ),
            ),
            if (_lastAction != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_lastAction!, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );

    body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (DragEndDetails details) {
        final double v = details.primaryVelocity ?? 0;
        if (v > 300) {
          // Swipe Right: fuel note
          _handleQuickNote('⛽', l10n.quickNoteRefueled);
        } else if (v < -300) {
          // Swipe Left: tag speed bump
          _handleManualSpeedBump();
        }
      },
      child: body,
    );

    if (_hudMirrored) {
      body = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(-1.0, 1.0, 1.0),
        child: body,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          title: Text(l10n.autoMotionDriverMode),
          actions: <Widget>[
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
              label: Text(l10n.exitCockpit),
            ),
          ],
        ),
        body: body,
      ),
    );
  }
}

class _LeftColumn extends StatelessWidget {
  const _LeftColumn({
    required this.liveArea,
    required this.road,
    required this.telemetry,
    required this.weatherLabel,
    required this.textPrimary,
    required this.textSecondary,
  });

  final LiveAreaState? liveArea;
  final RoadAwarenessState road;
  final LiveTelemetryState telemetry;
  final String weatherLabel;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final String areaName = liveArea?.areaName ?? '--';
    final String areaEmoji = liveArea?.emoji ?? '📍';
    final String roadName = road.currentRoadName ?? '--';
    final double? heading = telemetry.headingDeg ?? road.headingDeg;
    final String compass = heading == null ? '--' : _compassLabel(heading);
    final String? parkedLabel = telemetry.parkedCar == null
        ? null
        : '🅿️ ${telemetry.distanceToParkedCarKm == null ? '' : '${(telemetry.distanceToParkedCarKm! * 1000).toStringAsFixed(0)}m'}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('$areaEmoji $areaName', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('🛣️ $roadName', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textPrimary)),
          const SizedBox(height: 8),
          Text(weatherLabel, key: const Key('cockpitWeather'), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const SizedBox(height: 8),
          Text('🧭 ${l10n.compass} $compass', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const Spacer(),
          if (parkedLabel != null)
            Text(parkedLabel.trim(), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: textSecondary)),
        ],
      ),
    );
  }

  static String _compassLabel(double deg) {
    const List<String> dirs = <String>['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final int idx = ((deg % 360) / 45).round() % 8;
    return dirs[idx];
  }
}

class _CenterColumn extends StatelessWidget {
  const _CenterColumn({
    required this.telemetry,
    required this.road,
    required this.textPrimary,
    required this.textSecondary,
  });

  final LiveTelemetryState telemetry;
  final RoadAwarenessState road;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final RoadAlert? alert = road.activeAlert ?? (road.alerts.isNotEmpty ? road.alerts.last : null);
    final String banner = _alertBanner(alert, l10n);
    final TurnKind? turn = telemetry.isTurnActiveAt(DateTime.now()) ? telemetry.latestTurn : null;
    final String? turnIcon = switch (turn) {
      TurnKind.right => '↪️',
      TurnKind.left => '↩️',
      TurnKind.uTurn => '🔄',
      null => null,
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(l10n.telemetrySpeed, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: textSecondary)),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: telemetry.smoothedSpeedKmh, end: telemetry.smoothedSpeedKmh),
            duration: const Duration(milliseconds: 300),
            builder: (BuildContext context, double value, Widget? child) {
              return Text(
                value.toStringAsFixed(0),
                key: const Key('cockpitSpeed'),
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: textPrimary,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Manrope',
                    ),
              );
            },
          ),
          Text('km/h', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textSecondary)),
          if (turnIcon != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(turnIcon, key: const Key('cockpitTurn'), style: Theme.of(context).textTheme.headlineMedium),
          ],
          const SizedBox(height: 16),
          Container(
            key: const Key('cockpitAlertBanner'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.row),
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            ),
            child: Text(banner, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textPrimary), textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }

  static String _alertBanner(RoadAlert? alert, AppLocalizations l10n) {
    if (alert == null) return '✅';
    final int m = alert.distanceMeters.round();
    switch (alert.type) {
      case RoadAlertType.speedBump:
        return '⚠️ ${l10n.roadAlertSpeedBump(m)}';
      case RoadAlertType.roundabout:
        return '🔄 ${l10n.roadAlertRoundabout(m)}';
      case RoadAlertType.savedPlace:
        final String name = (alert.placeName != null && alert.placeName!.isNotEmpty)
            ? alert.placeName!
            : '📍';
        final String emoji = alert.placeEmoji ?? '📍';
        return '$emoji $name · ${m}m';
      case RoadAlertType.fatigue:
        return '☕ ${l10n.roadAlertFatigue}';
    }
  }
}

class _RightColumn extends StatelessWidget {
  const _RightColumn({
    required this.telemetry,
    required this.road,
    required this.textPrimary,
    required this.textSecondary,
    required this.hudMirrored,
    required this.onToggleHud,
    required this.onQuickNote,
  });

  final LiveTelemetryState telemetry;
  final RoadAwarenessState road;
  final Color textPrimary;
  final Color textSecondary;
  final bool hudMirrored;
  final VoidCallback onToggleHud;
  final void Function(String emoji, String label) onQuickNote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final String traffic = telemetry.heavyTraffic ? '  🚦' : '';
    final String eco = telemetry.ecoIndex.toStringAsFixed(1);
    final double g = telemetry.forwardAccelMs2;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('🧘‍♂️ ${telemetry.drivingScore.toStringAsFixed(0)}%$traffic', key: const Key('cockpitScore'), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('🌿 Eco $eco', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const SizedBox(height: 8),
          Text('G ${g.toStringAsFixed(1)}', key: const Key('cockpitGForce'), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          if (road.fatigueIndex >= 1.0) ...<Widget>[
            const SizedBox(height: 8),
            Text('☕ ${l10n.roadAlertFatigue}', key: const Key('cockpitFatigue'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: textSecondary)),
          ],
          const Spacer(),
          Row(
            children: <Widget>[
              Expanded(child: _QuickNoteButton(icon: '⛽', label: l10n.quickNoteRefueled, onTap: () => onQuickNote('⛽', l10n.quickNoteRefueled))),
              const SizedBox(width: 8),
              Expanded(child: _QuickNoteButton(icon: '🚦', label: l10n.quickNoteHeavyTraffic, onTap: () => onQuickNote('🚦', l10n.quickNoteHeavyTraffic))),
              const SizedBox(width: 8),
              Expanded(child: _QuickNoteButton(icon: '🅿️', label: l10n.quickNoteParkedHere, onTap: () => onQuickNote('🅿️', l10n.quickNoteParkedHere))),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('hudMirrorToggle'),
              onPressed: onToggleHud,
              icon: const Icon(Icons.flip),
              label: Text(hudMirrored ? 'HUD Mirror ON' : 'HUD Mirror'),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickNoteButton extends StatelessWidget {
  const _QuickNoteButton({required this.icon, required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
        child: Text(icon, style: const TextStyle(fontSize: 22)),
      ),
    );
  }
}









