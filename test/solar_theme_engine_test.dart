import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/core/theme/solar_theme_engine.dart';

const double _cairoLat = 30.0444;
const double _cairoLon = 31.2357;

void main() {
  group('SolarThemeEngine — solar elevation', () {
    test('Cairo summer noon is high in the sky', () {
      final double elevation = SolarThemeEngine.solarElevationDegrees(
        dateTime: DateTime.utc(2026, 6, 21, 10),
        latitude: _cairoLat,
        longitude: _cairoLon,
      );
      expect(elevation, greaterThan(70));
    });

    test('Cairo midnight is well below the horizon', () {
      final double elevation = SolarThemeEngine.solarElevationDegrees(
        dateTime: DateTime.utc(2026, 6, 21, 0),
        latitude: _cairoLat,
        longitude: _cairoLon,
      );
      expect(elevation, lessThan(-0.83));
    });

    test('local and UTC representations of the same instant agree', () {
      final DateTime utc = DateTime.utc(2026, 3, 20, 9);
      final double a = SolarThemeEngine.solarElevationDegrees(
        dateTime: utc,
        latitude: _cairoLat,
        longitude: _cairoLon,
      );
      final double b = SolarThemeEngine.solarElevationDegrees(
        dateTime: utc.toLocal(),
        latitude: _cairoLat,
        longitude: _cairoLon,
      );
      expect(a, closeTo(b, 1e-9));
    });
  });

  group('SolarThemeEngine.evaluate — automatic mode', () {
    test('noon selects Daylight Alabaster', () {
      final SolarThemeState state = SolarThemeEngine.evaluate(
        dateTime: DateTime.utc(2026, 6, 21, 10),
        latitude: _cairoLat,
        longitude: _cairoLon,
      );
      expect(state.solarElevationDegrees, greaterThan(0));
      expect(state.mode, SolarThemeMode.daylight);
      expect(state.isDaylight, isTrue);
      expect(state.isNight, isFalse);
      expect(state.tunnelOverride, isFalse);

      final ThemeData palette = AppTheme.forMode(state.mode);
      expect(palette.scaffoldBackgroundColor, const Color(0xFFF4F6F8));
    });

    test('midnight selects Night BMW Amber with the amber accent', () {
      final SolarThemeState state = SolarThemeEngine.evaluate(
        dateTime: DateTime.utc(2026, 6, 21, 0),
        latitude: _cairoLat,
        longitude: _cairoLon,
      );
      expect(
        state.solarElevationDegrees,
        lessThan(SolarThemeEngine.daylightThresholdDegrees),
      );
      expect(state.mode, SolarThemeMode.nightAmber);
      expect(state.isNight, isTrue);
      expect(state.isDaylight, isFalse);
      expect(state.tunnelOverride, isFalse);

      final ThemeData palette = AppTheme.forMode(state.mode);
      expect(palette.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(palette.colorScheme.primary, const Color(0xFFFF6A00));
    });

    test('tunnel blackout overrides daytime while driving above 40 km/h', () {
      final SolarThemeState state = SolarThemeEngine.evaluate(
        dateTime: DateTime.utc(2026, 6, 21, 10),
        latitude: _cairoLat,
        longitude: _cairoLon,
        currentSpeedKmh: 55,
        tunnelBlackout: true,
      );
      expect(state.solarElevationDegrees, greaterThan(0));
      expect(state.mode, SolarThemeMode.nightAmber);
      expect(state.tunnelOverride, isTrue);
    });

    test('tunnel blackout does not trigger at or below the 40 km/h threshold', () {
      final SolarThemeState state = SolarThemeEngine.evaluate(
        dateTime: DateTime.utc(2026, 6, 21, 10),
        latitude: _cairoLat,
        longitude: _cairoLon,
        currentSpeedKmh: SolarThemeEngine.tunnelSpeedThresholdKmh,
        tunnelBlackout: true,
      );
      expect(state.mode, SolarThemeMode.daylight);
      expect(state.tunnelOverride, isFalse);
    });

    test('tunnel flag during solar night is not reported as an override', () {
      final SolarThemeState state = SolarThemeEngine.evaluate(
        dateTime: DateTime.utc(2026, 6, 21, 0),
        latitude: _cairoLat,
        longitude: _cairoLon,
        currentSpeedKmh: 55,
        tunnelBlackout: true,
      );
      expect(state.mode, SolarThemeMode.nightAmber);
      expect(state.tunnelOverride, isFalse);
    });

    test('daylight threshold is the civil -0.83 degree boundary', () {
      expect(SolarThemeEngine.daylightThresholdDegrees, -0.83);
      expect(SolarThemeEngine.tunnelSpeedThresholdKmh, 40);
    });
  });
}
