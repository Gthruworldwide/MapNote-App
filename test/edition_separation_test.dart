import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/app.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/config/app_config.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/remote/auth_service.dart';
import 'package:routenote/src/features/automotion/automotion_screen.dart';
import 'package:routenote/src/features/automotion/route_history_screen.dart';
import 'package:routenote/src/features/home/widgets/auto_motion_card.dart';
import 'package:routenote/src/features/settings/location_settings_screen.dart';
import 'package:routenote/src/features/settings/preferences_settings_screen.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/app_health_logger.dart';

String _read(String path) => File(path).readAsStringSync();

class _FakeAuthService implements AuthService {
  @override
  AuthUser? get currentUser => null;
  @override
  bool get isSignedIn => false;
  @override
  Future<void> initialize() async {}
  @override
  Future<AuthUser?> signInSilently() async => null;
  @override
  Future<AuthUser> signIn() => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<Map<String, String>?> authorizationHeaders({
    bool prompt = false,
  }) async =>
      null;
}

void main() {
  group('Android single-edition build', () {
    const String gradlePath = 'android/app/build.gradle.kts';
    const String mainManifest = 'android/app/src/main/AndroidManifest.xml';

    test('no product flavour is declared, so plain Flutter commands build', () {
      final String gradle = _read(gradlePath);
      expect(gradle, isNot(contains('flavorDimensions')));
      expect(gradle, isNot(contains('productFlavors')));
      expect(
        gradle,
        isNot(contains('versionNameSuffix')),
        reason: 'a single build has no flavour to suffix the version name with',
      );
      expect(
        gradle,
        isNot(contains('applicationIdSuffix')),
        reason: 'a single build must keep one application id',
      );
    });

    test('the application id is unchanged so updates keep on-device data', () {
      final String gradle = _read(gradlePath);
      expect(gradle, contains('applicationId = "com.routenote.routenote"'));
    });

    test('the main source set declares every vehicle capability', () {
      // There is no flavour manifest left to strip or re-add these nodes: the
      // permissions and the automotive tracking service live in `src/main` and
      // ship in the single APK.
      final String main = _read(mainManifest);
      for (final String permission in <String>[
        'android.permission.ACCESS_BACKGROUND_LOCATION',
        'android.permission.ACTIVITY_RECOGNITION',
        'android.permission.FOREGROUND_SERVICE',
        'android.permission.FOREGROUND_SERVICE_LOCATION',
      ]) {
        expect(main, contains(permission));
      }
      expect(main, contains('android:name=".LocationTrackingService"'));
    });

    test('the AutoMotion edition define still parses and fails closed', () {
      expect(AppConfig.parseEdition('automotion'), AppEdition.automotion);
      expect(AppConfig.parseEdition('work'), AppEdition.work);
      expect(
        AppConfig.parseEdition('unknown'),
        AppEdition.work,
        reason: 'an unknown build string must never grant AutoMotion privileges',
      );
    });
  });

  group('work edition hides AutoMotion UI and metrics', () {
    late Directory tempDir;
    late Box<dynamic> placesBox;
    late Box<dynamic> settingsBox;
    late HiveDatabase database;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('edition_ui_');
      Hive.init(tempDir.path);
      placesBox = await Hive.openBox<dynamic>('edition_ui_places');
      settingsBox = await Hive.openBox<dynamic>('edition_ui_settings');
      database = HiveDatabase(placesBox: placesBox, settingsBox: settingsBox);
    });

    tearDown(() async {
      await placesBox.close();
      await settingsBox.close();
      await tempDir.delete(recursive: true);
    });

    List<Override> baseOverrides() => <Override>[
          hiveDatabaseProvider.overrideWithValue(database),
          authServiceProvider.overrideWithValue(_FakeAuthService()),
          appHealthLoggerProvider.overrideWithValue(AppHealthLogger(null)),
          // This group deliberately exercises the work edition. The host test
          // VM already derives `work`, but pin it so the gate under test can
          // never depend on the machine's platform.
          editionCapabilitiesProvider.overrideWithValue(
            const EditionCapabilities(AppEdition.work),
          ),
          appEditionProvider.overrideWithValue(AppEdition.work),
        ];

    Future<void> pumpScreen(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(900, 1900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: baseOverrides(),
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: child,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('location settings show no tracking section', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, const LocationSettingsScreen());

      // The AutoMotion section (and its toggles/report) is gone in work.
      expect(find.text('AutoMotion'), findsNothing);
      expect(find.text('Enable Smart AutoMotion'), findsNothing);
      expect(find.text('Distance today'), findsNothing);
    });

    testWidgets('the AutoMotion dashboard is replaced by an edition notice', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, const AutoMotionScreen());

      // Tests run in the default (English) locale.
      expect(
        find.text('This feature is not available in this edition.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.file_download_outlined), findsNothing);
    });

    testWidgets('route history is replaced by an edition notice', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, const RouteHistoryScreen());

      expect(
        find.text('This feature is not available in this edition.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.calendar_month_outlined), findsNothing);
    });

    testWidgets('preferences hide the motion-data export entry', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, const PreferencesSettingsScreen());

      expect(find.text('Export motion data'), findsNothing);
      expect(find.byIcon(Icons.file_download_outlined), findsNothing);
    });

    testWidgets('the Home screen renders no AutoMotion status card', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: baseOverrides(),
          child: const MapNoteApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AutoMotionCard), findsNothing);
    });
  });
}
