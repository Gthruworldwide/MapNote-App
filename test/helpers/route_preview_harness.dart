// Shared fakes for route/automotion widget tests — no network, no platform
// channels. Deterministic and offline.
import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'package:routenote/src/data/local/auto_motion_data_source.dart';
import 'package:routenote/src/data/models/daily_gps_summary.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/auto_motion_service.dart';
import 'package:routenote/src/services/location_service.dart';

/// Builds a [Position] with the required fields for geolocator 14.
Position fix(double lat, double lon, {double speed = 0, DateTime? at}) {
  return Position(
    latitude: lat,
    longitude: lon,
    timestamp: at ?? DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: speed,
    speedAccuracy: 0,
    hasAccuracy: true,
    hasSpeed: true,
  );
}

/// In-memory store: a real Hive write can never complete inside a widget
/// test's FakeAsync zone, so persistence is a no-op here.
class SilentStore extends AutoMotionDataSource {
  SilentStore(super.box);

  @override
  Future<void> save(DailyGpsSummary summary) async {}
}

/// AutoMotion tracker that reports "started" without touching platform
/// channels, so tests control the fixes through [AutoMotionService.recordPosition].
class ScriptedMotion extends AutoMotionService {
  ScriptedMotion(AutoMotionDataSource store) : super(dailyStore: store);

  @override
  Future<bool> start({
    LocationService? locations,
    Stream<Position>? positions,
  }) async =>
      true;
}

/// Keeps milestone names unresolved in widget tests: the real resolver would
/// hit the platform geocoder and schedule retry timers inside FakeAsync.
class QuietNames extends RouteMilestoneNames {
  @override
  Map<String, String?> build() => const <String, String?>{};
}
