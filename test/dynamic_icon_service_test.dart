import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/src/core/theme/solar_theme_engine.dart';
import 'package:routenote/src/services/dynamic_icon_service.dart';

void main() {
  group('DynamicIconService.iconNameFor', () {
    test('daylight mode selects the light alias', () {
      expect(
        DynamicIconService.iconNameFor(SolarThemeMode.daylight),
        DynamicIconService.lightIconName,
      );
    });

    test('night amber mode selects the dark alias', () {
      expect(
        DynamicIconService.iconNameFor(SolarThemeMode.nightAmber),
        DynamicIconService.darkIconName,
      );
    });

    test('isDark mirrors the selected alias', () {
      expect(DynamicIconService.isDark(SolarThemeMode.nightAmber), isTrue);
      expect(DynamicIconService.isDark(SolarThemeMode.daylight), isFalse);
    });

    test('alias names are fully qualified so the plugin can resolve them', () {
      // flutter_dynamic_icon_plus passes these strings straight into
      // ComponentName(context, name) and stores them to compare against
      // ActivityInfo.name (always fully qualified). A short name
      // ('ic_launcher_dark') is not expanded by the system, so
      // setComponentEnabledSetting throws "Component class … does not exist"
      // from inside the plugin's service — an uncatchable native crash.
      const String applicationId = 'com.routenote.routenote';
      expect(
        DynamicIconService.lightIconName,
        '$applicationId.ic_launcher',
      );
      expect(
        DynamicIconService.darkIconName,
        '$applicationId.ic_launcher_dark',
      );
    });

    test('the light name is a prefix of the dark name (compare regress guard)', () {
      // '…ic_launcher' is a prefix of '…ic_launcher_dark', but not a tail, so
      // apply() must compare the whole component name for equality rather than
      // testing a substring or a suffix.
      expect(
        DynamicIconService.darkIconName,
        contains(DynamicIconService.lightIconName),
      );
      expect(
        DynamicIconService.darkIconName
            .endsWith(DynamicIconService.lightIconName),
        isFalse,
      );
      expect(
        DynamicIconService.lightIconName == DynamicIconService.darkIconName,
        isFalse,
      );
    });
  });
}
