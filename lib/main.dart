import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'src/core/config/app_config.dart';
import 'src/data/local/hive_database.dart';
import 'src/providers/app_providers.dart';
import 'src/services/app_logger.dart';
import 'src/services/background_sync_scheduler.dart';
import 'src/services/crash_reporter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // --- Supabase (cloud backend) ---------------------------------------------
  // Best-effort: MapNote is offline-first, so missing/placeholder config or
  // network issues must never stop the app from launching. Local Hive remains
  // the source of truth.
  if (AppConfig.isSupabaseConfigured) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabaseAnonKey,
        // "Remember Device": Supabase persists the session on disk (default
        // `persistSession: true`) so a cold start can restore it locally,
        // offline included. PKCE is spelled out even though it is the current
        // default, so an SDK upgrade cannot silently change the flow.
        // ignore: avoid_redundant_argument_values
        authOptions: const FlutterAuthClientOptions(
          // ignore: avoid_redundant_argument_values
          authFlowType: AuthFlowType.pkce,
        ),
      );
    } catch (error, stack) {
      debugPrint('Supabase.initialize() failed: $error');
      AppLogger.log(
        category: 'SUPABASE',
        message: 'Supabase.initialize() failed; cloud features disabled',
        error: error,
        stackTrace: stack,
      );
    }
  } else {
    AppLogger.log(
      category: 'SUPABASE',
      message:
          'Supabase not configured (set SUPABASE_URL and SUPABASE_ANON_KEY dart-defines)',
    );
  }

  final CrashReporter crashReporter = const RedactedCrashReporter(
    LogCrashReportSink(),
  );

  // --- Automatic Global Error Handling & App Logging ------------------------
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    AppLogger.log(
      category: 'FLUTTER_FRAMEWORK',
      message: details.exceptionAsString(),
      error: details.exception,
      stackTrace: details.stack,
    );
    crashReporter.recordFlutterFatalError(details);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    AppLogger.log(
      category: 'UNCAUGHT_ASYNC',
      message: error.toString(),
      error: error,
      stackTrace: stack,
    );
    crashReporter.recordError(error, stack, fatal: true);
    return true;
  };

  // --- Offline-first storage -------------------------------------------------
  await Hive.initFlutter();
  // Android ships the AutoMotion edition only, so the sensor-derived boxes are
  // always opened there. Web and desktop stay on the build-defined edition,
  // which defaults to the no-automation Work edition.
  final bool onAndroid = !kIsWeb && Platform.isAndroid;
  final AppEdition platformEdition =
      onAndroid ? AppEdition.automotion : AppConfig.appEdition;
  final bool automotionEnabled = platformEdition == AppEdition.automotion;
  final HiveDatabase database = HiveDatabase(
    placesBox: await Hive.openBox<dynamic>(AppConfig.placesBoxName),
    settingsBox: await Hive.openBox<dynamic>(AppConfig.settingsBoxName),
    gpsDailyBox: automotionEnabled
        ? await Hive.openBox<dynamic>(AppConfig.gpsDailyBoxName)
        : null,
    autoMotionBox: automotionEnabled
        ? await Hive.openBox<dynamic>(AppConfig.autoMotionBoxName)
        : null,
    roadHazardsBox: await Hive.openBox<dynamic>(
      AppConfig.roadHazardsBoxName,
    ),
    roadTilesBox: await Hive.openBox<dynamic>(AppConfig.roadTilesBoxName),
    pendingHazardReportsBox: await Hive.openBox<dynamic>(
      AppConfig.pendingHazardReportsBoxName,
    ),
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
