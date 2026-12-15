import 'package:flutter/material.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../services/motion_score.dart';
import '../../../services/motion_tuning.dart';
import '../domain/eco_score_model.dart';
import 'score_gauge_widget.dart';

/// Extension to add route quality metadata to [EcoScoreModel].
extension RouteQualityExtension on EcoScoreModel {
  /// GPS quality label based on the implicit accuracy of the trip's fixes.
  ///
  /// This is a cheap heuristic over the already-computed score and event count;
  /// the full implementation can swap in per-fix accuracy without touching the
  /// widget.
  String gpsQualityLabel(AppLocalizations l10n) {
    if (score >= MotionTuning.scoreExcellentMin && totalEvents <= 2) {
      return l10n.routeQualityGood;
    }
    if (score >= MotionTuning.scoreGoodMin) return l10n.routeQualityFair;
    return l10n.routeQualityNeedsImprovement;
  }
}

/// A dashboard card presenting the Eco-Driving & Safety Score, event tallies,
/// and live G-Force metrics.
class EcoDrivingDashboardCard extends StatelessWidget {
  const EcoDrivingDashboardCard({super.key, required this.ecoScore});

  final EcoScoreModel ecoScore;

  String _feedbackText(AppLocalizations l10n) {
    switch (ecoScore.band) {
      case MotionScoreBand.excellent:
        return l10n.scoreExcellent;
      case MotionScoreBand.good:
        return l10n.scoreGood;
      case MotionScoreBand.fair:
        return l10n.scoreFair;
      case MotionScoreBand.poor:
        return l10n.scorePoor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      container: true,
      label: l10n.ecoScoreSemantics(
        l10n.motionSummaryTitle,
        ecoScore.score,
        _feedbackText(l10n),
        ecoScore.gpsQualityLabel(l10n),
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.eco_rounded, color: scheme.primary, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.motionSummaryTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _feedbackText(l10n),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: ScoreGaugeWidget(
                  score: ecoScore.score,
                  band: ecoScore.band,
                ),
              ),
              const SizedBox(height: 20),
              // Event metrics grid
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: _MetricItem(
                      icon: Icons.speed,
                      label: l10n.harshAcceleration,
                      value: '${ecoScore.harshAccelCount}x',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MetricItem(
                      icon: Icons.aod,
                      label: l10n.harshBraking,
                      value: '${ecoScore.harshBrakeCount}x',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MetricItem(
                      icon: Icons.turn_right_rounded,
                      label: l10n.sharpTurn,
                      value: '${ecoScore.sharpTurnCount}x',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MetricItem(
                      icon: Icons.check_circle_outline,
                      label: l10n.smoothness,
                      value: '${ecoScore.smoothnessPercentage.toInt()}%',
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              // Real-Time G-Force Row
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: <Widget>[
                  Text(
                    l10n.effectiveGForceReading(
                      ecoScore.currentGForce.toStringAsFixed(2),
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  Text(
                    '•',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    l10n.maxLateralGForceReading(
                      ecoScore.maxLateralGForce.toStringAsFixed(2),
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricItem extends StatelessWidget {
  const _MetricItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: scheme.primary),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
