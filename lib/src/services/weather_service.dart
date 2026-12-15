import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

import '../data/models/agent_insight.dart';

// --- Safe numeric parsing (Open-Meteo may return int for whole numbers) ---

double _asDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

int _asInt(Object? value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

const Map<String, String> _headers = <String, String>{
  'Accept': 'application/json',
  'User-Agent': 'MapNote/1.0 (+https://github.com/Gthruworldwide/MapNote-App)',
};

const String _cacheBoxName = 'weather_cache';

Future<Box<dynamic>> _openCacheBox() async {
  if (Hive.isBoxOpen(_cacheBoxName)) {
    return Hive.box<dynamic>(_cacheBoxName);
  }
  return Hive.openBox<dynamic>(_cacheBoxName);
}

String _bucketCoordinate(double lat, double lon) {
  final double latBucket = (lat * 20).roundToDouble() / 20;
  final double lonBucket = (lon * 20).roundToDouble() / 20;
  return '$latBucket,$lonBucket';
}

// --- Current Conditions ---

class CurrentConditions {
  final String phrase;
  final double temperature;
  final double realFeel;
  final double visibility;
  final double windSpeed;
  final double windGust;
  final bool hasPrecipitation;

  const CurrentConditions({
    required this.phrase,
    required this.temperature,
    required this.realFeel,
    required this.visibility,
    required this.windSpeed,
    required this.windGust,
    required this.hasPrecipitation,
  });

  factory CurrentConditions.fromJson(Map<String, dynamic> json) {
    return CurrentConditions(
      phrase: json['phrase'] as String? ?? 'Unknown',
      temperature: _asDouble(json['temperature']),
      realFeel: _asDouble(json['realFeel']),
      visibility: _asDouble(json['visibility'], 10.0),
      windSpeed: _asDouble(json['windSpeed']),
      windGust: _asDouble(json['windGust']),
      hasPrecipitation: json['hasPrecipitation'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'phrase': phrase,
        'temperature': temperature,
        'realFeel': realFeel,
        'visibility': visibility,
        'windSpeed': windSpeed,
        'windGust': windGust,
        'hasPrecipitation': hasPrecipitation,
      };
}

class CurrentConditionsCacheEntry {
  final CurrentConditions model;
  final DateTime cachedAt;

  CurrentConditionsCacheEntry({
    required this.model,
    required this.cachedAt,
  });

  factory CurrentConditionsCacheEntry.fromModel(CurrentConditions m) {
    return CurrentConditionsCacheEntry(model: m, cachedAt: DateTime.now().toUtc());
  }

  factory CurrentConditionsCacheEntry.fromJson(Map<String, dynamic> json) {
    return CurrentConditionsCacheEntry(
      model: CurrentConditions.fromJson(json),
      cachedAt: DateTime.tryParse(json['cachedAt'] as String? ?? '')?.toUtc() ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        ...model.toJson(),
        'cachedAt': cachedAt.toIso8601String(),
      };

  bool isValid(int ttlMinutes) {
    return DateTime.now().toUtc().difference(cachedAt).inMinutes < ttlMinutes;
  }
}

// --- Minute Forecast ---

class MinuteForecast {
  final String briefPhrase;
  final String shortPhrase;
  final List<MinuteInterval> intervals;

  const MinuteForecast({
    required this.briefPhrase,
    required this.shortPhrase,
    required this.intervals,
  });

  factory MinuteForecast.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> summary =
        (json['summary'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final List<dynamic> intervalsJson =
        (json['intervals'] as List<dynamic>?) ?? const <dynamic>[];
    return MinuteForecast(
      briefPhrase: summary['briefPhrase'] as String? ?? json['briefPhrase'] as String? ?? '',
      shortPhrase: summary['shortPhrase'] as String? ?? json['shortPhrase'] as String? ?? '',
      intervals: intervalsJson
          .whereType<Map>()
          .map((Object? e) => MinuteInterval.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'briefPhrase': briefPhrase,
        'shortPhrase': shortPhrase,
        'intervals': intervals.map((MinuteInterval i) => i.toJson()).toList(),
      };
}

class MinuteInterval {
  final DateTime startTime;
  final int minute;
  final int dbz;
  final String shortPhrase;
  String get briefPhrase => shortPhrase;

  const MinuteInterval({
    required this.startTime,
    required this.minute,
    required this.dbz,
    required this.shortPhrase,
  });

  factory MinuteInterval.fromJson(Map<String, dynamic> json) {
    return MinuteInterval(
      startTime: DateTime.tryParse(json['startTime'] as String? ?? '') ?? DateTime.now().toUtc(),
      minute: _asInt(json['minute']),
      dbz: _asInt(json['dbz']),
      shortPhrase: json['shortPhrase'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'startTime': startTime.toIso8601String(),
        'minute': minute,
        'dbz': dbz,
        'shortPhrase': shortPhrase,
        'briefPhrase': briefPhrase,
      };
}

// --- Hourly Forecast ---

class HourlyForecast {
  final List<HourlyPeriod> forecasts;
  const HourlyForecast({required this.forecasts});

  factory HourlyForecast.fromJson(Map<String, dynamic> json) {
    final List<dynamic> list = (json['forecasts'] as List<dynamic>?) ?? const <dynamic>[];
    return HourlyForecast(
      forecasts: list
          .whereType<Map>()
          .map((Object? e) => HourlyPeriod.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'forecasts': forecasts.map((HourlyPeriod p) => p.toJson()).toList(),
      };
}

class HourlyPeriod {
  final DateTime date;
  final String iconPhrase;
  final bool hasPrecipitation;
  final int precipitationProbability;
  final double temperature;
  final double visibility;
  final double windSpeed;
  final double windGust;

  const HourlyPeriod({
    required this.date,
    required this.iconPhrase,
    required this.hasPrecipitation,
    required this.precipitationProbability,
    required this.temperature,
    required this.visibility,
    required this.windSpeed,
    required this.windGust,
  });

  factory HourlyPeriod.fromJson(Map<String, dynamic> json) {
    return HourlyPeriod(
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now().toUtc(),
      iconPhrase: json['iconPhrase'] as String? ?? '',
      hasPrecipitation: json['hasPrecipitation'] as bool? ?? false,
      precipitationProbability: _asInt(json['precipitationProbability']),
      temperature: _asDouble(json['temperature']),
      visibility: _asDouble(json['visibility'], 10.0),
      windSpeed: _asDouble(json['windSpeed']),
      windGust: _asDouble(json['windGust']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date.toIso8601String(),
        'iconPhrase': iconPhrase,
        'hasPrecipitation': hasPrecipitation,
        'precipitationProbability': precipitationProbability,
        'temperature': temperature,
        'visibility': visibility,
        'windSpeed': windSpeed,
        'windGust': windGust,
      };
}

// --- Daily Forecast ---

class DailyForecast {
  final List<DailyPeriod> forecasts;
  const DailyForecast({required this.forecasts});

  factory DailyForecast.fromJson(Map<String, dynamic> json) {
    final List<dynamic> list = (json['forecasts'] as List<dynamic>?) ?? const <dynamic>[];
    return DailyForecast(
      forecasts: list
          .whereType<Map>()
          .map((Object? e) => DailyPeriod.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'forecasts': forecasts.map((DailyPeriod p) => p.toJson()).toList(),
      };
}

class DailyPeriod {
  final DateTime date;
  final String? dayIconPhrase;
  final String? nightIconPhrase;
  final double minimumTemperature;
  final double maximumTemperature;
  final int precipitationProbability;
  final double totalLiquid;
  final double windSpeed;
  final double windGust;

  const DailyPeriod({
    required this.date,
    required this.dayIconPhrase,
    required this.nightIconPhrase,
    required this.minimumTemperature,
    required this.maximumTemperature,
    required this.precipitationProbability,
    required this.totalLiquid,
    required this.windSpeed,
    required this.windGust,
  });

  factory DailyPeriod.fromJson(Map<String, dynamic> json) {
    return DailyPeriod(
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now().toUtc(),
      dayIconPhrase: json['dayIconPhrase'] as String?,
      nightIconPhrase: json['nightIconPhrase'] as String?,
      minimumTemperature: _asDouble(json['minimumTemperature']),
      maximumTemperature: _asDouble(json['maximumTemperature']),
      precipitationProbability: _asInt(json['precipitationProbability']),
      totalLiquid: _asDouble(json['totalLiquid']),
      windSpeed: _asDouble(json['windSpeed']),
      windGust: _asDouble(json['windGust']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date.toIso8601String(),
        'dayIconPhrase': dayIconPhrase,
        'nightIconPhrase': nightIconPhrase,
        'minimumTemperature': minimumTemperature,
        'maximumTemperature': maximumTemperature,
        'precipitationProbability': precipitationProbability,
        'totalLiquid': totalLiquid,
        'windSpeed': windSpeed,
        'windGust': windGust,
      };
}

// --- Severe Alerts (no provider in Open-Meteo; kept for API compat) ---

class SevereAlert {
  final String alertId;
  final String category;
  final String severity;
  final String description;
  final List<String> alertAreas;
  final DateTime startTime;
  final DateTime endTime;

  const SevereAlert({
    required this.alertId,
    required this.category,
    required this.severity,
    required this.description,
    required this.alertAreas,
    required this.startTime,
    required this.endTime,
  });

  factory SevereAlert.fromJson(Map<String, dynamic> json) {
    final dynamic areas = json['alertAreas'];
    return SevereAlert(
      alertId: json['alertId'] as String? ?? '',
      category: json['category'] as String? ?? '',
      severity: json['severity'] as String? ?? '',
      description: json['description'] as String? ?? '',
      alertAreas: areas is List ? areas.map((dynamic e) => e.toString()).toList() : const <String>[],
      startTime: DateTime.tryParse(json['startTime'] as String? ?? '') ?? DateTime.now().toUtc(),
      endTime: DateTime.tryParse(json['endTime'] as String? ?? '') ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'alertId': alertId,
        'category': category,
        'severity': severity,
        'description': description,
        'alertAreas': alertAreas,
        'startTime': startTime.toIso8601String(),
        'endTime': endTime.toIso8601String(),
      };
}

// --- Open-Meteo mapping ---

String _openMeteoWeatherCodeToPhrase(int code) {
  const Map<int, String> codes = <int, String>{
    0: 'Clear sky',
    1: 'Mainly clear',
    2: 'Partly cloudy',
    3: 'Overcast',
    45: 'Fog',
    48: 'Fog',
    51: 'Drizzle',
    53: 'Drizzle',
    55: 'Drizzle',
    56: 'Freezing drizzle',
    57: 'Freezing drizzle',
    61: 'Rain',
    63: 'Rain',
    65: 'Rain',
    66: 'Freezing rain',
    67: 'Freezing rain',
    71: 'Snow fall',
    73: 'Snow fall',
    75: 'Snow fall',
    77: 'Snow grains',
    80: 'Rain showers',
    81: 'Rain showers',
    82: 'Rain showers',
    85: 'Snow showers',
    86: 'Snow showers',
    95: 'Thunderstorm',
    96: 'Thunderstorm with hail',
    99: 'Thunderstorm with hail',
  };
  return codes[code] ?? 'Unknown';
}

bool _isPrecipitationWeatherCode(int code) {
  return const <int>{51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99}
      .contains(code);
}

int _nearestHourlyIndex(List<dynamic> times) {
  if (times.isEmpty) return -1;
  final DateTime now = DateTime.now().toUtc();
  int best = 0;
  Duration bestDiff = const Duration(days: 999);
  for (int i = 0; i < times.length; i++) {
    final Object? t = times[i];
    if (t is! String) continue;
    final DateTime? dt = DateTime.tryParse(t);
    if (dt == null) continue;
    final Duration diff = dt.toUtc().difference(now).abs();
    if (diff < bestDiff) {
      bestDiff = diff;
      best = i;
    }
  }
  return best;
}

CurrentConditions parseCurrentConditionsFromOpenMeteo(Map<String, dynamic> data) {
  final Map<String, dynamic> cw = (data['current'] as Map<String, dynamic>?) ??
      (data['current_weather'] as Map<String, dynamic>?) ??
      const <String, dynamic>{};

  final int weatherCode = _asInt(cw['weather_code'] ?? cw['weathercode']);
  final double temperature = _asDouble(cw['temperature_2m'] ?? cw['temperature']);
  final double realFeel = _asDouble(cw['apparent_temperature'] ?? cw['temperature_2m'] ?? cw['temperature']);
  final double windSpeed = _asDouble(cw['wind_speed_10m'] ?? cw['windspeed']);
  final double windGust = _asDouble(cw['wind_gusts_10m'] ?? cw['windgusts']);

  double visibilityKm = 10.0;
  bool hasPrecip = _isPrecipitationWeatherCode(weatherCode);
  final Object? hourly = data['hourly'];
  if (hourly is Map<String, dynamic>) {
    final List<dynamic> times = (hourly['time'] as List<dynamic>?) ?? const <dynamic>[];
    final List<dynamic> vis = (hourly['visibility'] as List<dynamic>?) ?? const <dynamic>[];
    final List<dynamic> precipProb =
        (hourly['precipitation_probability'] as List<dynamic>?) ?? const <dynamic>[];
    final int idx = _nearestHourlyIndex(times);
    if (idx >= 0 && idx < vis.length) {
      visibilityKm = _asDouble(vis[idx]) / 1000.0;
    }
    if (idx >= 0 && idx < precipProb.length) {
      hasPrecip = hasPrecip || _asInt(precipProb[idx]) >= 50;
    }
  }

  return CurrentConditions(
    phrase: _openMeteoWeatherCodeToPhrase(weatherCode),
    temperature: temperature,
    realFeel: realFeel,
    visibility: visibilityKm,
    windSpeed: windSpeed,
    windGust: windGust,
    hasPrecipitation: hasPrecip,
  );
}

HourlyForecast? parseHourlyForecastFromOpenMeteo(Map<String, dynamic> data) {
  final Object? hourly = data['hourly'];
  if (hourly is! Map<String, dynamic>) return null;
  final List<dynamic> times = (hourly['time'] as List<dynamic>?) ?? const <dynamic>[];
  if (times.isEmpty) return null;
  final List<dynamic> precip = (hourly['precipitation_probability'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> vis = (hourly['visibility'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> wind = (hourly['wind_speed_10m'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> gust = (hourly['wind_gusts_10m'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> temp = (hourly['temperature_2m'] as List<dynamic>?) ?? const <dynamic>[];

  final List<HourlyPeriod> periods = <HourlyPeriod>[];
  for (int i = 0; i < times.length; i++) {
    final DateTime? dt = DateTime.tryParse(times[i]?.toString() ?? '');
    if (dt == null) continue;
    final int precipProb = i < precip.length ? _asInt(precip[i]) : 0;
    final double visKm = i < vis.length ? _asDouble(vis[i]) / 1000.0 : 10.0;
    periods.add(HourlyPeriod(
      date: dt.toUtc(),
      iconPhrase: precipProb >= 50 ? 'Rain' : 'Clear',
      hasPrecipitation: precipProb >= 50,
      precipitationProbability: precipProb,
      temperature: i < temp.length ? _asDouble(temp[i]) : 0,
      visibility: visKm,
      windSpeed: i < wind.length ? _asDouble(wind[i]) : 0,
      windGust: i < gust.length ? _asDouble(gust[i]) : 0,
    ));
  }
  return periods.isEmpty ? null : HourlyForecast(forecasts: periods);
}

DailyForecast? parseDailyForecastFromOpenMeteo(Map<String, dynamic> data) {
  final Object? daily = data['daily'];
  if (daily is! Map<String, dynamic>) return null;
  final List<dynamic> times = (daily['time'] as List<dynamic>?) ?? const <dynamic>[];
  if (times.isEmpty) return null;
  final List<dynamic> tMax = (daily['temperature_2m_max'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> tMin = (daily['temperature_2m_min'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> precip = (daily['precipitation_probability_max'] as List<dynamic>?) ?? const <dynamic>[];

  final List<DailyPeriod> periods = <DailyPeriod>[];
  for (int i = 0; i < times.length; i++) {
    final DateTime? dt = DateTime.tryParse(times[i]?.toString() ?? '');
    if (dt == null) continue;
    final int precipProb = i < precip.length ? _asInt(precip[i]) : 0;
    periods.add(DailyPeriod(
      date: dt.toUtc(),
      dayIconPhrase: precipProb >= 50 ? 'Rain' : 'Clear',
      nightIconPhrase: precipProb >= 50 ? 'Rain' : 'Clear',
      minimumTemperature: i < tMin.length ? _asDouble(tMin[i]) : 0,
      maximumTemperature: i < tMax.length ? _asDouble(tMax[i]) : 0,
      precipitationProbability: precipProb,
      totalLiquid: 0,
      windSpeed: 0,
      windGust: 0,
    ));
  }
  return periods.isEmpty ? null : DailyForecast(forecasts: periods);
}

// --- Public API ---

Future<WeatherPayload> fetchAllWeather({
  required double lat,
  required double lon,
  required String language,
}) async {
  final Box<dynamic> box = await _openCacheBox();
  final String bucket = _bucketCoordinate(lat, lon);
  final String cacheKey = '$bucket:payload';
  final Object? cached = box.get(cacheKey);
  if (cached is String && cached.isNotEmpty) {
    try {
      final Object? decoded = jsonDecode(cached);
      if (decoded is Map<String, dynamic>) {
        final int ts = _asInt(decoded['cachedAtMs']);
        if (ts > 0 && DateTime.now().millisecondsSinceEpoch - ts < 30 * 60 * 1000) {
          final CurrentConditions? current = decoded['current'] is Map<String, dynamic>
              ? CurrentConditions.fromJson(decoded['current'] as Map<String, dynamic>)
              : null;
          final HourlyForecast? hourly = decoded['hourly'] is Map<String, dynamic>
              ? HourlyForecast.fromJson(decoded['hourly'] as Map<String, dynamic>)
              : null;
          final DailyForecast? daily = decoded['daily'] is Map<String, dynamic>
              ? DailyForecast.fromJson(decoded['daily'] as Map<String, dynamic>)
              : null;
          if (current != null) {
            return WeatherPayload(current, null, hourly, daily, const <SevereAlert>[]);
          }
        }
      }
    } catch (_) {
      // ignore cache parse errors
    }
  }

  final Uri uri = Uri.https('api.open-meteo.com', '/v1/forecast', <String, String>{
    'latitude': lat.toString(),
    'longitude': lon.toString(),
    'current': 'temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_gusts_10m',
    'hourly': 'precipitation_probability,visibility,temperature_2m,wind_speed_10m,wind_gusts_10m',
    'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max',
    'timezone': 'auto',
  });

  debugPrint('Open-Meteo request: $uri');
  final http.Response resp = await http.get(uri, headers: _headers);
  if (resp.statusCode != 200) {
    throw Exception('Open-Meteo request failed (${resp.statusCode})');
  }

  final Object? decoded = jsonDecode(resp.body);
  if (decoded is! Map<String, dynamic>) {
    throw Exception('Open-Meteo response was not a JSON object');
  }

  final CurrentConditions current = parseCurrentConditionsFromOpenMeteo(decoded);
  final HourlyForecast? hourly = parseHourlyForecastFromOpenMeteo(decoded);
  final DailyForecast? daily = parseDailyForecastFromOpenMeteo(decoded);

  try {
    await box.put(cacheKey, jsonEncode(<String, dynamic>{
      'cachedAtMs': DateTime.now().millisecondsSinceEpoch,
      'current': current.toJson(),
      'hourly': hourly?.toJson(),
      'daily': daily?.toJson(),
    }));
  } catch (_) {
    // Cache write failure should not break the payload.
  }

  return WeatherPayload(current, null, hourly, daily, const <SevereAlert>[]);
}

class WeatherPayload {
  final CurrentConditions? currentConditions;
  final MinuteForecast? minuteForecast;
  final HourlyForecast? hourlyForecast;
  final DailyForecast? dailyForecast;
  final List<SevereAlert> severeAlerts;

  const WeatherPayload(
    this.currentConditions,
    this.minuteForecast,
    this.hourlyForecast,
    this.dailyForecast,
    this.severeAlerts,
  );

  List<AgentInsight> get vehicleCareInsights => _weatherInsightsFrom(
        currentConditions,
        minuteForecast,
        hourlyForecast,
        dailyForecast,
        severeAlerts,
        DateTime.now().toUtc(),
      );
}

// --- Vehicle care insights ---

List<AgentInsight> _weatherInsightsFrom(
  CurrentConditions? current,
  MinuteForecast? minute,
  HourlyForecast? hourly,
  DailyForecast? daily,
  List<SevereAlert>? alerts,
  DateTime now,
) {
  final List<AgentInsight> insights = <AgentInsight>[];
  if (alerts != null && alerts.isNotEmpty) {
    final SevereAlert a = alerts.first;
    insights.add(AgentInsight(
      id: 'severe-${a.category}',
      kind: AgentInsightKind.notSignedIn,
      severity: AgentInsightSeverity.warning,
      params: <String, Object?>{
        'alertCategory': a.category,
        'alertSeverity': a.severity,
        'alertDescription': a.description,
      },
      action: AgentInsightAction.openLocation,
    ));
  }
  if (minute != null) {
    final MinuteInterval fi = minute.intervals.firstWhere(
      (MinuteInterval i) => i.dbz > 0,
      orElse: () => MinuteInterval(startTime: now, minute: 0, dbz: 0, shortPhrase: ''),
    );
    if (fi.dbz > 0) {
      insights.add(AgentInsight(
        id: 'imminent-rain',
        kind: AgentInsightKind.motionSummary,
        severity: AgentInsightSeverity.warning,
        params: <String, Object?>{'rainPhrase': fi.shortPhrase, 'rainBrief': fi.briefPhrase},
        action: AgentInsightAction.openLocation,
      ));
    }
  }
  if (current != null && current.visibility <= 2.0) {
    insights.add(AgentInsight(
      id: 'low-visibility',
      kind: AgentInsightKind.motionSummary,
      severity: AgentInsightSeverity.warning,
      params: <String, Object?>{'visibilityKm': current.visibility},
      action: AgentInsightAction.openLocation,
    ));
  }
  if (hourly != null) {
    for (final HourlyPeriod p in hourly.forecasts) {
      if (p.visibility <= 2.0) {
        final int h = p.date.difference(now).inHours;
        if (h >= 0 && h <= 24) {
          insights.add(AgentInsight(
            id: 'lv-hour-${p.date.toIso8601String()}',
            kind: AgentInsightKind.motionSummary,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'visibilityKm': p.visibility, 'hourLabel': '$h'},
            action: AgentInsightAction.openLocation,
          ));
        }
      }
      if (p.temperature >= 38.0) {
        final int h = p.date.difference(now).inHours;
        if (h >= 0 && h <= 24) {
          insights.add(AgentInsight(
            id: 'eh-hour-${p.date.toIso8601String()}',
            kind: AgentInsightKind.motionSummary,
            severity: AgentInsightSeverity.warning,
            params: <String, Object?>{'temperatureC': p.temperature, 'hourLabel': '$h'},
            action: AgentInsightAction.openLocation,
          ));
        }
      }
      if (p.temperature <= 8.0) {
        final int h = p.date.difference(now).inHours;
        if (h >= 0 && h <= 24) {
          insights.add(AgentInsight(
            id: 'cd-hour-${p.date.toIso8601String()}',
            kind: AgentInsightKind.motionSummary,
            severity: AgentInsightSeverity.info,
            params: <String, Object?>{'temperatureC': p.temperature, 'hourLabel': '$h'},
            action: AgentInsightAction.openLocation,
          ));
        }
      }
    }
  }
  if (current != null && current.temperature >= 38.0) {
    insights.add(AgentInsight(
      id: 'extreme-heat',
      kind: AgentInsightKind.motionSummary,
      severity: AgentInsightSeverity.warning,
      params: <String, Object?>{'temperatureC': current.temperature},
      action: AgentInsightAction.openLocation,
    ));
  }
  if (daily != null) {
    for (final DailyPeriod p in daily.forecasts) {
      if (p.maximumTemperature >= 38.0) {
        insights.add(AgentInsight(
          id: 'extreme-daily-${p.date.day}',
          kind: AgentInsightKind.motionSummary,
          severity: AgentInsightSeverity.warning,
          params: <String, Object?>{'temperatureC': p.maximumTemperature, 'date': '${p.date.month}/${p.date.day}'},
          action: AgentInsightAction.openLocation,
        ));
      }
      if (p.minimumTemperature <= 8.0) {
        insights.add(AgentInsight(
          id: 'cold-daily-${p.date.day}',
          kind: AgentInsightKind.motionSummary,
          severity: AgentInsightSeverity.info,
          params: <String, Object?>{'temperatureC': p.minimumTemperature, 'date': '${p.date.month}/${p.date.day}'},
          action: AgentInsightAction.openLocation,
        ));
      }
    }
  }
  final bool hasRsw = (current?.hasPrecipitation ?? false) ||
      (hourly?.forecasts.any((HourlyPeriod p) => p.precipitationProbability >= 60) ?? false) ||
      (hourly?.forecasts.any((HourlyPeriod p) => p.windGust >= 50) ?? false) ||
      (daily?.forecasts.any((DailyPeriod p) => p.precipitationProbability >= 60) ?? false) ||
      (daily?.forecasts.any((DailyPeriod p) => p.windGust >= 50) ?? false);
  if (hasRsw) {
    insights.add(const AgentInsight(
      id: 'rain-snow-wind',
      kind: AgentInsightKind.motionSummary,
      severity: AgentInsightSeverity.warning,
      params: <String, Object?>{},
      action: AgentInsightAction.openLocation,
    ));
  }
  if (current != null && current.temperature <= 8.0) {
    insights.add(AgentInsight(
      id: 'cold-drop',
      kind: AgentInsightKind.motionSummary,
      severity: AgentInsightSeverity.info,
      params: <String, Object?>{'temperatureC': current.temperature},
      action: AgentInsightAction.openLocation,
    ));
  }
  insights.sort((AgentInsight a, AgentInsight b) {
    final int bySeverity = _sortValue(a).compareTo(_sortValue(b));
    return bySeverity != 0 ? bySeverity : a.id.compareTo(b.id);
  });
  return insights;
}

int _sortValue(AgentInsight insight) {
  switch (insight.severity) {
    case AgentInsightSeverity.warning:
      return 0;
    case AgentInsightSeverity.suggestion:
      return 1;
    case AgentInsightSeverity.info:
      return 2;
  }
}
