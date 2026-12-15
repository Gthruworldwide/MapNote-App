import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:routenote/src/data/models/live_area_state.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/features/automotion/automotion_screen.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/area_resolver_service.dart';
import 'package:routenote/src/services/live_area_tracker.dart';
import 'package:routenote/src/services/weather_service.dart';
import 'package:geocoding/geocoding.dart' as geo;

Place _place({required String id, required String name, required double lat, required double lon}) {
  return Place(
    id: id,
    name: name,
    notes: '',
    latitude: lat,
    longitude: lon,
    timestamp: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  group('LiveAreaTracker', () {
    late Directory tempDir;
    late Box<dynamic> box;
    late LiveAreaTracker tracker;
    int resolveCalls = 0;
    DateTime now = DateTime.utc(2026, 12, 15, 12, 0);

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('live_area_test');
      Hive.init(tempDir.path);
      box = await Hive.openBox<dynamic>('live_area_state_test');
      resolveCalls = 0;
      now = DateTime.utc(2026, 12, 15, 12, 0);
      tracker = LiveAreaTracker(
        box: box,
        areaResolver: AreaResolverService(
          cacheBox: null,
          geocode: (lat, lon) async {
            resolveCalls++;
            return <geo.Placemark>[];
          },
        ),
        now: () => now,
      );
    });

    tearDown(() async {
      await tracker.dispose();
      await box.close();
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('throttles resolve under 150m and preserves arrivedAt in same area', () async {
      final List<Place> places = <Place>[_place(id: 'home', name: 'Home', lat: 30.0, lon: 31.0)];

      final LiveAreaState? first = await tracker.handlePosition(
        latitude: 30.0,
        longitude: 31.0,
        places: places,
      );
      expect(first, isNotNull);
      expect(first!.savedPlaceId, 'home');
      expect(first.arrivedAt, DateTime.utc(2026, 12, 15, 12, 0));

      now = DateTime.utc(2026, 12, 15, 12, 30);
      final LiveAreaState? second = await tracker.handlePosition(
        latitude: 30.0001,
        longitude: 31.0001,
        places: places,
      );
      expect(second, isNotNull);
      expect(second!.arrivedAt, DateTime.utc(2026, 12, 15, 12, 0));
      expect(second.savedPlaceId, 'home');
      expect(resolveCalls, 0);
    });

    test('resets arrivedAt when area changes and persists across restart', () async {
      final List<Place> places = <Place>[_place(id: 'home', name: 'Home', lat: 30.0, lon: 31.0)];

      await tracker.handlePosition(latitude: 30.0, longitude: 31.0, places: places);
      final DateTime firstArrived = tracker.state!.arrivedAt;
      expect(firstArrived, DateTime.utc(2026, 12, 15, 12, 0));

      now = DateTime.utc(2026, 12, 15, 12, 45);
      await tracker.handlePosition(latitude: 30.01, longitude: 31.01, places: places);
      final LiveAreaState? changed = tracker.state;
      expect(changed, isNotNull);
      expect(changed!.savedPlaceId, isNull);
      expect(changed.arrivedAt, DateTime.utc(2026, 12, 15, 12, 45));
      expect(changed.arrivedAt, isNot(firstArrived));

      final LiveAreaTracker restarted = LiveAreaTracker(
        box: box,
        areaResolver: AreaResolverService(cacheBox: null, geocode: (lat, lon) async => <geo.Placemark>[]),
      );
      expect(restarted.state, isNotNull);
      expect(restarted.state!.areaName, changed.areaName);
      expect(restarted.state!.arrivedAt, changed.arrivedAt);
      await restarted.dispose();
    });
  });

  testWidgets('LiveCurrentAreaCard shows area, stay duration, weather and action', (WidgetTester tester) async {
    final LiveAreaState state = LiveAreaState(
      areaName: '6th of October',
      emoji: '📍',
      arrivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 35)),
      latitude: 30.0,
      longitude: 31.0,
      lastUpdatedAt: DateTime.now().toUtc(),
    );
    const WeatherPayload payload = WeatherPayload(
      CurrentConditions(
        phrase: 'Clear sky',
        temperature: 18,
        realFeel: 18,
        visibility: 10,
        windSpeed: 5,
        windGust: 8,
        hasPrecipitation: false,
      ),
      null,
      null,
      null,
      <SevereAlert>[],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        liveAreaTrackerProvider.overrideWith((ref) async => throw UnimplementedError()),
        weatherPayloadProvider.overrideWith((ref, args) async => payload),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: LiveCurrentAreaCard(state: state)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('6th of October'), findsOneWidget);
    expect(find.textContaining('18°'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
    expect(find.textContaining('Save this place'), findsOneWidget);
  });
}
