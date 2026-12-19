import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:routenote/src/core/navigation/startup_routing.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/local/settings_repository.dart';
import 'package:routenote/src/data/remote/auth_service.dart';
import 'package:routenote/src/providers/app_providers.dart';

/// Keeps `AppLogger` writes inside the test temp directory.
class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

/// Auth stand-in that behaves like a device with no connectivity: the silent
/// restore throws instead of returning an account.
class _OfflineAuthService implements AuthService {
  int silentCalls = 0;
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  bool get isSignedIn => _user != null;

  @override
  Future<void> initialize() async {}

  @override
  Future<AuthUser?> signInSilently() async {
    silentCalls++;
    throw const SocketException('Failed host lookup (offline)');
  }

  @override
  Future<AuthUser> signIn() {
    throw UnimplementedError('signIn is not used in routing tests');
  }

  @override
  Future<void> signOut() async {
    _user = null;
  }

  @override
  Future<Map<String, String>?> authorizationHeaders({
    bool prompt = false,
  }) async {
    return null;
  }
}

void main() {
  group('startup routing', () {
    test('a remembered session opens the cockpit even when offline', () {
      // Offline is implicit: the resolver takes no network input at all.
      expect(
        resolveStartupDestination(
          hasPersistedSession: true,
          firstLaunch: false,
          automotionAvailable: true,
        ),
        StartupDestination.cockpit,
      );
    });

    test('a remembered session lands on home for the Work edition', () {
      expect(
        resolveStartupDestination(
          hasPersistedSession: true,
          firstLaunch: false,
          automotionAvailable: false,
        ),
        StartupDestination.home,
      );
    });

    test('a remembered session beats a stale first-launch flag', () {
      // A reset could leave first_launch true; the session must still win so
      // the user is not asked to sign in twice.
      expect(
        resolveStartupDestination(
          hasPersistedSession: true,
          firstLaunch: true,
          automotionAvailable: true,
        ),
        StartupDestination.cockpit,
      );
    });

    test('without a session the gate is shown after a reset', () {
      expect(
        resolveStartupDestination(
          hasPersistedSession: false,
          firstLaunch: true,
          automotionAvailable: true,
        ),
        StartupDestination.welcome,
      );
    });

    test('without a session and no reset the app opens home', () {
      expect(
        resolveStartupDestination(
          hasPersistedSession: false,
          firstLaunch: false,
          automotionAvailable: true,
        ),
        StartupDestination.home,
      );
    });
  });

  group('persisted session', () {
    late Directory tempDir;
    late Box<dynamic> placesBox;
    late Box<dynamic> settingsBox;
    late HiveDatabase database;

    setUp(() async {
      AuthNotifier.resetRestoreGuard();
      tempDir = await Directory.systemTemp.createTemp('session_routing_test_');
      PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
      Hive.init(tempDir.path);
      placesBox = await Hive.openBox<dynamic>('test_places');
      settingsBox = await Hive.openBox<dynamic>('test_settings');
      database = HiveDatabase(placesBox: placesBox, settingsBox: settingsBox);
    });

    tearDown(() async {
      await placesBox.close();
      await settingsBox.close();
      await tempDir.delete(recursive: true);
    });

    Future<void> seedRememberedSession() async {
      await settingsBox.put('is_logged_in', true);
      await settingsBox.put('auth_user', <String, dynamic>{
        'id': 'user-1',
        'email': 'remembered@example.com',
        'displayName': 'Remembered User',
      });
    }

    ProviderContainer containerWith(AuthService auth) {
      final ProviderContainer container = ProviderContainer(
        overrides: [
          hiveDatabaseProvider.overrideWithValue(database),
          authServiceProvider.overrideWithValue(auth),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('the cached Hive profile alone counts as a session', () async {
      await seedRememberedSession();
      final ProviderContainer container = containerWith(_OfflineAuthService());

      // No network, no Supabase, no auth provider: the local cache decides.
      expect(container.read(persistedSessionProvider), isTrue);
    });

    test(
      'an explicit sign-out clears the remembered session and reopens the gate',
      () async {
        await seedRememberedSession();
        final ProviderContainer container = containerWith(_OfflineAuthService());

        expect(container.read(persistedSessionProvider), isTrue);

        await container.read(authProvider.notifier).signOut();

        final SettingsRepository settings = SettingsRepository(settingsBox);
        expect(settings.isLoggedIn, isFalse);
        expect(settings.authUser, isNull);
        expect(settings.firstLaunch, isTrue);
        expect(container.read(persistedSessionProvider), isFalse);
      },
    );

    test('a failed silent refresh never clears the remembered session', () async {
      await seedRememberedSession();
      final _OfflineAuthService auth = _OfflineAuthService();
      final ProviderContainer container = containerWith(auth);

      expect(container.read(persistedSessionProvider), isTrue);

      // A launch reads the auth state, which kicks off the silent restore; the
      // offline failure must keep both the cached user and the routing flag.
      expect(
        container.read(authProvider).value?.email,
        'remembered@example.com',
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(auth.silentCalls, greaterThanOrEqualTo(1));
      expect(
        container.read(authProvider).value?.email,
        'remembered@example.com',
      );
      expect(container.read(persistedSessionProvider), isTrue);
      expect(SettingsRepository(settingsBox).isLoggedIn, isTrue);
    });
  });
}
