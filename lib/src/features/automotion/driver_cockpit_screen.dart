import 'dart:math' as math;

import 'dart:async';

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
import 'package:routenote/src/features/home/home_screen.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/live_telemetry_engine.dart';
import 'package:routenote/src/services/road_awareness_engine.dart';

/// Landscape driver cockpit HUD screen.
/// Full-bleed 3-column automotive cockpit with automatic P/D status badges,
/// a smart flashing radar button, a quick-pin button, a centered speedometer +
/// trip computer + forward radar, and a right context column.
class DriverCockpitScreen extends ConsumerStatefulWidget {
  const DriverCockpitScreen({super.key});

  @override
  ConsumerState<DriverCockpitScreen> createState() => _DriverCockpitScreenState();
}

class _DriverCockpitScreenState extends ConsumerState<DriverCockpitScreen>
    with SingleTickerProviderStateMixin {
  bool _hudMirrored = false;
  final DateTime _sessionStart = DateTime.now();
  double? _startDistanceKm;
  double _sessionMaxSpeedKmh = 0;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    // Lock to landscape orientations
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    try { WakelockPlus.enable().then<void>((_) {}, onError: (_) {}); } catch (_) {}
  }

  @override
  void dispose() {
    _pulseController.dispose();
    // Release wakelock and restore portrait orientation
    try { WakelockPlus.disable().then<void>((_) {}, onError: (_) {}); } catch (_) {}
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  /// Closes the cockpit. When it is the root route (startup routing lands
  /// here), there is nothing to pop, so it opens the home screen instead of
  /// leaving an empty navigator behind.
  void _closeCockpit() {
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
    }
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _handleQuickPin() async {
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

    final String line = QuickNoteFormatter.formatLine(emoji: '📍', note: l10n.cockpitQuickPin, now: now);
    if (target != null) {
      final String updatedNotes = QuickNoteFormatter.append(
        existingNotes: target.notes,
        emoji: '📍',
        note: l10n.cockpitQuickPin,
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

  Future<void> _handleRadarButton() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    Haptics.light();
    final LiveTelemetryState telemetry = ref.read(liveTelemetryProvider);
    final LiveAreaState? area = ref.read(liveAreaStateProvider).value;
    final double? lat = telemetry.latitude ?? area?.latitude;
    final double? lon = telemetry.longitude ?? area?.longitude;
    if (lat == null || lon == null) {
      _showFeedback('📷');
      return;
    }
    // Resolve providers before the first await: after it the widget may be
    // unmounted, and reading `ref` then is unsafe.
    final engine = ref.read(roadAwarenessEngineProvider);
    final sync = ref.read(roadHazardSyncServiceProvider);
    final hazard = await engine.recordManualHazard(
          lat,
          lon,
          RoadHazardType.speedCamera,
          dedupRadiusMetersOverride: 30.0,
        );
    unawaited(sync.syncDetectedHazard(hazard));
    if (!mounted) return;
    _showFeedback('📷 ${l10n.cockpitRadarSaved}');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    final LiveTelemetryState telemetry = ref.watch(liveTelemetryProvider);
    final RoadAwarenessState road = ref.watch(roadAwarenessProvider);
    final LiveAreaState? liveArea = ref.watch(liveAreaStateProvider).value;

    _startDistanceKm ??= telemetry.distanceKm;
    if (telemetry.smoothedSpeedKmh > _sessionMaxSpeedKmh) {
      _sessionMaxSpeedKmh = telemetry.smoothedSpeedKmh;
    }
    final double tripDistanceKm = math.max(0, telemetry.distanceKm - (_startDistanceKm ?? telemetry.distanceKm));
    final int elapsedMin = DateTime.now().difference(_sessionStart).inMinutes;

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
            return '🌤️ $desc $t°';
          },
          loading: () => '🌤️ …',
          error: (e, st) => '🌤️ --°',
        ) ??
        '🌤️ --°';

    final Color bg = theme.colorScheme.surface;
    final Color textPrimary = theme.colorScheme.onSurface;
    final Color textSecondary = theme.colorScheme.onSurfaceVariant;
    final bool isStationary = telemetry.smoothedSpeedKmh < 3.0;

    final RoadAlert? radarAlert = _nearestRadarAlert(road);
    final RoadAlert? nearestPlaceAlert = _nearestSavedPlaceAlert(road);
    final RoadAlert? cameraAlert = road.activeSpeedCameraAlert;

    Widget body = SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _ConsoleColumn(
                isStationary: isStationary,
                telemetry: telemetry,
                hudMirrored: _hudMirrored,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                cameraAlert: cameraAlert,
                pulse: _pulseController,
                onRadarTap: _handleRadarButton,
                onQuickPin: _handleQuickPin,
                onToggleHud: () => setState(() => _hudMirrored = !_hudMirrored),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CenterColumn(
                telemetry: telemetry,
                radarAlert: radarAlert,
                tripDistanceKm: tripDistanceKm,
                elapsedMin: elapsedMin,
                sessionMaxSpeedKmh: _sessionMaxSpeedKmh,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _RightColumn(
                liveArea: liveArea,
                road: road,
                telemetry: telemetry,
                weatherLabel: weatherLabel,
                nearestPlaceAlert: nearestPlaceAlert,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onClose: _closeCockpit,
              ),
            ),
          ],
        ),
      ),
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
        body: body,
      ),
    );
  }

  static RoadAlert? _nearestRadarAlert(RoadAwarenessState road) {
    RoadAlert? best;
    void consider(RoadAlert? a) {
      if (a == null) return;
      if (a.type == RoadAlertType.fatigue) return;
      if (best == null || a.distanceMeters < best!.distanceMeters) {
        best = a;
      }
    }
    consider(road.activeAlert);
    consider(road.activeSpeedCameraAlert);
    for (final RoadAlert a in road.alerts) {
      consider(a);
    }
    return best;
  }

  static RoadAlert? _nearestSavedPlaceAlert(RoadAwarenessState road) {
    RoadAlert? best;
    void consider(RoadAlert? a) {
      if (a == null || a.type != RoadAlertType.savedPlace) return;
      if (best == null || a.distanceMeters < best!.distanceMeters) {
        best = a;
      }
    }
    consider(road.activeAlert);
    for (final RoadAlert a in road.alerts) {
      consider(a);
    }
    return best;
  }
}

class _ConsoleColumn extends StatelessWidget {
  const _ConsoleColumn({
    required this.isStationary,
    required this.telemetry,
    required this.hudMirrored,
    required this.textPrimary,
    required this.textSecondary,
    required this.cameraAlert,
    required this.pulse,
    required this.onRadarTap,
    required this.onQuickPin,
    required this.onToggleHud,
  });

  final bool isStationary;
  final LiveTelemetryState telemetry;
  final bool hudMirrored;
  final Color textPrimary;
  final Color textSecondary;
  final RoadAlert? cameraAlert;
  final Animation<double> pulse;
  final VoidCallback onRadarTap;
  final VoidCallback onQuickPin;
  final VoidCallback onToggleHud;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color border = theme.colorScheme.outline.withValues(alpha: 0.2);
    final bool driveActive = !isStationary;
    final String eco = telemetry.ecoIndex.toStringAsFixed(1);
    final String score = '${telemetry.drivingScore.toStringAsFixed(0)}%';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricChip(
                  icon: '🧘‍♂️',
                  label: score,
                  textPrimary: textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricChip(
                  icon: '🌿',
                  label: 'Eco $eco',
                  textPrimary: textSecondary,
                  compact: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  flex: 4,
                  child: _GearStatusBadges(
                    isStationary: isStationary,
                    driveActive: driveActive,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 6,
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        flex: 3,
                        child: _RadarButton(
                          cameraAlert: cameraAlert,
                          pulse: pulse,
                          onTap: onRadarTap,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        flex: 2,
                        child: _QuickPinButton(onTap: onQuickPin),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              key: const Key('hudMirrorToggle'),
              onPressed: () {
                Haptics.light();
                onToggleHud();
              },
              icon: const Icon(Icons.flip, size: 18),
              label: Text(
                hudMirrored ? 'HUD Mirror ON' : 'HUD Mirror',
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.textPrimary,
    this.compact = false,
  });

  final String icon;
  final String label;
  final Color textPrimary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = compact
        ? Theme.of(context).textTheme.bodySmall?.copyWith(color: textPrimary, fontWeight: FontWeight.w600)
        : Theme.of(context).textTheme.titleSmall?.copyWith(color: textPrimary, fontWeight: FontWeight.w800);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.row),
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      ),
      child: Text(
        '$icon $label',
        key: icon == '🧘‍♂️' ? const Key('cockpitScore') : null,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _GearStatusBadges extends StatelessWidget {
  const _GearStatusBadges({
    required this.isStationary,
    required this.driveActive,
  });

  final bool isStationary;
  final bool driveActive;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color surface = theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.25);
    final Color border = theme.colorScheme.outline.withValues(alpha: 0.25);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: border),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: _GearBadge(
              key: const Key('cockpitGearP'),
              label: 'P',
              active: isStationary,
              activeColor: AppColors.statusWarning,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _GearBadge(
              key: const Key('cockpitGearD'),
              label: 'D',
              active: driveActive,
              activeColor: AppColors.nightAccent,
            ),
          ),
        ],
      ),
    );
  }
}

class _GearBadge extends StatelessWidget {
  const _GearBadge({
    super.key,
    required this.label,
    required this.active,
    required this.activeColor,
  });

  final String label;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color bg = active ? activeColor.withValues(alpha: 0.18) : theme.colorScheme.surface.withValues(alpha: 0.0);
    final Color border = active ? activeColor : theme.colorScheme.outline.withValues(alpha: 0.25);
    final Color text = active ? activeColor : theme.colorScheme.onSurfaceVariant;
    return SizedBox.expand(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.row),
          border: Border.all(color: border, width: active ? 1.6 : 1),
          boxShadow: active
              ? <BoxShadow>[
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.25),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
                ]
              : const <BoxShadow>[],
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.textTheme.headlineMedium?.copyWith(
            color: text,
            fontWeight: FontWeight.w900,
            fontFamily: 'Manrope',
          ),
        ),
      ),
    );
  }
}

class _RadarButton extends StatelessWidget {
  const _RadarButton({
    required this.cameraAlert,
    required this.pulse,
    required this.onTap,
  });

  final RoadAlert? cameraAlert;
  final Animation<double> pulse;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final bool active = cameraAlert != null;
    final int? meters = active ? cameraAlert!.distanceMeters.round() : null;

    return AnimatedBuilder(
      animation: pulse,
      builder: (BuildContext context, Widget? child) {
        final double t = active ? (0.35 + (pulse.value * 0.65)) : 0.0;
        final Color amber = AppColors.nightAccent;
        final Color bg = active
            ? Color.lerp(theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.2), amber.withValues(alpha: 0.22), t)!
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.18);
        final Color border = active
            ? Color.lerp(amber.withValues(alpha: 0.55), amber, t)!
            : theme.colorScheme.outline.withValues(alpha: 0.25);
        final List<BoxShadow> shadows = active
            ? <BoxShadow>[
                BoxShadow(
                  color: amber.withValues(alpha: 0.18 + (0.22 * t)),
                  blurRadius: 10 + (10 * t),
                  spreadRadius: 1 + (2 * t),
                ),
              ]
            : const <BoxShadow>[];

        return SizedBox.expand(
          child: Material(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.card),
            child: InkWell(
              key: const Key('cockpitRadarButton'),
              borderRadius: BorderRadius.circular(AppRadii.card),
              onTap: () {
                Haptics.light();
                onTap();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  border: Border.all(color: border, width: active ? 1.8 : 1.0),
                  boxShadow: shadows,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      active ? '📷 ${meters}m' : '📷',
                      key: const Key('cockpitRadarButtonLabel'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: active ? amber : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'Manrope',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      active ? l10n.cockpitRadarAhead : l10n.cockpitRadarButton,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: active ? amber.withValues(alpha: 0.95) : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickPinButton extends StatelessWidget {
  const _QuickPinButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return SizedBox.expand(
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: InkWell(
          key: const Key('cockpitQuickPinButton'),
          borderRadius: BorderRadius.circular(AppRadii.card),
          onTap: () {
            Haptics.light();
            onTap();
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.25)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text('📍', style: theme.textTheme.titleLarge),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.cockpitQuickPin,
                    key: const Key('cockpitQuickPinLabel'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenterColumn extends StatelessWidget {
  const _CenterColumn({
    required this.telemetry,
    required this.radarAlert,
    required this.tripDistanceKm,
    required this.elapsedMin,
    required this.sessionMaxSpeedKmh,
    required this.textPrimary,
    required this.textSecondary,
  });

  final LiveTelemetryState telemetry;
  final RoadAlert? radarAlert;
  final double tripDistanceKm;
  final int elapsedMin;
  final double sessionMaxSpeedKmh;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TurnKind? turn = telemetry.isTurnActiveAt(DateTime.now()) ? telemetry.latestTurn : null;
    final String? turnIcon = switch (turn) {
      TurnKind.right => '↪️',
      TurnKind.left => '↩️',
      TurnKind.uTurn => '🔄',
      null => null,
    };

    final double accel = telemetry.forwardAccelMs2;
    // Normalize to [-3, 3] m/s^2 for a subtle bar.
    final double accelNorm = (accel / 3.0).clamp(-1.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text('km/h', style: theme.textTheme.labelLarge?.copyWith(color: textSecondary, letterSpacing: 1.2)),
          const SizedBox(height: 6),
          _AccelBar(value: accelNorm, color: AppColors.nightAccent),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              telemetry.smoothedSpeedKmh.toStringAsFixed(0),
              key: const Key('cockpitSpeed'),
              style: theme.textTheme.displayLarge?.copyWith(
                color: textPrimary,
                fontWeight: FontWeight.w800,
                fontFamily: 'Manrope',
                fontSize: 84,
                height: 0.95,
              ),
            ),
          ),
          if (turnIcon != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(turnIcon, key: const Key('cockpitTurn'), style: theme.textTheme.headlineMedium),
          ],
          const SizedBox(height: 10),
          _TripComputerStrip(
            tripDistanceKm: tripDistanceKm,
            elapsedMin: elapsedMin,
            sessionMaxSpeedKmh: sessionMaxSpeedKmh,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
          const SizedBox(height: 10),
          _ForwardRadarPill(
            alert: radarAlert,
            textPrimary: textPrimary,
          ),
        ],
      ),
    );
  }
}

class _AccelBar extends StatelessWidget {
  const _AccelBar({required this.value, required this.color});
  final double value; // -1..1
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color track = theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);
    return SizedBox(
      key: const Key('cockpitAccelBar'),
      height: 6,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final double mid = c.maxWidth / 2;
            final double mag = (value.abs() * mid).clamp(0.0, mid);
            final double left = value >= 0 ? mid : mid - mag;
            return Stack(
              children: <Widget>[
                Positioned.fill(child: ColoredBox(color: track)),
                Positioned(
                  left: mid - 0.5,
                  top: 0,
                  bottom: 0,
                  width: 1,
                  child: ColoredBox(color: theme.colorScheme.outline.withValues(alpha: 0.4)),
                ),
                Positioned(
                  left: left,
                  top: 0,
                  bottom: 0,
                  width: mag.clamp(1.0, mid),
                  child: ColoredBox(color: value >= 0 ? color : AppColors.statusWarning),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TripComputerStrip extends StatelessWidget {
  const _TripComputerStrip({
    required this.tripDistanceKm,
    required this.elapsedMin,
    required this.sessionMaxSpeedKmh,
    required this.textPrimary,
    required this.textSecondary,
  });

  final double tripDistanceKm;
  final int elapsedMin;
  final double sessionMaxSpeedKmh;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle label = theme.textTheme.labelSmall?.copyWith(color: textSecondary, fontWeight: FontWeight.w600) ?? TextStyle(color: textSecondary, fontSize: 10);
    final TextStyle value = theme.textTheme.titleSmall?.copyWith(color: textPrimary, fontWeight: FontWeight.w800) ?? TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.w800);
    Widget item(String v, String u, {Key? key}) {
      return Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(v, key: key, style: value, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(u, style: label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      );
    }

    return Container(
      key: const Key('cockpitTripComputer'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.row),
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      ),
      child: Row(
        children: <Widget>[
          item(tripDistanceKm.toStringAsFixed(1), 'km', key: const Key('cockpitTripDistance')),
          _divider(theme),
          item('$elapsedMin', 'min', key: const Key('cockpitTripElapsed')),
          _divider(theme),
          item(sessionMaxSpeedKmh.toStringAsFixed(0), 'Max', key: const Key('cockpitTripMax')),
        ],
      ),
    );
  }

  Widget _divider(ThemeData theme) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: theme.colorScheme.outline.withValues(alpha: 0.2),
    );
  }
}

class _ForwardRadarPill extends StatelessWidget {
  const _ForwardRadarPill({required this.alert, required this.textPrimary});
  final RoadAlert? alert;
  final Color textPrimary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final String label;
    final String icon;
    if (alert == null) {
      icon = '◎';
      label = '-- m';
    } else {
      final int m = alert!.distanceMeters.round();
      switch (alert!.type) {
        case RoadAlertType.speedCamera:
          icon = '📷';
          label = '${m}m';
          break;
        case RoadAlertType.speedBump:
          icon = '⚠️';
          label = '${m}m';
          break;
        case RoadAlertType.pothole:
          icon = '🕳️';
          label = '${m}m';
          break;
        case RoadAlertType.roundabout:
          icon = '🔄';
          label = '${m}m';
          break;
        case RoadAlertType.savedPlace:
          icon = alert!.placeEmoji ?? '📍';
          final String name = (alert!.placeName != null && alert!.placeName!.isNotEmpty) ? alert!.placeName! : '';
          label = name.isEmpty ? '${m}m' : '$name ${m}m';
          break;
        case RoadAlertType.fatigue:
          icon = '☕';
          label = l10n.roadAlertFatigue;
          break;
      }
    }

    return Container(
      key: const Key('cockpitRadar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(icon, style: theme.textTheme.bodyLarge),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              key: const Key('cockpitRadarLabel'),
              style: theme.textTheme.bodyMedium?.copyWith(color: textPrimary, fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _RightColumn extends StatelessWidget {
  const _RightColumn({
    required this.liveArea,
    required this.road,
    required this.telemetry,
    required this.weatherLabel,
    required this.nearestPlaceAlert,
    required this.textPrimary,
    required this.textSecondary,
    required this.onClose,
  });

  final LiveAreaState? liveArea;
  final RoadAwarenessState road;
  final LiveTelemetryState telemetry;
  final String weatherLabel;
  final RoadAlert? nearestPlaceAlert;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final String areaName = liveArea?.areaName ?? '--';
    final String areaEmoji = liveArea?.emoji ?? '📍';
    final String roadName = road.currentRoadName ?? '--';
    final double? heading = telemetry.headingDeg ?? road.headingDeg;
    final String compass = heading == null
        ? '--'
        : _compassLabel(heading, Localizations.localeOf(context).languageCode);

    final String placeLine;
    if (nearestPlaceAlert == null) {
      placeLine = '📍 --';
    } else {
      final String name = (nearestPlaceAlert!.placeName != null && nearestPlaceAlert!.placeName!.isNotEmpty)
          ? nearestPlaceAlert!.placeName!
          : '📍';
      final String emoji = nearestPlaceAlert!.placeEmoji ?? '📍';
      final int m = nearestPlaceAlert!.distanceMeters.round();
      placeLine = '$emoji $name · ${m}m';
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  '$areaEmoji $areaName',
                  style: theme.textTheme.titleSmall?.copyWith(color: textPrimary, fontWeight: FontWeight.w700),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  key: const Key('cockpitClose'),
                  onPressed: onClose,
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: l10n.exitCockpit,
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '🛣️ $roadName',
            key: const Key('cockpitStreet'),
            style: theme.textTheme.bodyMedium?.copyWith(color: textPrimary, fontWeight: FontWeight.w600),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            '🧭 ${l10n.compass} $compass',
            key: const Key('cockpitCompass'),
            style: theme.textTheme.bodyMedium?.copyWith(color: textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            placeLine,
            key: const Key('cockpitNearestPlace'),
            style: theme.textTheme.bodyMedium?.copyWith(color: textSecondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const Spacer(),
          if (road.fatigueIndex >= 1.0) ...<Widget>[
            Text(
              '☕ ${l10n.roadAlertFatigue}',
              key: const Key('cockpitFatigue'),
              style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
          ],
          Text(
            weatherLabel,
            key: const Key('cockpitWeather'),
            style: theme.textTheme.bodyMedium?.copyWith(color: textSecondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  static String _compassLabel(double deg, String languageCode) {
    const List<String> en = <String>['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    const List<String> ar = <String>['ش', 'ش.ش', 'ش.ق', 'ج.ش', 'ج', 'ج.غ', 'غ', 'ش.غ'];
    final int idx = ((deg % 360) / 45).round() % 8;
    final String cardinal = languageCode == 'ar' ? ar[idx] : en[idx];
    return '${deg.toStringAsFixed(0)}° $cardinal';
  }
}
