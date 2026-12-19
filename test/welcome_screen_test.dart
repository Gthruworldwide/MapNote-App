import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/remote/auth_service.dart';
import 'package:routenote/src/features/automotion/driver_cockpit_screen.dart';
import 'package:routenote/src/features/home/home_screen.dart';
import 'package:routenote/src/features/welcome/welcome_screen.dart';
import 'package:routenote/src/providers/app_providers.dart';

/// Auth service stand-in: never touches the `google_sign_in` platform channel.
class _FakeAuthService implements AuthService {
  _FakeAuthService({this.signInError, this.signInCompleter});

  /// When set, the interactive sign-in throws instead of returning.
  final Object? signInError;

  /// When set, the interactive sign-in stays pending until the test completes
  /// it, which is how the loading indicator is observed without navigating.
  final Completer<AuthUser>? signInCompleter;

  int signInCalls = 0;
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  bool get isSignedIn => _user != null;

  @override
  Future<void> initialize() async {}

  @override
  Future<AuthUser?> signInSilently() async => null;

  @override
  Future<AuthUser> signIn() async {
    signInCalls++;
    final Completer<AuthUser>? completer = signInCompleter;
    if (completer != null) return completer.future;
    final Object? error = signInError;
    if (error != null) throw error;
    const AuthUser user = AuthUser(
      id: 'test-user',
      email: 'test@example.com',
      displayName: 'Test User',
    );
    _user = user;
    return user;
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
  late Directory tempDir;
  late Box<dynamic> placesBox;
  late Box<dynamic> settingsBox;
  late HiveDatabase database;
  late List<String> platformCalls;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('welcome_test_');
    Hive.init(tempDir.path);
    placesBox = await Hive.openBox<dynamic>('test_places');
    settingsBox = await Hive.openBox<dynamic>('test_settings');
    database = HiveDatabase(placesBox: placesBox, settingsBox: settingsBox);
    platformCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      platformCalls.add(call.method);
      return null;
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await placesBox.close();
    await settingsBox.close();
    await tempDir.delete(recursive: true);
  });

  Future<void> pumpWelcome(
    WidgetTester tester, {
    AuthService? auth,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hiveDatabaseProvider.overrideWithValue(database),
          authServiceProvider.overrideWithValue(auth ?? _FakeAuthService()),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: WelcomeScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'shows a single Google sign-in CTA, the exit action and no skip path',
    (WidgetTester tester) async {
      await pumpWelcome(tester);

      expect(find.byKey(const Key('welcomeSignInButton')), findsOneWidget);
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(find.byKey(const Key('welcomeExitButton')), findsOneWidget);
      expect(find.text('Exit App'), findsOneWidget);

      // No skip / guest / get-started bypass.
      expect(find.text('Get Started'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      expect(find.text('Continue as Guest'), findsNothing);

      // Exactly one primary CTA and one secondary action.
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(TextButton), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    'the back gesture exits the app instead of bypassing the gate',
    (WidgetTester tester) async {
      await pumpWelcome(tester);

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(platformCalls, contains('SystemNavigator.pop'));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    'the exit button leaves the app',
    (WidgetTester tester) async {
      await pumpWelcome(tester);

      await tester.tap(find.byKey(const Key('welcomeExitButton')));
      await tester.pump();

      expect(platformCalls, contains('SystemNavigator.pop'));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    'a failed sign-in stays on the gate and shows a friendly message',
    (WidgetTester tester) async {
      final _FakeAuthService auth = _FakeAuthService(
        signInError: const AuthException('canceled: user canceled'),
      );
      await pumpWelcome(tester, auth: auth);

      await tester.tap(find.byKey(const Key('welcomeSignInButton')));
      await tester.pump();
      await tester.pump();

      expect(auth.signInCalls, 1);
      expect(find.byKey(const Key('welcomeAuthError')), findsOneWidget);
      expect(find.text('Sign-in failed. Please try again.'), findsOneWidget);
      // Still on the gate: no bypass happened.
      expect(find.byKey(const Key('welcomeSignInButton')), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    'an offline sign-in failure reports the connection problem',
    (WidgetTester tester) async {
      final _FakeAuthService auth = _FakeAuthService(
        signInError: const SocketException('Failed host lookup'),
      );
      await pumpWelcome(tester, auth: auth);

      await tester.tap(find.byKey(const Key('welcomeSignInButton')));
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('welcomeAuthError')), findsOneWidget);
      expect(
        find.text("You're offline. Check your connection and try again."),
        findsOneWidget,
      );
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    'shows a loading indicator and disables the CTA while authenticating',
    (WidgetTester tester) async {
      final Completer<AuthUser> completer = Completer<AuthUser>();
      final _FakeAuthService auth = _FakeAuthService(
        signInCompleter: completer,
      );
      await pumpWelcome(tester, auth: auth);

      await tester.tap(find.byKey(const Key('welcomeSignInButton')));
      await tester.pump();

      expect(find.byKey(const Key('welcomeSignInProgress')), findsOneWidget);
      final FilledButton button = tester.widget<FilledButton>(
        find.byKey(const Key('welcomeSignInButton')),
      );
      expect(button.onPressed, isNull);
      // The pending future is intentionally left incomplete: the test only
      // covers the in-flight UI, and completing it would navigate away.
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test('post-auth routing opens the cockpit on top of home for AutoMotion', () {
    final List<Widget> screens = WelcomeScreen.postAuthScreens(
      automotion: true,
    );
    expect(screens, hasLength(2));
    expect(screens.first, isA<HomeScreen>());
    expect(screens.last, isA<DriverCockpitScreen>());
  });

  test('post-auth routing stays on home for the Work edition', () {
    final List<Widget> screens = WelcomeScreen.postAuthScreens(
      automotion: false,
    );
    expect(screens, hasLength(1));
    expect(screens.single, isA<HomeScreen>());
  });
}
