import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'app.dart';
import 'src/core/config/app_config.dart';
import 'src/data/local/hive_database.dart';
import 'src/providers/app_providers.dart';
import 'src/services/app_logger.dart';
import 'src/services/background_sync_scheduler.dart';
import 'src/services/crash_reporter.dart';
import 'src/services/database_seeder.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // --- Firebase (Crashlytics + Analytics) ------------------------------------
  // Best-effort: MapNote is offline-first, so a missing or incomplete
  // google-services.json must never stop the app from launching. Crashlytics is
  // only used once init succeeded.
  bool crashlyticsReady = false;
  try {
    await Firebase.initializeApp();
    crashlyticsReady = true;
  } catch (error, stack) {
    debugPrint('Firebase.initializeApp() failed: $error');
    AppLogger.log(
      category: 'FIREBASE',
      message: 'Firebase.initializeApp() failed; Crashlytics disabled',
      error: error,
      stackTrace: stack,
    );
  }

  final CrashReporter? crashReporter = crashlyticsReady
      ? RedactedCrashReporter(
          FirebaseCrashReportSink(FirebaseCrashlytics.instance),
        )
      : null;

  // --- Automatic Global Error Handling & App Logging ------------------------
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    AppLogger.log(
      category: 'FLUTTER_FRAMEWORK',
      message: details.exceptionAsString(),
      error: details.exception,
      stackTrace: details.stack,
    );
    crashReporter?.recordFlutterFatalError(details);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    AppLogger.log(
      category: 'UNCAUGHT_ASYNC',
      message: error.toString(),
      error: error,
      stackTrace: stack,
    );
    crashReporter?.recordError(error, stack, fatal: true);
    return true;
  };

  // --- Offline-first storage -------------------------------------------------
  await Hive.initFlutter();
  // Determine the edition based on platform at build time.
  //   - Android (this build): always AutoMotion — motion tracking, background
  //     location, and the AutoMotion UI are enabled by default.
  //   - Web and Desktop: default to Work Edition — no automation, no background
  //     location, no AutoMotion UI. The Dart define MAPNOTE_EDITION is set by
  //     the Gradle flavor (android) or left as default (web/desktop).
  final bool isAndroid = !kIsWeb && Platform.isAndroid;
  final AppEdition platformEdition =
      isAndroid ? AppEdition.automotion : AppEdition.work;
  final bool automotionEnabled = platformEdition == AppEdition.automotion;
  final HiveDatabase database = HiveDatabase(
    placesBox: await Hive.openBox<dynamic>(AppConfig.placesBoxName),
    settingsBox: await Hive.openBox<dynamic>(AppConfig.settingsBoxName),
    stationBox: await Hive.openBox<dynamic>('station_data'),
    gpsDailyBox: automotionEnabled
        ? await Hive.openBox<dynamic>(AppConfig.gpsDailyBoxName)
        : null,
    autoMotionBox: automotionEnabled
        ? await Hive.openBox<dynamic>(AppConfig.autoMotionBoxName)
        : null,
  );

  // --- First‑launch seed engine ------------------------------------------------
  // Merges the bundled station catalogue (names, coordinates, managers) into the
  // places box. Idempotent and version-gated: existing places are never
  // overwritten and stations the user deleted are not resurrected.
  await DatabaseSeeder.maybeSeed(
    placesBox: database.placesBox,
    settingsBox: database.settingsBox,
  );

  runApp(
    ProviderScope(
      overrides: [hiveDatabaseProvider.overrideWithValue(database)],
      child: const MapNoteApp(),
    ),
  );

  // --- Background backup (best-effort) ---------------------------------------
  const BackgroundSyncScheduler scheduler = BackgroundSyncScheduler();
  unawaited(
    scheduler.initialize().then((void _) => scheduler.schedulePeriodicBackup()),
  );
}
