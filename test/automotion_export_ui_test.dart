import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/config/app_config.dart';
import 'package:routenote/src/data/local/auto_motion_data_source.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/models/daily_gps_summary.dart';
import 'package:routenote/src/features/automotion/automotion_screen.dart';
import 'package:routenote/src/features/automotion/widgets/auto_motion_export_sheet.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/app_health_logger.dart';
import 'package:routenote/src/services/auto_motion_service.dart';
import 'package:routenote/src/services/location_service.dart';
import 'package:routenote/src/services/auto_motion_export_service.dart';

class _SilentStore extends AutoMotionDataSource {
  _SilentStore(super.box);
  @override
  Future<void> save(DailyGpsSummary summary) async {}
}

class _ScriptedMotion extends AutoMotionService {
  _ScriptedMotion(AutoMotionDataSource store) : super(dailyStore: store);
  @override
  Future<bool> start({
    LocationService? locations,
    Stream<Position>? positions,
  }) async => true;
}

void main() {
  late Directory tempDir;
  late HiveDatabase database;
  late Box<dynamic> placesBox;
  late Box<dynamic> settingsBox;
  late Box<dynamic> motionBox;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('mapnote_export_ui');
    Hive.init(tempDir.path);
    placesBox = await Hive.openBox<dynamic>('places');
    settingsBox = await Hive.openBox<dynamic>('settings');
    motionBox = await Hive.openBox<dynamic>('auto_motion_box');
    database = HiveDatabase(
      placesBox: placesBox,
      settingsBox: settingsBox,
      autoMotionBox: motionBox,
    );
  });

  tearDown(() async {
    await placesBox.close();
    await settingsBox.close();
    await motionBox.close();
    await tempDir.delete(recursive: true);
  });

  testWidgets('export sheet renders CSV/JSON buttons and range picker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // AutoMotion export UI is under test: opt in to the automotion build
          // (the default test build is fail-closed `work`).
          editionCapabilitiesProvider.overrideWithValue(
            const EditionCapabilities(AppEdition.automotion),
          ),
          hiveDatabaseProvider.overrideWithValue(database),
          appHealthLoggerProvider.overrideWithValue(AppHealthLogger(null)),
          autoMotionServiceProvider.overrideWithValue(
            _ScriptedMotion(_SilentStore(motionBox)),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: AutoMotionExportBottomSheet()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Export as CSV'), findsOneWidget);
    expect(find.text('Export as JSON'), findsOneWidget);
    expect(find.text('Select date range'), findsOneWidget);
  });

  testWidgets('AutoMotion screen shows export action icon', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // AutoMotion export UI is under test: opt in to the automotion build
          // (the default test build is fail-closed `work`).
          editionCapabilitiesProvider.overrideWithValue(
            const EditionCapabilities(AppEdition.automotion),
          ),
          hiveDatabaseProvider.overrideWithValue(database),
          appHealthLoggerProvider.overrideWithValue(AppHealthLogger(null)),
          autoMotionServiceProvider.overrideWithValue(
            _ScriptedMotion(_SilentStore(motionBox)),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AutoMotionScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
  });

  testWidgets('exported JSON contains no coordinate keys', (tester) async {
    // Seed a day.
    await tester.runAsync(
      () => motionBox.put(
        DailyGpsSummary.dayKey(DateTime(2026, 5, 5)),
        DailyGpsSummary(
          date: DateTime(2026, 5, 5),
          totalKm: 3,
          maxSpeedKmh: 20,
          walkKm: 1,
          vehicleKm: 2,
        ).toMap(),
      ),
    );

    final store = AutoMotionDataSource(motionBox);
    final service = AutoMotionExportService(store);
    final String json = service.exportJson();
    expect(json.contains('latitude'), isFalse);
    expect(json.contains('longitude'), isFalse);
    expect(json.contains('lat'), isFalse);
    expect(json.contains('lng'), isFalse);
  });

  test(
    'CSV keeps unattributed GPS distance and anchors windows to the selected end date',
    () async {
      final DateTime end = DateTime(2026, 5, 5);
      await motionBox.put(
        DailyGpsSummary.dayKey(end),
        DailyGpsSummary(
          date: end,
          totalKm: 7,
          maxSpeedKmh: 25,
          walkKm: 2,
          vehicleKm: 1,
          walkDurationSeconds: 600,
          vehicleDurationSeconds: 120,
        ).toMap(),
      );

      final service = AutoMotionExportService(AutoMotionDataSource(motionBox));
      final String csv = service.exportCsv(from: DateTime(2026, 5, 1), to: end);

      expect(
        csv,
        contains(
          'date,total_km,max_speed_kmh,walk_km,run_km,vehicle_km,gps_only_km,',
        ),
      );
      expect(
        csv,
        contains('2026-05-05,7.000,25.00,2.000,0.000,1.000,4.000,600,0,120'),
      );
      // The historical window is the anchor: a 7-day block keyed to `to` must
      // include this day even when "today" is months later.
      expect(
        csv,
        contains('period,7,1,3.000,4.000,25.00,2.000,0.000,1.000,600,0,120'),
      );
      expect(
        csv,
        contains('period,30,1,3.000,4.000,25.00,2.000,0.000,1.000,600,0,120'),
      );
    },
  );

  test('JSON export records unattributed GPS distance per day', () async {
    final DateTime end = DateTime(2026, 5, 6);
    await motionBox.put(
      DailyGpsSummary.dayKey(end),
      DailyGpsSummary(
        date: end,
        totalKm: 5,
        vehicleKm: 3,
        vehicleDurationSeconds: 300,
      ).toMap(),
    );

    final service = AutoMotionExportService(AutoMotionDataSource(motionBox));
    final String json = service.exportJson(to: end);
    expect(json, contains('"gps_only_km": 2.0'));
  });
}
