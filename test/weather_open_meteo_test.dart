import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/src/services/weather_service.dart';

void main() {
  test('parseCurrentConditionsFromOpenMeteo handles integer numbers safely', () {
    final Map<String, dynamic> payload = <String, dynamic>{
      'latitude': 30.04,
      'longitude': 31.23,
      'current': <String, dynamic>{
        'temperature_2m': 18,
        'apparent_temperature': 19,
        'weather_code': 2,
        'wind_speed_10m': 12,
        'wind_gusts_10m': 20,
      },
      'hourly': <String, dynamic>{
        'time': <String>[
          DateTime.now().toUtc().toIso8601String(),
          DateTime.now().toUtc().add(const Duration(hours: 3)).toIso8601String(),
        ],
        'precipitation_probability': <int>[10, 20],
        'visibility': <int>[10000, 8000],
        'temperature_2m': <int>[18, 19],
        'wind_speed_10m': <int>[12, 13],
        'wind_gusts_10m': <int>[20, 22],
      },
      'daily': <String, dynamic>{
        'time': <String>['2026-12-15'],
        'temperature_2m_max': <int>[30],
        'temperature_2m_min': <int>[18],
        'precipitation_probability_max': <int>[20],
      },
    };

    final CurrentConditions current = parseCurrentConditionsFromOpenMeteo(payload);
    expect(current.temperature, 18.0);
    expect(current.realFeel, 19.0);
    expect(current.windSpeed, 12.0);
    expect(current.windGust, 20.0);
    expect(current.phrase, 'Partly cloudy');
    expect(current.visibility, closeTo(10.0, 0.001));

    final HourlyForecast? hourly = parseHourlyForecastFromOpenMeteo(payload);
    final DailyForecast? daily = parseDailyForecastFromOpenMeteo(payload);
    expect(hourly, isNotNull);
    expect(hourly!.forecasts.first.precipitationProbability, 10);
    expect(daily, isNotNull);
    expect(daily!.forecasts.first.minimumTemperature, 18.0);
    expect(daily.forecasts.first.maximumTemperature, 30.0);

    final WeatherPayload wp = WeatherPayload(current, null, hourly, daily, const <SevereAlert>[]);
    expect(wp.currentConditions?.temperature, 18.0);
  });
}
