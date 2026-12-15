import '../data/models/agent_insight.dart';
import '../data/models/place.dart';
import '../data/models/motion_snapshot.dart';
import 'weather_service.dart';
import 'app_health_logger.dart';

/// Anonymised snapshot of everything the agent reasons about.
class AgentContext {
  const AgentContext({
    required this.places,
    required this.health,
    this.lastSynced,
    this.isSignedIn = false,
    this.now,
    this.motion = MotionSnapshot.none,
    this.trackingPaused = false,
    this.weather,
  });

  final List<Place> places;
  final HealthSummary health;

  /// Last successful sync, or null when the device has never synced.
  final DateTime? lastSynced;

  final bool isSignedIn;

  /// Today's measured motion. Kept on the context for callers/tests that
  /// snapshot tracker state; actionable Smart Insights no longer surface a
  /// passive motion-summary card.
  final MotionSnapshot motion;

  /// Whether location / motion tracking is currently paused by the user (or
  /// unavailable on this edition). Produces the actionable tracking alert.
  final bool trackingPaused;

  /// Injectable clock for deterministic tests.
  final DateTime? now;

  /// Optional weather payload from the [WeatherService], may be null when not
  /// available.
  final WeatherPayload? weather;

  DateTime get _now => (now ?? DateTime.now()).toUtc();
}

/// Pure, offline insight engine for **actionable status alerts only**.
///
/// It inspects the user's local sync/account/tracking state and produces
/// explainable, rule-based [AgentInsight]s that each point at a concrete fix
/// (open Account settings, or open Location settings). Passive tips, place
/// summaries and behavioral science cards are deliberately not produced: the
/// Smart Insights surface stays empty/hidden until something actually needs
/// attention.
///
/// **Weather integration:** When a [WeatherPayload] is provided via [weather],
/// the engine additionally emits vehicle-care alerts for active severe weather,
/// imminent precipitation, low visibility, extreme heat, rain/snow/severe wind,
/// and cold drop — each only when hazardous conditions are active or predicted.
/// Zero alerts are emitted for normal/mild conditions.
class LocalInsightEngine {
  const LocalInsightEngine();

  /// A backup older than this, while signed in, is considered overdue.
  static const Duration staleBackupAfter = Duration(days: 7);

  /// Azure-backed severe-alert TTL used when evaluating [WeatherPayload].
  static const Duration severeAlertValidWindow = Duration(minutes: 30);

  List<AgentInsight> analyze(AgentContext context) {
    final List<AgentInsight> insights = <AgentInsight>[];

    // --- Existing non-weather checks ---
    if (!context.isSignedIn) {
      insights.add(
        const AgentInsight(
          id: 'not-signed-in',
          kind: AgentInsightKind.notSignedIn,
          severity: AgentInsightSeverity.warning,
          action: AgentInsightAction.openAccount,
        ),
      );
    } else {
      // Backup / sync health. A run of failures is the strongest signal.
      final int syncFailures = context.health.syncFailed;
      if (syncFailures >= 2) {
        insights.add(
          AgentInsight(
            id: 'network',
            kind: AgentInsightKind.networkWarning,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'count': syncFailures},
            action: AgentInsightAction.openAccount,
          ),
        );
      } else if (syncFailures == 1) {
        insights.add(
          AgentInsight(
            id: 'sync-issues',
            kind: AgentInsightKind.syncIssues,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'count': syncFailures},
            action: AgentInsightAction.openAccount,
          ),
        );
      }

      final DateTime? lastSynced = context.lastSynced?.toUtc();
      if (lastSynced == null ||
          context._now.difference(lastSynced) > staleBackupAfter) {
        final int days = lastSynced == null
            ? 0
            : context._now.difference(lastSynced).inDays;
        insights.add(
          AgentInsight(
            id: 'stale-backup',
            kind: AgentInsightKind.staleBackup,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'days': days},
            action: AgentInsightAction.openAccount,
          ),
        );
      }
    }

    if (context.trackingPaused) {
      insights.add(
        const AgentInsight(
          id: 'tracking-paused',
          kind: AgentInsightKind.trackingPaused,
          severity: AgentInsightSeverity.warning,
          action: AgentInsightAction.openLocation,
        ),
      );
    }

    // --- Weather-driven vehicle-care insights ---
    // Only add when a WeatherPayload is available and has data.
    if (context.weather != null) {
      insights.addAll(_weatherInsightsFromPayload(context.weather!));
    }

    insights.sort((AgentInsight a, AgentInsight b) {
      final int bySeverity = _sortValue(a).compareTo(_sortValue(b));
      return bySeverity != 0 ? bySeverity : a.id.compareTo(b.id);
    });
    return insights;
  }

  /// Generate [AgentInsight]s from the [WeatherPayload] fields:
  /// current conditions, minute nowcast, hourly/daily forecasts, and severe alerts.
  /// Converts a [WeatherPayload] into [AgentInsight]s for vehicle care alerts.
  List<AgentInsight> _weatherInsightsFromPayload(WeatherPayload payload) {
    return _weatherInsightsFromPayloadHelper(
      current: payload.currentConditions,
      minute: payload.minuteForecast,
      hourly: payload.hourlyForecast,
      daily: payload.dailyForecast,
      alerts: payload.severeAlerts,
      now: DateTime.now().toUtc(),
    );
  }

  /// Helper function that replicates the logic of [weather_service._weatherInsightsFrom].
  List<AgentInsight> _weatherInsightsFromPayloadHelper({
    CurrentConditions? current,
    MinuteForecast? minute,
    HourlyForecast? hourly,
    DailyForecast? daily,
    List<SevereAlert>? alerts,
    required DateTime now,
  }) {
    final List<AgentInsight> insights = [];
    if (alerts != null && alerts.isNotEmpty) {
      final a = alerts.first;
      insights.add(AgentInsight(
        id: 'severe-${a.category}', kind: AgentInsightKind.notSignedIn,
        severity: AgentInsightSeverity.warning,
        params: {'alertCategory': a.category, 'alertSeverity': a.severity,
          'alertDescription': a.description}, action: AgentInsightAction.openLocation,
      ));
    }
    if (minute != null) {
      final fi = minute.intervals.firstWhere((i) => i.dbz > 0,
          orElse: () => MinuteInterval(startTime: now, minute: 0, dbz: 0, shortPhrase: ''));
      if (fi.dbz > 0) {
        insights.add(AgentInsight(
          id: 'imminent-rain', kind: AgentInsightKind.motionSummary,
          severity: AgentInsightSeverity.warning,
          params: {'rainPhrase': fi.shortPhrase, 'rainBrief': fi.briefPhrase},
          action: AgentInsightAction.openLocation,
        ));
      }
    }
    if (current != null && current.visibility <= 2.0) {
      insights.add(AgentInsight(
        id: 'low-visibility', kind: AgentInsightKind.motionSummary,
        severity: AgentInsightSeverity.warning,
        params: {'visibilityKm': current.visibility}, action: AgentInsightAction.openLocation,
      ));
    }
    if (hourly != null) {
      for (final p in hourly.forecasts) {
        if (p.visibility <= 2.0) {
          final h = p.date.difference(now).inHours;
          if (h >= 0 && h <= 24) {
            insights.add(AgentInsight(
              id: 'lv-hour-${p.date.toString()}', kind: AgentInsightKind.motionSummary,
              severity: AgentInsightSeverity.warning,
              params: {'visibilityKm': p.visibility, 'hourLabel': '$h'},
              action: AgentInsightAction.openLocation,
            ));
          }
        }
      }
    }
    if (current != null && current.temperature >= 38.0) {
      insights.add(AgentInsight(
        id: 'extreme-heat', kind: AgentInsightKind.motionSummary,
        severity: AgentInsightSeverity.warning,
        params: {'temperatureC': current.temperature}, action: AgentInsightAction.openLocation,
      ));
    }
    if (hourly != null) {
      for (final p in hourly.forecasts) {
        if (p.temperature >= 38.0) {
          final h = p.date.difference(now).inHours;
          if (h >= 0 && h <= 24) {
            insights.add(AgentInsight(
              id: 'eh-hour-${p.date.toString()}', kind: AgentInsightKind.motionSummary,
              severity: AgentInsightSeverity.warning,
              params: {'temperatureC': p.temperature, 'hourLabel': '$h'},
              action: AgentInsightAction.openLocation,
            ));
          }
        }
      }
    }
    if (daily != null) {
      for (final p in daily.forecasts) {
        if (p.maximumTemperature >= 38.0) {
          insights.add(AgentInsight(
            id: 'extreme-daily-${p.date.day}', kind: AgentInsightKind.motionSummary,
            severity: AgentInsightSeverity.warning,
            params: {'temperatureC': p.maximumTemperature, 'date': '${p.date.month}/${p.date.day}'},
            action: AgentInsightAction.openLocation,
          ));
        }
      }
    }
    final bool hasRsw = current?.hasPrecipitation ?? false ||
        (hourly?.forecasts.any((p) => p.precipitationProbability >= 60) ?? false) ||
        (hourly?.forecasts.any((p) => p.windGust >= 50) ?? false) ||
        (daily?.forecasts.any((p) => p.precipitationProbability >= 60) ?? false) ||
        (daily?.forecasts.any((p) => p.windGust >= 50) ?? false);
    if (hasRsw) {
      insights.add(AgentInsight(
        id: 'rain-snow-wind', kind: AgentInsightKind.motionSummary,
        severity: AgentInsightSeverity.warning, params: {}, action: AgentInsightAction.openLocation,
      ));
    }
    if (current != null && current.temperature <= 8.0) {
      insights.add(AgentInsight(
        id: 'cold-drop', kind: AgentInsightKind.motionSummary,
        severity: AgentInsightSeverity.info,
        params: {'temperatureC': current.temperature}, action: AgentInsightAction.openLocation,
      ));
    }
    if (hourly != null) {
      for (final p in hourly.forecasts) {
        if (p.temperature <= 8.0) {
          final h = p.date.difference(now).inHours;
          if (h >= 0 && h <= 24) {
            insights.add(AgentInsight(
              id: 'cd-hour-${p.date.toString()}', kind: AgentInsightKind.motionSummary,
              severity: AgentInsightSeverity.info,
              params: {'temperatureC': p.temperature, 'hourLabel': '$h'},
              action: AgentInsightAction.openLocation,
            ));
          }
        }
      }
    }
    if (daily != null) {
      for (final p in daily.forecasts) {
        if (p.minimumTemperature <= 8.0) {
          insights.add(AgentInsight(
            id: 'cold-daily-${p.date.day}', kind: AgentInsightKind.motionSummary,
            severity: AgentInsightSeverity.info,
            params: {'temperatureC': p.minimumTemperature, 'date': '${p.date.month}/${p.date.day}'},
            action: AgentInsightAction.openLocation,
          ));
        }
      }
    }
    insights.sort((a, b) =>
        _sortValue(a).compareTo(_sortValue(b)).compareTo(a.id.compareTo(b.id)));
    return insights;
  }

  static int _sortValue(AgentInsight insight) {
    final int severity = switch (insight.severity) {
      AgentInsightSeverity.warning => 0,
      AgentInsightSeverity.suggestion => 1,
      AgentInsightSeverity.info => 2,
    };
    return severity;
  }
}