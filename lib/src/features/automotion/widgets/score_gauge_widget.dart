import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../services/motion_score.dart';

/// A circular gauge rendering the Eco-Driving score (0-100) with color bands.
class ScoreGaugeWidget extends StatelessWidget {
  const ScoreGaugeWidget({
    super.key,
    required this.score,
    required this.band,
    this.size = 140.0,
    this.strokeWidth = 12.0,
  });

  final int score;
  final MotionScoreBand band;
  final double size;
  final double strokeWidth;

  Color _bandColor(ThemeData theme) {
    // Derive every band from the active ColorScheme: a fixed green/amber/red
    // that works on a light surface fails the dark-mode contrast check.
    switch (band) {
      case MotionScoreBand.excellent:
        return theme.colorScheme.primary;
      case MotionScoreBand.good:
        return theme.colorScheme.tertiary;
      case MotionScoreBand.fair:
        return theme.colorScheme.secondary;
      case MotionScoreBand.poor:
        return theme.colorScheme.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeColor = _bandColor(theme);
    final trackColor = theme.colorScheme.surfaceContainerHighest;

    final l10n = AppLocalizations.of(context);

    return Semantics(
      label: l10n.ecoScoreOutOf100(score),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size(size, size),
              painter: _GaugePainter(
                progress: (score / 100.0).clamp(0.0, 1.0),
                activeColor: activeColor,
                trackColor: trackColor,
                strokeWidth: strokeWidth,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$score',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: activeColor,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  Text(
                    '/ 100',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    const startAngle = 0.75 * math.pi; // Start at bottom-left
    const sweepAngle = 1.5 * math.pi; // 270 degree arc

    // Draw track
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      trackPaint,
    );

    // Draw active arc
    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
