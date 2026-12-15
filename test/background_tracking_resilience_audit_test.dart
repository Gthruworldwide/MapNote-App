import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pins the Android background-tracking resilience pieces against regressions:
///
/// * boot / package-replaced receiver restarts the tracking service only when
///   the mirrored user preference is on;
/// * `PROVIDERS_CHANGED` starts the service when location comes back on and
///   arms the GPS-off movement reminder when it goes off;
/// * the reminder is rate-limited, localized, and opens
///   `Settings.ACTION_LOCATION_SOURCE_SETTINGS`;
/// * movement detection piggybacks on the single accelerometer registration
///   (no polling, no wakelocks).
void main() {
  const String kotlinDir =
      'android/app/src/main/kotlin/com/routenote/routenote';
  late String manifest;
  late String bootReceiver;
  late String providerReceiver;
  late String service;
  late String starter;
  late String notifier;
  late String monitor;
  late String classifier;
  late String motionChannel;
  late String mainActivity;
  late String preferences;
  late String stringsEn;
  late String stringsAr;

  setUpAll(() {
    manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    bootReceiver = File('$kotlinDir/TrackingBootReceiver.kt').readAsStringSync();
    providerReceiver =
        File('$kotlinDir/LocationProviderChangedReceiver.kt').readAsStringSync();
    service = File('$kotlinDir/ForegroundTrackingService.kt').readAsStringSync();
    starter = File('$kotlinDir/TrackingServiceStarter.kt').readAsStringSync();
    notifier = File('$kotlinDir/LocationOffNotifier.kt').readAsStringSync();
    monitor = File('$kotlinDir/GpsOffMotionMonitor.kt').readAsStringSync();
    classifier =
        File('$kotlinDir/MotionClassifierService.kt').readAsStringSync();
    motionChannel = File('$kotlinDir/MotionSensorChannel.kt').readAsStringSync();
    mainActivity = File('$kotlinDir/MainActivity.kt').readAsStringSync();
    preferences = File('$kotlinDir/TrackingPreferences.kt').readAsStringSync();
    stringsEn = File('android/app/src/main/res/values/strings.xml').readAsStringSync();
    stringsAr =
        File('android/app/src/main/res/values-ar/strings.xml').readAsStringSync();
  });

  group('native background tracking resilience', () {
    test('boot and package-replaced receiver restores tracking when enabled',
        () {
      expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
      expect(manifest, contains('android:name=".TrackingBootReceiver"'));
      expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
      expect(manifest, contains('android.intent.action.MY_PACKAGE_REPLACED'));
      expect(manifest, contains('android.intent.action.QUICKBOOT_POWERON'));
      expect(manifest, contains('android:name=".LocationTrackingService"'));
      expect(manifest, contains('android:foregroundServiceType="location"'));

      expect(bootReceiver, contains('TrackingPreferences.isTrackingEnabled'));
      expect(bootReceiver, contains('TrackingServiceStarter.startIfPermitted'));
      expect(bootReceiver, contains('GpsOffMotionMonitor.sync'));

      // Android 12+ rejects background FGS starts; the helper catches it.
      expect(starter, contains('ContextCompat.startForegroundService'));
      expect(starter, contains('hasForegroundLocationPermission'));
      expect(starter, contains('catch (error: Exception)'));
    });

    test('location provider receiver starts service when GPS turns back on',
        () {
      expect(manifest, contains('android:name=".LocationProviderChangedReceiver"'));
      expect(manifest, contains('android.location.PROVIDERS_CHANGED'));
      expect(
        providerReceiver,
        contains('LocationManager.PROVIDERS_CHANGED_ACTION'),
      );
      expect(providerReceiver, contains('TrackingPreferences.isTrackingEnabled'));
      expect(providerReceiver, contains('LocationUtils.isLocationEnabled'));
      expect(providerReceiver, contains('TrackingServiceStarter.startIfPermitted'));
      expect(providerReceiver, contains('GpsOffMotionMonitor.sync'));
    });

    test('tracking service tracks running state and drives the monitor', () {
      expect(service, contains('var isRunning: Boolean'));
      expect(service, contains('isRunning = true'));
      expect(service, contains('isRunning = false'));
      expect(service, contains('GpsOffMotionMonitor.sync(this)'));
      expect(service, contains('ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION'));
    });

    test('GPS-off reminder opens location settings and is rate-limited', () {
      expect(notifier, contains('Settings.ACTION_LOCATION_SOURCE_SETTINGS'));
      expect(notifier, contains('PendingIntent.FLAG_IMMUTABLE'));
      expect(notifier, contains('MIN_NOTIFICATION_INTERVAL_MS'));
      expect(notifier, contains('TrackingPreferences.isTrackingEnabled'));
      expect(notifier, contains('LocationUtils.isLocationEnabled'));
      expect(notifier, contains('POST_NOTIFICATIONS'));
      expect(notifier, contains('NotificationManager.IMPORTANCE_DEFAULT'));
      expect(notifier, contains('setAutoCancel(true)'));
    });

    test('movement reminder uses one UI-rate accelerometer feed and no wakelock',
        () {
      expect(motionChannel, contains('GpsOffMotionMonitor.observeChannelSample'));
      expect(motionChannel, contains('GpsOffMotionMonitor.onChannelStarted'));
      expect(motionChannel, contains('GpsOffMotionMonitor.onChannelStopped'));
      expect(monitor, contains('MotionClassifierService'));
      expect(monitor, contains('SensorManager.SENSOR_DELAY_UI'));
      expect(monitor, contains('LocationOffNotifier.notifyIfMovementDetected'));
      // No polling, no wakelock, and sampling is gated on GPS being off.
      expect(monitor, isNot(contains('WAKE_LOCK')));
      expect(monitor, isNot(contains('WakeLock')));
      expect(monitor, isNot(contains('Handler.postDelayed')));
      expect(monitor, contains('LocationUtils.isLocationEnabled'));
      expect(classifier, contains('enum class MotionKind'));
      expect(classifier, contains('WALKING'));
      expect(classifier, contains('DRIVING'));
      expect(classifier, contains('sustainedDurationMs'));
      expect(classifier, contains('reportIntervalMs'));
    });

    test('Dart preferences are mirrored through the tracking channel', () {
      expect(mainActivity, contains('syncTrackingPreferences'));
      expect(mainActivity, contains('TrackingPreferences.sync'));
      expect(preferences, contains('gps_tracking_enabled'));
      expect(preferences, contains('enable_auto_motion'));
      expect(preferences, contains('isAutoMotionEnabled'));
      expect(preferences, contains('isTrackingEnabled'));
    });

    test('GPS-off notification strings are localized in English and Arabic', () {
      const List<String> keys = <String>[
        'location_off_notification_title',
        'location_off_notification_text',
        'location_off_notification_channel_name',
        'location_off_notification_channel_description',
      ];
      for (final String key in keys) {
        expect(stringsEn, contains('name="$key"'), reason: 'en missing $key');
        expect(stringsAr, contains('name="$key"'), reason: 'ar missing $key');
      }
    });
  });
}
