import 'dart:convert';
import 'dart:core';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

import '../data/models/agent_insight.dart';

// Minimal _parseNum helper
double _parseNum(dynamic v) {
  if (v == null) return 0.0;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0.0;
  return 0.0;
}

// Key resolution
Future<String> _loadAzureKey() async {
  final storage = FlutterSecureStorage();
  final key = await storage.read(key: 'azure_maps_key');
  if (key != null && key.isNotEmpty) return key;
  return String.fromEnvironment('AZURE_MAPS_KEY');
}

Future<bool> _hasUsableKey() async {
  final key = await _loadAzureKey();
  return key.isNotEmpty;
}

// HTTP fetch with fallback
Future<http.Response> _fetch({
  required Uri azureUri,
  required Map<String, dynamic> openMeteoParams,
}) async {
  const Map<String, String> headers = <String, String>{
    'Accept': 'application/json',
    'User-Agent': 'MapNote/1.0 (+https://github.com/Gthruworldwide/MapNote-App)',
  };

  if (await _hasUsableKey()) {
    try {
      final key = await _loadAzureKey();
      // Build URI with subscription key
      final params = <String, String>{};
      azureUri.queryParameters.forEach((k, v) => params[k] = v);
      params['subscription-key'] = key;
      final uri = Uri(
        scheme: azureUri.scheme,
        host: azureUri.host,
        port: azureUri.port,
        path: azureUri.path,
        queryParameters: params,
      );
      final resp = await http.get(uri, headers: headers);
      if (resp.statusCode == 200) return resp;
      if (resp.statusCode == 429) {
        debugPrint('Azure rate-limited, falling back to Open-Meteo');
      } else {
        debugPrint('Azure ${resp.statusCode}, falling back to Open-Meteo');
      }
    } catch (e) {
      debugPrint('Azure error: $e, falling back to Open-Meteo');
    }
  }

  // Open-Meteo fallback - build URI with all params
  final query = <String, String>{};
  openMeteoParams.forEach((String k, dynamic v) {
    if (v == null) return;
    final String value = v.toString();
    if (value.isEmpty) return;
    query[k] = value;
  });
  query.putIfAbsent('timezone', () => 'auto');
  final uri = Uri.https('api.open-meteo.com', '/v1/forecast', query);
  debugPrint('Open-Meteo fallback: $uri');
  final resp = await http.get(uri, headers: headers);
  return resp;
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

  CurrentConditions({
    required this.phrase,
    required this.temperature,
    required this.realFeel,
    required this.visibility,
    required this.windSpeed,
    required this.windGust,
    required this.hasPrecipitation,
  });

  factory CurrentConditions.fromJson(Map<String, dynamic> json) {
    final r = json['results']?[0];
    if (r == null) throw FormatException('No results');

    return CurrentConditions(
      phrase: r['phrase'] as String,
      temperature: _parseNum(r['temperature']?['value']),
      realFeel: _parseNum(r['realFeelTemperature']?['value']),
      visibility: _parseNum(r['visibility']?['value']),
      windSpeed: _parseNum(r['wind']?['speed']?['value']),
      windGust: _parseNum(r['windGust']?['value']),
      hasPrecipitation: r['hasPrecipitation'] as bool? ?? false,
    );
  }
}

class CurrentConditionsCacheEntry {
  final CurrentConditions model;
  final DateTime cachedAt;

  CurrentConditionsCacheEntry({
    required this.model,
    required this.cachedAt,
  });

  factory CurrentConditionsCacheEntry.fromModel(CurrentConditions m) {
    return CurrentConditionsCacheEntry(model: m, cachedAt: DateTime.now());
  }

  factory CurrentConditionsCacheEntry.fromJson(Map<String, dynamic> json) {
    return CurrentConditionsCacheEntry(
      model: CurrentConditions(
        phrase: json['phrase'] as String,
        temperature: (json['temperature'] as num).toDouble(),
        realFeel: (json['realFeel'] as num).toDouble(),
        visibility: (json['visibility'] as num).toDouble(),
        windSpeed: (json['windSpeed'] as num).toDouble(),
        windGust: (json['windGust'] as num).toDouble(),
        hasPrecipitation: json['hasPrecipitation'] as bool? ?? false,
      ),
      cachedAt: DateTime.parse(json['cachedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
        'phrase': model.phrase,
        'temperature': model.temperature,
        'realFeel': model.realFeel,
        'visibility': model.visibility,
        'windSpeed': model.windSpeed,
        'windGust': model.windGust,
        'hasPrecipitation': model.hasPrecipitation,
        'cachedAt': cachedAt.toIso8601String(),
      };

  bool isValid(int ttlMinutes) {
    return DateTime.now().difference(cachedAt).inMinutes < ttlMinutes;
  }

  CurrentConditions toModel() => model;
}

// --- Minute Forecast ---

class MinuteForecast {
  final String briefPhrase;
  final String shortPhrase;
  final List<MinuteInterval> intervals;

  MinuteForecast({
    required this.briefPhrase,
    required this.shortPhrase,
    required this.intervals,
  });

  factory MinuteForecast.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] ?? {};
    final intervalsList = <MinuteInterval>[];
    final intervalsJson = json['intervals'] as List<dynamic>?;
    if (intervalsJson != null) {
      for (final item in intervalsJson) {
        intervalsList.add(MinuteInterval.fromJson(item));
      }
    }
    return MinuteForecast(
      briefPhrase: summary['briefPhrase'] as String? ?? '',
      shortPhrase: summary['shortPhrase'] as String? ?? '',
      intervals: intervalsList,
    );
  }

  Map<String, dynamic> toJson() => {
    'briefPhrase': briefPhrase,
    'shortPhrase': shortPhrase,
    'intervals': intervals.map((i) => i.toJson()).toList(),
  };
}

class MinuteInterval {
  final DateTime startTime;
  final int minute;
  final int dbz;
  final String shortPhrase;
  /// Alias for compatibility with code expecting [briefPhrase].
  String get briefPhrase => shortPhrase;

  MinuteInterval({
    required this.startTime,
    required this.minute,
    required this.dbz,
    required this.shortPhrase,
  });

  factory MinuteInterval.fromJson(Map<String, dynamic> json) {
    final start = json['startTime'] as String?;
    final m = _parseNum(json['minute']).toInt();
    final d = _parseNum(json['dbz']).toInt();
    return MinuteInterval(
      startTime: start != null ? DateTime.parse(start) : DateTime.now(),
      minute: m,
      dbz: d,
      shortPhrase: json['shortPhrase'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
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
  HourlyForecast({required this.forecasts});
  factory HourlyForecast.fromJson(Map<String, dynamic> json) {
    final List<HourlyPeriod> list = [];
    final forecasts = json['forecasts'] as List<dynamic>?;
    if (forecasts != null) {
      for (final item in forecasts) {
        list.add(HourlyPeriod.fromJson(item));
      }
    }
    return HourlyForecast(forecasts: list);
  }

  Map<String, dynamic> toJson() => {
    'forecasts': forecasts.map((p) => p.toJson()).toList(),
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
  HourlyPeriod({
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
    final dateStr = json['date'] as String?;
    return HourlyPeriod(
      date: dateStr != null ? DateTime.parse(dateStr) : DateTime.now(),
      iconPhrase: json['iconPhrase'] as String? ?? '',
      hasPrecipitation: json['hasPrecipitation'] as bool? ?? false,
      precipitationProbability: _parseNum(json['precipitationProbability']).toInt(),
      temperature: _parseNum(json['temperature']?['value']),
      visibility: _parseNum(json['visibility']?['value']),
      windSpeed: _parseNum(json['wind']?['speed']?['value']),
      windGust: _parseNum(json['windGust']?['value']),
    );
  }

  Map<String, dynamic> toJson() => {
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
  DailyForecast({required this.forecasts});
  factory DailyForecast.fromJson(Map<String, dynamic> json) {
    final List<DailyPeriod> list = [];
    final forecasts = json['forecasts'] as List<dynamic>?;
    if (forecasts != null) {
      for (final item in forecasts) {
        list.add(DailyPeriod.fromJson(item));
      }
    }
    return DailyForecast(forecasts: list);
  }

  Map<String, dynamic> toJson() => {
    'forecasts': forecasts.map((p) => p.toJson()).toList(),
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
  DailyPeriod({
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
    final dateStr = json['date'] as String?;
    return DailyPeriod(
      date: dateStr != null ? DateTime.parse(dateStr) : DateTime.now(),
      dayIconPhrase: json['day']?['iconPhrase'] as String?,
      nightIconPhrase: json['night']?['iconPhrase'] as String?,
      minimumTemperature: _parseNum(json['temperature']?['minimum']?['value']),
      maximumTemperature: _parseNum(json['temperature']?['maximum']?['value']),
      precipitationProbability: _parseNum(json['precipitationProbability']).toInt(),
      totalLiquid: _parseNum(json['totalLiquid']?['value']),
      windSpeed: _parseNum(json['wind']?['speed']?['value']),
      windGust: _parseNum(json['windGust']?['value']),
    );
  }

  Map<String, dynamic> toJson() => {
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

// --- Severe Alerts ---

class SevereAlert {
  final String category;
  final String severity;
  final String description;
  final List<String> alertAreas;
  final DateTime startTime;
  final DateTime endTime;

  SevereAlert({
    required this.category,
    required this.severity,
    required this.description,
    required this.alertAreas,
    required this.startTime,
    required this.endTime,
  });
  factory SevereAlert.fromJson(Map<String, dynamic> json) {
    final results = json['results'] as List<dynamic>?;
    if (results == null || results.isEmpty) {
      return SevereAlert(
        category: '', severity: '', description: '',
        alertAreas: [], startTime: DateTime.now(), endTime: DateTime.now(),
      );
    }
    final r = results[0];
    final category = r['category'] as String? ?? '';
    final severity = r['severity'] as String? ?? '';
    final descObj = r['description'] as Map<String, dynamic>? ?? {};
    final description =
        descObj['localized'] as String? ?? descObj['english'] as String? ?? '';
    final List<String> areas = [];
    final areasList = r['alertAreas'] as List<dynamic>?;
    if (areasList != null) {
      for (final a in areasList) {
        areas.add(a['summary'] as String? ?? '');
      }
    }
    final startTime = _parseDateTime(r['startTime']);
    final endTime = _parseDateTime(r['endTime']);
    return SevereAlert(
      category: category, severity: severity, description: description,
      alertAreas: areas, startTime: startTime, endTime: endTime,
    );
  }

  Map<String, dynamic> toJson() => {
    'category': category,
    'severity': severity,
    'description': description,
    'alertAreas': alertAreas,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime.toIso8601String(),
  };
  static DateTime _parseDateTime(dynamic v) =>
      v is DateTime ? v : v is String ? DateTime.parse(v) : DateTime.now();
}

// --- Open-Meteo parsing ---

String _openMeteoWeatherCodeToPhrase(int code) {
  final Map<int, String> codes = {
    0: 'Clear sky', 1: 'Mainly clear', 2: 'Partly cloudy', 3: 'Overcast',
    45: 'Fog', 48: 'Fog', 51: 'Drizzle', 53: 'Drizzle', 55: 'Drizzle',
    56: 'Freezing drizzle', 57: 'Freezing drizzle', 61: 'Rain', 63: 'Rain',
    65: 'Rain', 66: 'Freezing rain', 67: 'Freezing rain', 71: 'Snow fall',
    73: 'Snow fall', 75: 'Snow fall', 77: 'Snow grains', 80: 'Rain showers',
    81: 'Rain showers', 82: 'Rain showers', 85: 'Snow showers', 86: 'Snow showers',
    95: 'Thunderstorm', 96: 'Thunderstorm with hail', 99: 'Thunderstorm with hail',
  };
  return codes[code] ?? 'Unknown';
}

bool _isPrecipitationWeatherCode(int code) =>
    [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82,
     85, 86, 95, 96, 99].contains(code);

CurrentConditions _parseCurrentConditionsFromOpenMeteo(Map<String, dynamic> data) {
  // New Open-Meteo "current" block (preferred) or legacy "current_weather".
  final Map<String, dynamic> cw = (data['current'] as Map<String, dynamic>?) ??
      (data['current_weather'] as Map<String, dynamic>?) ??
      const <String, dynamic>{};

  final int weatherCode = _parseNum(cw['weather_code'] ?? cw['weathercode']).toInt();
  final double temperature = _parseNum(cw['temperature_2m'] ?? cw['temperature']);
  final double realFeel = _parseNum(
    cw['apparent_temperature'] ?? cw['realFeelTemperature'] ?? cw['temperature_2m'] ?? cw['temperature'],
  );
  final double windSpeed = _parseNum(cw['wind_speed_10m'] ?? cw['windspeed']);
  final double windGust = _parseNum(cw['wind_gusts_10m'] ?? cw['windgusts']);

  // Visibility/precip are not in the "current" block in the requested shape;
  // fall back to the nearest hourly value when present.
  double visibilityKm = 10.0;
  bool hasPrecip = _isPrecipitationWeatherCode(weatherCode);
  final dynamic hourly = data['hourly'];
  if (hourly is Map<String, dynamic>) {
    final List<dynamic> times = (hourly['time'] as List<dynamic>?) ?? const <dynamic>[];
    final List<dynamic> vis = (hourly['visibility'] as List<dynamic>?) ?? const <dynamic>[];
    final List<dynamic> precipProb =
        (hourly['precipitation_probability'] as List<dynamic>?) ?? const <dynamic>[];
    final int idx = _nearestHourlyIndex(times);
    if (idx >= 0 && idx < vis.length) {
      // Open-Meteo visibility is in meters.
      visibilityKm = _parseNum(vis[idx]) / 1000.0;
    }
    if (idx >= 0 && idx < precipProb.length) {
      hasPrecip = hasPrecip || _parseNum(precipProb[idx]) >= 50;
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

// --- Coordinate bucketing ---

String _bucketCoordinate(double lat, double lon) {
  final latBucket = (lat * 20).roundToDouble() / 20;
  final lonBucket = (lon * 20).roundToDouble() / 20;
  return '$latBucket,$lonBucket';
}

// --- Public API ---

Future<WeatherPayload> fetchAllWeather({
  required double lat,
  required double lon,
  required String language,
}) async {
  final current = await fetchCurrentConditions(lat, lon, language: language);
  final minute = await fetchMinuteForecast(lat, lon, language: language);
  final hourly = await fetchHourlyForecast(lat, lon, language: language);
  final daily = await fetchDailyForecast(lat, lon, language: language);
  final alerts = await fetchSevereAlerts(lat, lon, language: language);
  return WeatherPayload(current, minute, hourly, daily, alerts);
}

class WeatherPayload {
  final CurrentConditions? currentConditions;
  final MinuteForecast? minuteForecast;
  final HourlyForecast? hourlyForecast;
  final DailyForecast? dailyForecast;
  final List<SevereAlert> severeAlerts;
  WeatherPayload(
    this.currentConditions, this.minuteForecast, this.hourlyForecast,
    this.dailyForecast, this.severeAlerts,
  );
  List<AgentInsight> get vehicleCareInsights =>
      _weatherInsightsFrom(currentConditions, minuteForecast, hourlyForecast,
          dailyForecast, severeAlerts, DateTime.now().toUtc());
}

// --- Private fetch methods ---

Future<CurrentConditions?> fetchCurrentConditions(
    double lat, double lon, {String language = 'en'}) async {
  final box = Hive.box('weather_cache');
  final bucket = _bucketCoordinate(lat, lon);
  final key = '$bucket:current';
  final cached = box.get(key);
  if (cached != null) {
    final entry = CurrentConditionsCacheEntry.fromJson(
        Map<String, dynamic>.from(cached));
    if (entry.isValid(30)) return entry.toModel();
  }
  final result = await _fetchAndParseCurrentConditions(lat, lon, language: language);
  final entry = CurrentConditionsCacheEntry.fromModel(result);
  box.put(key, entry.toJson());
  return result;
}

Future<CurrentConditions> _fetchAndParseCurrentConditions(
    double lat, double lon, {String language = 'en'}) async {
  final hasKey = await _hasUsableKey();
  final key = hasKey ? await _loadAzureKey() : '';
  final uri = Uri(
    scheme: 'https', host: 'atlas.microsoft.com',
    path: '/weather/currentConditions/json',
    queryParameters: {
      'api-version': '2026-01-01',
      'query': '$lat,$lon',
      'language': language,
      'subscription-key': key,
    },
  );
  try {
    final resp = await http.get(uri, headers: {'Accept': 'application/json'});
    if (resp.statusCode == 200) return CurrentConditions.fromJson(jsonDecode(resp.body));
  } catch (e) {
    debugPrint('Azure current error: $e');
  }
  final omResp = await _fetch(
    azureUri: uri,
    openMeteoParams: <String, dynamic>{
      'latitude': lat,
      'longitude': lon,
      'current': 'temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_gusts_10m',
      'hourly': 'precipitation_probability,visibility',
      'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max',
      'timezone': 'auto',
    },
  );
  if (omResp.statusCode == 200) return _parseCurrentConditionsFromOpenMeteo(jsonDecode(omResp.body));
  throw Exception('No weather data available');
}

Future<MinuteForecast?> fetchMinuteForecast(
    double lat, double lon, {String language = 'en'}) async {
  final box = Hive.box('weather_cache');
  final bucket = _bucketCoordinate(lat, lon);
  final key = '$bucket:minute';
  final cached = box.get(key);
  if (cached != null) return MinuteForecast.fromJson(jsonDecode(cached as String));
  final hasKey = await _hasUsableKey();
  final key2 = hasKey ? await _loadAzureKey() : '';
  final uri = Uri(
    scheme: 'https', host: 'atlas.microsoft.com',
    path: '/weather/forecast/minute/json',
    queryParameters: {
      'api-version': '2026-01-01',
      'query': '$lat,$lon',
      'interval': '5',
      'language': language,
      'subscription-key': key2,
    },
  );
  try {
    final resp = await http.get(uri, headers: {'Accept': 'application/json'});
    if (resp.statusCode == 200) {
      final f = MinuteForecast.fromJson(jsonDecode(resp.body));
      box.put(key, jsonEncode(f.toJson()));
      return f;
    }
  } catch (e) {
    debugPrint('Azure minute error: $e');
  }
  return null;
}

Future<HourlyForecast?> fetchHourlyForecast(
    double lat, double lon, {String language = 'en'}) async {
  final box = Hive.box('weather_cache');
  final bucket = _bucketCoordinate(lat, lon);
  final key = '$bucket:hourly';
  final cached = box.get(key);
  if (cached != null) return HourlyForecast.fromJson(jsonDecode(cached as String));
  final hasKey = await _hasUsableKey();
  final key2 = hasKey ? await _loadAzureKey() : '';
  final uri = Uri(
    scheme: 'https', host: 'atlas.microsoft.com',
    path: '/weather/forecast/hourly/json',
    queryParameters: {
      'api-version': '2026-01-01',
      'query': '$lat,$lon',
      'duration': '24',
      'language': language,
      'subscription-key': key2,
    },
  );
  try {
    final resp = await http.get(uri, headers: {'Accept': 'application/json'});
    if (resp.statusCode == 200) {
      final f = HourlyForecast.fromJson(jsonDecode(resp.body));
      box.put(key, jsonEncode(f.toJson()));
      return f;
    }
  } catch (e) {
    debugPrint('Azure hourly error: $e');
  }
  return null;
}

Future<DailyForecast?> fetchDailyForecast(
    double lat, double lon, {String language = 'en'}) async {
  final box = Hive.box('weather_cache');
  final bucket = _bucketCoordinate(lat, lon);
  final key = '$bucket:daily';
  final cached = box.get(key);
  if (cached != null) return DailyForecast.fromJson(jsonDecode(cached as String));
  final hasKey = await _hasUsableKey();
  final key2 = hasKey ? await _loadAzureKey() : '';
  final uri = Uri(
    scheme: 'https', host: 'atlas.microsoft.com',
    path: '/weather/forecast/daily/json',
    queryParameters: {
      'api-version': '2026-01-01',
      'query': '$lat,$lon',
      'duration': '5',
      'language': language,
      'subscription-key': key2,
    },
  );
  try {
    final resp = await http.get(uri, headers: {'Accept': 'application/json'});
    if (resp.statusCode == 200) {
      final f = DailyForecast.fromJson(jsonDecode(resp.body));
      box.put(key, jsonEncode(f.toJson()));
      return f;
    }
  } catch (e) {
    debugPrint('Azure daily error: $e');
  }
  return null;
}

Future<List<SevereAlert>> fetchSevereAlerts(
    double lat, double lon, {String language = 'en'}) async {
  final box = Hive.box('weather_cache');
  final bucket = _bucketCoordinate(lat, lon);
  final key = '$bucket:alerts';
  final cached = box.get(key);
  if (cached != null) {
    final m = jsonDecode(cached as String);
    return (m['alerts'] as List<dynamic>)
        .map((e) => SevereAlert.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
  final hasKey = await _hasUsableKey();
  final key2 = hasKey ? await _loadAzureKey() : '';
  final uri = Uri(
    scheme: 'https', host: 'atlas.microsoft.com',
    path: '/weather/severe/alerts/json',
    queryParameters: {
      'api-version': '2026-01-01',
      'query': '$lat,$lon',
      'language': language,
      'subscription-key': key2,
    },
  );
  try {
    final resp = await http.get(uri, headers: {'Accept': 'application/json'});
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body);
      final list = (data['results'] as List<dynamic>?)
          ?.map((e) => SevereAlert.fromJson(e)).toList() ?? [];
      box.put(key, jsonEncode({'alerts': list.map((e) => e.toJson()).toList()}));
      return list;
    }
  } catch (e) {
    debugPrint('Azure alerts error: $e');
  }
  return [];
}

// --- Vehicle care insights ---

List<AgentInsight> _weatherInsightsFrom(
    CurrentConditions? current, MinuteForecast? minute,
    HourlyForecast? hourly, DailyForecast? daily,
    List<SevereAlert>? alerts, DateTime now) {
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
            params: {'temperatureC': p.temperature, 'hourLabel': '$h'}, action: AgentInsightAction.openLocation,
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
            params: {'temperatureC': p.temperature, 'hourLabel': '$h'}, action: AgentInsightAction.openLocation,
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

int _sortValue(AgentInsight insight) {
  final int severity = switch (insight.severity) {
    AgentInsightSeverity.warning => 0,
    AgentInsightSeverity.suggestion => 1,
    AgentInsightSeverity.info => 2,
  };
  return severity;
}