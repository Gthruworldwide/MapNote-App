import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_config.dart';
import '../core/security/session_guard.dart';
import '../data/local/hive_database.dart';
import '../data/local/settings_repository.dart';
import '../features/saved_places/data/datasources/flutter_secure_secret_store.dart';
import '../features/saved_places/presentation/providers/saved_places_providers.dart';
import '../providers/app_providers.dart';

class GlobalDataResetResult {
  const GlobalDataResetResult({required this.errors});

  final List<String> errors;

  bool get isSuccess => errors.isEmpty;
}

class GlobalDataResetService {
  const GlobalDataResetService();

  Future<GlobalDataResetResult> resetAllData(
    ProviderContainer container,
  ) async {
    final List<String> errors = <String>[];

    final HiveDatabase database = container.read(hiveDatabaseProvider);
    final settings = container.read(settingsRepositoryProvider);
    final authService = container.read(authServiceProvider);
    final driveService = container.read(driveServiceProvider);
    final foreground = container.read(foregroundTrackingServiceProvider);
    final gpsTracker = container.read(gpsTrackerProvider);
    final autoMotionTracker = container.read(autoMotionServiceProvider);
    final sessionGuard = container.read(sessionGuardProvider);
    final vaultRepo = container.read(vaultRepositoryProvider);
    final vaultKeyStore = container.read(vaultKeyStoreProvider);
    final vaultPinStore = container.read(vaultPinStoreProvider);
    final adaptiveProfileRepo = container.read(
      adaptiveProfileRepositoryProvider,
    );

    // 1) Supabase wipe (remote account data).
    await _wipeSupabase(errors);

    // 2) Google Drive wipe (all backup files in appDataFolder).
    await _wipeGoogleDrive(
      errors,
      isSignedIn: authService.isSignedIn || authService.currentUser != null,
      deleteAllBackups: driveService.deleteAllBackups,
    );

    // 3) Stop trackers / foreground and lock sensitive local state.
    await _runStep(errors, 'stop_gps', gpsTracker.stop);
    await _runStep(errors, 'stop_auto_motion', autoMotionTracker.stop);
    await _runStep(errors, 'sync_foreground', () async {
      await foreground.syncPreferences(
        gpsTrackingEnabled: false,
        autoMotionEnabled: false,
      );
    });
    await _runStep(errors, 'end_session', () async {
      await sessionGuard.endSession(SessionEndReason.userInitiated);
    });
    await _runStep(errors, 'lock_vault', () async {
      if (vaultRepo.isUnlocked) {
        await vaultRepo.lock();
      }
    });
    await _runStep(errors, 'clear_adaptive_profile', () async {
      await adaptiveProfileRepo.clear();
      await adaptiveProfileRepo.close();
    });
    await _runStep(errors, 'delete_vault_key', vaultKeyStore.deleteKey);
    await _runStep(errors, 'delete_vault_pin', vaultPinStore.delete);
    await _runStep(errors, 'delete_adaptive_profile_key', () async {
      await const FlutterSecureSecretStore()
          .delete('mapnote.adaptive.aesKey');
    });

    // 4) Clear local Hive + SharedPreferences.
    await _wipeLocalData(
      errors,
      database: database,
      settingsRepository: settings,
    );

    // Mark as first launch after clearing local storage.
    await _runStep(errors, 'set_first_launch', () async {
      await settings.setFirstLaunch(true);
      container.read(launchStateProvider.notifier).showWelcome();
    });

    // 5) Sign out (Google + Supabase best-effort inside auth service).
    await _runStep(errors, 'auth_sign_out', () async {
      await authService.signOut();
    });
    await _runStep(errors, 'clear_auth_cache', () async {
      await settings.saveAuthSession(null);
    });

    return GlobalDataResetResult(errors: List<String>.unmodifiable(errors));
  }

  static void invalidateAppProviders(ProviderContainer container) {
    // Invalidate key stateful providers so the app rebuilds from clean storage.
    final List<Object> providers = <Object>[
      launchStateProvider,
      settingsRepositoryProvider,
      authProvider,
      placesProvider,
      syncControllerProvider,
      autoMotionControllerProvider,
      autoMotionEnabledProvider,
      gpsTrackingControllerProvider,
      gpsTrackingEnabledProvider,
      vaultPlacesProvider,
      vaultPinSetProvider,
      sessionGuardProvider,
      adaptiveProfileRepositoryProvider,
      smartInsightsEnabledProvider,
      cloudAiEnabledProvider,
      cloudGeocodingEnabledProvider,
      preferredNavAppProvider,
      sessionTimeoutProvider,
      lockOnDeviceLockProvider,
      biometricVaultEnabledProvider,
      localeControllerProvider,
      solarThemeProvider,
      fontScaleProvider,
      autoMotionHistoryProvider,
      placeLinkSuggestionsProvider,
      tripStopsProvider,
    ];
    for (final Object provider in providers) {
      try {
        (container as dynamic).invalidate(provider);
      } catch (_) {
        // Best-effort.
      }
    }
  }

  Future<void> _wipeSupabase(List<String> errors) async {
    if (!AppConfig.isSupabaseConfigured) return;
    SupabaseClient? client;
    try {
      client = Supabase.instance.client;
    } catch (e) {
      errors.add('supabase_unavailable:$e');
      return;
    }

    final User? currentUser = client.auth.currentUser;
    if (currentUser == null) return;

    try {
      await client.rpc('wipe_my_data');
      return;
    } catch (e) {
      errors.add('supabase_rpc:$e');
    }

    // Fallback direct deletes (RLS-scoped to the signed-in user).
    final String userId = client.auth.currentUser?.id ?? '';
    if (userId.isEmpty) return;
    for (final String table in const <String>[
      'places',
      'quick_notes',
      'backup_metadata',
      'user_settings',
      'profiles',
    ]) {
      await _runStep(errors, 'supabase_delete_$table', () async {
        await client!.from(table).delete().eq('user_id', userId);
      });
    }
  }

  Future<void> _wipeGoogleDrive(
    List<String> errors, {
    required bool isSignedIn,
    required Future<void> Function() deleteAllBackups,
  }) async {
    if (!isSignedIn) return;
    await _runStep(errors, 'drive_delete_all', deleteAllBackups);
  }

  Future<void> _wipeLocalData(
    List<String> errors, {
    required HiveDatabase database,
    required SettingsRepository settingsRepository,
  }) async {
    // Clear startup boxes in place.
    for (final Box<dynamic> box in <Box<dynamic>>[
      database.placesBox,
      database.settingsBox,
      database.gpsDailyBox,
      database.autoMotionBox,
      database.roadHazardsBox,
      database.roadTilesBox,
      database.pendingHazardReportsBox,
    ]) {
      await _runStep(errors, 'hive_clear_${box.name}', () async {
        if (box.isOpen) {
          await box.clear();
        }
      });
    }

    // Best-effort clear/delete for lazy boxes that may be open.
    for (final String name in const <String>[
      'secure_places',
      'adaptive_profile',
      'weather_cache',
      'area_name_cache',
      'live_area_state',
      'cockpit_quick_notes_box',
      'pending_hazard_reports',
    ]) {
      await _runStep(errors, 'hive_delete_$name', () async {
        if (Hive.isBoxOpen(name)) {
          final Box<dynamic> box = Hive.box<dynamic>(name);
          await box.clear();
          await box.close();
        }
        if (await Hive.boxExists(name)) {
          await Hive.deleteBoxFromDisk(name);
        }
      });
    }

    await _runStep(errors, 'shared_prefs_clear', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    });

    // Keep settings object usable after box clear.
    await _runStep(errors, 'settings_first_launch_after_clear', () async {
      await settingsRepository.setFirstLaunch(true);
    });
  }

  Future<void> _runStep(
    List<String> errors,
    String label,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (e) {
      debugPrint('GlobalDataResetService: $label failed: $e');
      errors.add('$label:$e');
    }
  }
}
