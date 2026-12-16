import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/data/models/live_area_state.dart';
import 'package:routenote/src/services/live_telemetry_engine.dart';
import 'package:routenote/src/services/road_awareness_engine.dart';

/// Landscape driver cockpit HUD screen.
/// Shows a 3-column automotive HMI cockpit with:
/// - Left: Context & road info (area, weather, compass)
/// - Center: Speedometer + live event radar banner
/// - Right: Telemetry, quick notes & HUD controls
/// Orients to landscape on enter and keeps the screen awake during driving.
/// Restores portrait mode on dispose.
class DriverCockpitScreen extends StatefulWidget {
  const DriverCockpitScreen({super.key});

  @override
  State<DriverCockpitScreen> createState() => _DriverCockpitScreenState();
}

class _DriverCockpitScreenState extends State<DriverCockpitScreen> {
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
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    // Release wakelock and restore portrait orientation
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  void _showFeedback(String message) {
    setState(() => _lastAction = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    // Sample/demo values (wired for UI/tests; live providers can be connected later)
    final LiveTelemetryState telemetry = LiveTelemetryState(
      smoothedSpeedKmh: 90,
      drivingScore: 98,
    );
    final RoadAwarenessState road = RoadAwarenessState(
      currentRoadName: 'محور 26 يوليو',
      headingDeg: 45,
    );
    final LiveAreaState liveArea = LiveAreaState(
      areaName: 'Cairo',
      emoji: '📍',
      arrivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
      latitude: 30.0,
      longitude: 31.0,
      lastUpdatedAt: DateTime.now().toUtc(),
    );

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
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _CenterColumn(
                      telemetry: telemetry,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RightColumn(
                      telemetry: telemetry,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      hudMirrored: _hudMirrored,
                      onToggleHud: () => setState(() => _hudMirrored = !_hudMirrored),
                      onQuickNote: (String emoji) => _showFeedback('${l10n.quickNotesTitle}: $emoji'),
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
          _showFeedback('⛽ ${l10n.quickNoteRefueled}');
        } else if (v < -300) {
          // Swipe Left: tag speed bump
          _showFeedback('⚠️ ${l10n.quickNoteAdded('Speed bump')}');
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
    required this.textPrimary,
    required this.textSecondary,
  });

  final LiveAreaState liveArea;
  final RoadAwarenessState road;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('${liveArea.emoji} ${liveArea.areaName}', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('🛣️ ${road.currentRoadName}', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textPrimary)),
          const SizedBox(height: 8),
          Text('🌤️ 18°', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const SizedBox(height: 8),
          Text('🧭 ${l10n.compass} NE', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const Spacer(),
          Text('🅿️ 500m', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: textSecondary)),
        ],
      ),
    );
  }
}

class _CenterColumn extends StatelessWidget {
  const _CenterColumn({
    required this.telemetry,
    required this.textPrimary,
    required this.textSecondary,
  });

  final LiveTelemetryState telemetry;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
            tween: Tween<double>(begin: telemetry.smoothedSpeedKmh - 2, end: telemetry.smoothedSpeedKmh),
            duration: const Duration(milliseconds: 300),
            builder: (BuildContext context, double value, Widget? child) {
              return Text(
                value.toStringAsFixed(0),
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: textPrimary,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Manrope',
                    ),
              );
            },
          ),
          Text('km/h', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textSecondary)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.row),
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            ),
            child: Text('⚠️ مطب بعد 150م', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textPrimary)),
          ),
        ],
      ),
    );
  }
}

class _RightColumn extends StatelessWidget {
  const _RightColumn({
    required this.telemetry,
    required this.textPrimary,
    required this.textSecondary,
    required this.hudMirrored,
    required this.onToggleHud,
    required this.onQuickNote,
  });

  final LiveTelemetryState telemetry;
  final Color textPrimary;
  final Color textSecondary;
  final bool hudMirrored;
  final VoidCallback onToggleHud;
  final ValueChanged<String> onQuickNote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('🧘‍♂️ ${telemetry.drivingScore.toStringAsFixed(0)}%', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('🌿 Eco ${telemetry.ecoIndex.toStringAsFixed(1)}', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const SizedBox(height: 8),
          Text('G ${telemetry.forwardAccelMs2.toStringAsFixed(1)}', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textSecondary)),
          const Spacer(),
          Row(
            children: <Widget>[
              Expanded(child: _QuickNoteButton(icon: '⛽', label: l10n.quickNoteRefueled, onTap: () => onQuickNote('⛽'))),
              const SizedBox(width: 8),
              Expanded(child: _QuickNoteButton(icon: '🚦', label: l10n.quickNoteHeavyTraffic, onTap: () => onQuickNote('🚦'))),
              const SizedBox(width: 8),
              Expanded(child: _QuickNoteButton(icon: '🅿️', label: l10n.quickNoteParkedHere, onTap: () => onQuickNote('🅿️'))),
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
      height: 68,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
          ],
        ),
      ),
    );
  }
}
