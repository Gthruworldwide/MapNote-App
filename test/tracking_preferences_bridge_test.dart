import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/src/core/config/app_config.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/foreground_tracking_service.dart';

/// Verifies that Dart's persisted tracking toggles reach the Android native
/// SharedPreferences mirror used by the boot and provider-change receivers.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel(
    ForegroundTrackingService.channelName,
  );
  final List<MethodCall> calls = <MethodCall>[];

  late Directory tempDir;
  late Box<dynamic> placesBox;
  late Box<dynamic> settingsBox;
  late HiveDatabase database;

  setUp(() async {
    calls.clear();
    tempDir = await Directory.systemTemp.createTemp('routenote_tracking_prefs_');
    Hive.init(tempDir.path);
    placesBox = await Hive.openBox<dynamic>('test_places');
    settingsBox = await Hive.openBox<dynamic>('test_settings');
    database = HiveDatabase(placesBox: placesBox, settingsBox: settingsBox);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'syncTrackingPreferences') calls.add(call);
      return null;
    });
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await placesBox.close();
    await settingsBox.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer makeContainer() {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        editionCapabilitiesProvider.overrideWithValue(
          const EditionCapabilities(AppEdition.automotion),
        ),
        hiveDatabaseProvider.overrideWithValue(database),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('toggling GPS and AutoMotion mirrors both native preferences', () async {
    final ProviderContainer container = makeContainer();

    await container.read(gpsTrackingEnabledProvider.notifier).setEnabled(true);
    await Future<void>.delayed(Duration.zero);

    expect(calls, isNotEmpty);
    expect(calls.last.arguments, <String, Object>{
      'gpsTrackingEnabled': true,
      'autoMotionEnabled': true,
    });
    expect(settingsBox.get('gps_tracking_enabled'), isTrue);

    await container.read(autoMotionEnabledProvider.notifier).setEnabled(false);
    await Future<void>.delayed(Duration.zero);

    expect(calls.last.arguments, <String, Object>{
      'gpsTrackingEnabled': true,
      'autoMotionEnabled': false,
    });
    expect(settingsBox.get('enable_auto_motion'), isFalse);
  });

  test('disabling both toggles mirrors disabled tracking', () async {
    final ProviderContainer container = makeContainer();

    await container.read(autoMotionEnabledProvider.notifier).setEnabled(false);
    await container.read(gpsTrackingEnabledProvider.notifier).setEnabled(false);
    await Future<void>.delayed(Duration.zero);

    expect(calls.last.arguments, <String, Object>{
      'gpsTrackingEnabled': false,
      'autoMotionEnabled': false,
    });
  });
}
