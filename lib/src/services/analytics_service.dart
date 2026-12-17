import 'package:flutter/foundation.dart';

/// Custom event names for MapNote's core user flows.
///
/// Constants (rather than inline string literals) keep a single funnel from
/// silently splitting into two differently-spelled events in the console.
class AnalyticsEvents {
  const AnalyticsEvents._();

  /// AutoMotion driver mode began recording a trip.
  static const String autoMotionTripStarted = 'automotion_trip_started';

  /// AutoMotion driver mode stopped recording a trip.
  static const String autoMotionTripEnded = 'automotion_trip_ended';

  /// The Qibla compass became visible (Dynamic Island slot or full sheet).
  static const String qiblaCompassOpened = 'qibla_compass_opened';

  /// A place was persisted from the add/edit flow.
  static const String placeSaved = 'place_saved';
}

/// The narrow analytics sink used by [AnalyticsService].
abstract interface class AnalyticsEventSink {
  Future<void> logEvent({
    required String name,
    required Map<String, Object> parameters,
  });
}

/// Thin, best-effort analytics facade.
///
/// Firebase Analytics was removed during the Supabase migration. This keeps the
/// same privacy-safe event allowlist and call sites, but defaults to a no-op
/// sink so instrumentation never breaks flows and no PII leaves the device.
class AnalyticsService {
  // ignore: prefer_initializing_formals
  AnalyticsService({AnalyticsEventSink? sink}) : _sink = sink;

  final AnalyticsEventSink? _sink;

  /// Only these four coarse events may ever leave the device.
  static const Set<String> allowedEvents = <String>{
    AnalyticsEvents.autoMotionTripStarted,
    AnalyticsEvents.autoMotionTripEnded,
    AnalyticsEvents.qiblaCompassOpened,
    AnalyticsEvents.placeSaved,
  };

  /// Whether events will actually be delivered.
  bool get isEnabled => _sink != null;

  /// Records one allowlisted, parameter-free event.
  Future<void> logEvent(String name) async {
    if (!allowedEvents.contains(name)) {
      if (kDebugMode) {
        debugPrint('AnalyticsService refused unknown event: $name');
      }
      return;
    }
    final AnalyticsEventSink? sink = _sink;
    if (sink == null) return;
    try {
      await sink.logEvent(
        name: name,
        parameters: const <String, Object>{},
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('AnalyticsService.logEvent($name) failed: $error');
      }
    }
  }
}
