import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/config/app_config.dart';
import 'package:routenote/src/data/local/auto_motion_data_source.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/models/daily_gps_summary.dart';
import 'package:routenote/src/features/automotion/automotion_screen.dart';
import 'package:routenote/src/data/models/live_area_state.dart';
import 'package:routenote/src/services/weather_service.dart';
import 'package:routenote/src/features/home/widgets/auto_motion_card.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/app_health_logger.dart';
import 'package:routenote/src/services/auto_motion_service.dart';
import 'package:routenote/src/services/location_service.dart';
import 'package:routenote/src/services/motion_profiler.dart';

import 'helpers/route_preview_harness.dart' show QuietNames;

/// Monotonic timestamps for fixes in widget tests. `DateTime.now()` is frozen
/// inside FakeAsync, and a zero-duration jump is deliberately never credited as
/// distance, so consecutive fixes need distinct instants.
DateTime _fixClock = DateTime.now();

/// Builds a [Position] with the required fields for geolocator 14.
Position _fix(double lat, double lon, {double speed = 0}) {
  final DateTime at = _fixClock;
  _fixClock = at.add(const Duration(minutes: 2));
  return Position(
    latitude: lat,
    longitude: lon,
    timestamp: at,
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

/// In-memory store: a real Hive write can never complete inside a widget test's
/// FakeAsync zone, so persistence is a no-op here and days are seeded directly.
class _SilentStore extends AutoMotionDataSource {
  _SilentStore(super.box);

  @override
  Future<void> save(DailyGpsSummary summary) async {}
}

/// AutoMotion tracker that reports "started" without touching platform
/// channels, so the test controls the fixes through [recordPosition].
class _ScriptedMotion extends AutoMotionService {
  _ScriptedMotion(AutoMotionDataSource store) : super(dailyStore: store);

  @override
  Future<bool> start({
    LocationService? locations,
    Stream<Position>? positions,
  }) async => true;
}

/// Scripted driving-events slate: serves a fixed list instead of listening to
/// the behavior analyzer, and ignores the controller's trip-start reset so the
/// seeded events stay on screen for the rendering assertions.
class _FixedEvents extends DrivingEventsNotifier {
  _FixedEvents(this.events);

  final List<DrivingEvent> events;

  @override
  List<DrivingEvent> build() => List<DrivingEvent>.unmodifiable(events);

  @override
  void clear() {}
}

/// Brings the lazy history card into view. The dashboard is one long
/// `ListView`, so off-screen text cannot be asserted before scrolling.
Future<void> _scrollToHistory(WidgetTester tester) async {
  await tester.drag(find.byType(ListView), const Offset(0, -1600));
  await tester.pump();
}

void main() {
  late Directory tempDir;
  late HiveDatabase database;
  late Box<dynamic> placesBox;
  late Box<dynamic> settingsBox;
  late Box<dynamic> motionBox;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('mapnote_motion_dashboard');
    Hive.init(tempDir.path);
    placesBox = await Hive.openBox<dynamic>('places');
    settingsBox = await Hive.openBox<dynamic>('settings');
    motionBox = await Hive.openBox<dynamic>('auto_motion_box');
    database = HiveDatabase(
      placesBox: placesBox,
      settingsBox: settingsBox,
      autoMotionBox: motionBox,
    );
  });

  tearDown(() async {
    await placesBox.close();
    await settingsBox.close();
    await motionBox.close();
    await tempDir.delete(recursive: true);
  });

  /// Pumps a screen inside a fully-offline provider scope. The AutoMotion
  /// tracker is always scripted so no platform channels are touched, and
  /// [extraOverrides] are appended to the scope for tests that need a fake
  /// provider on top of the standard harness.
  Future<void> pump(
    WidgetTester tester,
    _ScriptedMotion motion, {
    Widget home = const AutoMotionScreen(),
    List<Override> extraOverrides = const <Override>[],
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // AutoMotion dashboard/cards are under test: opt in to the
          // automotion build (the default test build is fail-closed `work`).
          editionCapabilitiesProvider.overrideWithValue(
            const EditionCapabilities(AppEdition.automotion),
          ),
          hiveDatabaseProvider.overrideWithValue(database),
          appHealthLoggerProvider.overrideWithValue(AppHealthLogger(null)),
          autoMotionServiceProvider.overrideWithValue(motion),
          // The route card now mounts a tile map + milestone names: keep both
          // away from the network / platform geocoder in widget tests.
          routeMilestoneNamesProvider.overrideWith(() => QuietNames()),
          ...extraOverrides,
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('driver mode shows the live current speed and today\'s totals', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() => settingsBox.put('enable_auto_motion', true));
    final _ScriptedMotion motion = _ScriptedMotion(_SilentStore(motionBox));

    await pump(tester, motion);
    expect(find.text('Driver mode'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);

    // Two fixes ~1 km apart at 10 m/s ⇒ 36 km/h.
    motion.recordPosition(_fix(0, 0));
    motion.recordPosition(_fix(0.009, 0, speed: 10));
    await tester.pump();
    await tester.pump();

    expect(find.text('36.0'), findsOneWidget); // current speed headline
    expect(find.text('1.00 km'), findsOneWidget); // today's distance
    expect(find.text('36.0 km/h'), findsOneWidget); // today's max speed
  });

  testWidgets('dashboard order is driver mode then live area then driving score with weather', (WidgetTester tester) async {
    await tester.runAsync(() => settingsBox.put('enable_auto_motion', true));
    final _ScriptedMotion motion = _ScriptedMotion(_SilentStore(motionBox));
    final LiveAreaState live = LiveAreaState(
      areaName: 'Cairo',
      emoji: '📍',
      arrivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
      latitude: 30.0,
      longitude: 31.0,
      lastUpdatedAt: DateTime.now().toUtc(),
    );
    const WeatherPayload weather = WeatherPayload(
      CurrentConditions(phrase: 'Clear sky', temperature: 18, realFeel: 18, visibility: 10, windSpeed: 5, windGust: 8, hasPrecipitation: false),
      null,
      null,
      null,
      <SevereAlert>[],
    );

    await pump(tester, motion, extraOverrides: <Override>[
      liveAreaControllerProvider.overrideWithValue(null),
      liveAreaStateProvider.overrideWith((ref) => Stream<LiveAreaState?>.value(live)),
      weatherPayloadProvider.overrideWith((ref, args) async => weather),
    ]);

    expect(find.text('Driver mode'), findsOneWidget);
    expect(find.byType(LiveCurrentAreaCard), findsOneWidget);
    expect(find.textContaining('Cairo'), findsOneWidget);
      expect(find.text('Trip driving score'), findsOneWidget);

    final double driverY = tester.getTopLeft(find.text('Driver mode')).dy;
    final double liveY = tester.getTopLeft(find.byType(LiveCurrentAreaCard)).dy;
    final double scoreY = tester.getTopLeft(find.text('Trip driving score')).dy;
    expect(driverY < liveY, isTrue);
    expect(liveY < scoreY, isTrue);
  });

  testWidgets('trip history lists stored days newest-first', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await motionBox.put(
        DailyGpsSummary.dayKey(DateTime(2026, 1, 2)),
        DailyGpsSummary(
          date: DateTime(2026, 1, 2),
          totalKm: 2,
          maxSpeedKmh: 20,
        ).toMap(),
      );
      await motionBox.put(
        DailyGpsSummary.dayKey(DateTime(2026, 1, 3)),
        DailyGpsSummary(
          date: DateTime(2026, 1, 3),
          totalKm: 3,
          maxSpeedKmh: 30,
        ).toMap(),
      );
      await motionBox.put(
        DailyGpsSummary.dayKey(DateTime(2026, 1, 1)),
        DailyGpsSummary(
          date: DateTime(2026, 1, 1),
          totalKm: 1,
          maxSpeedKmh: 10,
        ).toMap(),
      );
    });

    await pump(tester, _ScriptedMotion(_SilentStore(motionBox)));
    await _scrollToHistory(tester);

    expect(find.text('Trip history'), findsOneWidget);
    expect(find.text('Jan 3, 2026'), findsOneWidget);
    expect(find.text('3.00 km'), findsOneWidget);
    expect(find.text('30.0 km/h'), findsOneWidget);
    expect(find.text('Jan 1, 2026'), findsOneWidget);

    // Newest-first: Jan 3 sits above Jan 2, which sits above Jan 1.
    final double y3 = tester.getTopLeft(find.text('Jan 3, 2026')).dy;
    final double y2 = tester.getTopLeft(find.text('Jan 2, 2026')).dy;
    final double y1 = tester.getTopLeft(find.text('Jan 1, 2026')).dy;
    expect(y3, lessThan(y2));
    expect(y2, lessThan(y1));
  });

  testWidgets('daily story card replaces dry aggregate blocks', (WidgetTester tester) async {
    final DateTime today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    await tester.runAsync(
      () => motionBox.put(
        DailyGpsSummary.dayKey(today),
        DailyGpsSummary(
          date: today,
          totalKm: 7,
          maxSpeedKmh: 25,
          walkKm: 2,
          vehicleKm: 1,
          walkDurationSeconds: 600,
          vehicleDurationSeconds: 120,
        ).toMap(),
      ),
    );

    await pump(tester, _ScriptedMotion(_SilentStore(motionBox)));
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pump();

    expect(find.text('Your day story'), findsOneWidget);
    // The story card renders a conversational summary (distance/steps/smoothness).
    expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
  });

  testWidgets('the history refreshes when the tracker records a fix', (
    WidgetTester tester,
  ) async {
    final _ScriptedMotion motion = _ScriptedMotion(_SilentStore(motionBox));
    await pump(tester, motion);
    await _scrollToHistory(tester);
    expect(find.text('No motion recorded yet'), findsOneWidget);

    // A day written to the store lands in the list on the next tracker update.
    await tester.runAsync(
      () => motionBox.put(
        DailyGpsSummary.dayKey(DateTime(2026, 2, 4)),
        DailyGpsSummary(
          date: DateTime(2026, 2, 4),
          totalKm: 5,
          maxSpeedKmh: 40,
        ).toMap(),
      ),
    );
    motion.recordPosition(_fix(0, 0));
    await tester.pump();
    await tester.pump();
    await _scrollToHistory(tester);

    expect(find.text('No motion recorded yet'), findsNothing);
    expect(find.text('Feb 4, 2026'), findsOneWidget);
    expect(find.text('5.00 km'), findsOneWidget);
  });

  testWidgets('an empty history shows the empty state', (
    WidgetTester tester,
  ) async {
    await pump(tester, _ScriptedMotion(_SilentStore(motionBox)));
    await _scrollToHistory(tester);

    expect(find.text('No motion recorded yet'), findsOneWidget);
    expect(
      find.text('Days with recorded motion will appear here.'),
      findsOneWidget,
    );
  });

  testWidgets('tapping the Home card opens the dashboard', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      _ScriptedMotion(_SilentStore(motionBox)),
      home: const Scaffold(body: AutoMotionCard()),
    );
    expect(find.byType(AutoMotionScreen), findsNothing);

    await tester.tap(find.byType(AutoMotionCard));
    await tester.pumpAndSettle();

    expect(find.byType(AutoMotionScreen), findsOneWidget);
    expect(find.text('Driver mode'), findsOneWidget);
  });

  testWidgets('the route card shows its empty state with no path drawn', (
    WidgetTester tester,
  ) async {
    await pump(tester, _ScriptedMotion(_SilentStore(motionBox)));

    expect(find.text('Area timeline'), findsOneWidget);
    expect(find.text('No areas recorded for this day yet.'), findsOneWidget);
  });

  // Regression pin for the repaint trigger: `autoMotionFixesProvider` maps
  // the tracker's void `changes` stream to an incrementing tick, because
  // Riverpod suppresses every notification whose state compares equal
  // (`AsyncData<void> == AsyncData<void>`) — a bare `StreamProvider<void>`
  // would notify dependents exactly ONCE ever (the AsyncLoading→AsyncData
  // transition, burned by the controller's idle reconcile during the initial
  // pump) and no recorded fix could ever repaint TripRouteCard.
  testWidgets('the route card draws the path once fixes are recorded', (
    WidgetTester tester,
  ) async {
    final _ScriptedMotion motion = _ScriptedMotion(_SilentStore(motionBox));
    await pump(tester, motion);

    // Three fixes ~1 km apart with a light lateral jitter: a short drive.
    motion.recordPosition(_fix(0, 0, speed: 8));
    motion.recordPosition(_fix(0.009, 0.001, speed: 12));
    motion.recordPosition(_fix(0.018, -0.001, speed: 15));
    await tester.pump();
    await tester.pump();

    // The pump itself would rethrow a crash; takeException seals it.
    expect(tester.takeException(), isNull);
    expect(find.text('Area timeline'), findsOneWidget);
  });

  testWidgets('the events card shows its empty state on a quiet trip', (
    WidgetTester tester,
  ) async {
    await pump(tester, _ScriptedMotion(_SilentStore(motionBox)));

    expect(find.text('Driving events'), findsOneWidget);
    expect(
      find.text('No harsh maneuvers detected on this trip.'),
      findsOneWidget,
    );
  });

  testWidgets('events render newest-first, capped at eight with a +N more '
      'overflow line', (WidgetTester tester) async {
    final DateTime day = DateTime.now();
    final List<DrivingEvent> events = List<DrivingEvent>.generate(
      10,
      (int i) => DrivingEvent(
        type: i.isEven
            ? DrivingEventType.harshAcceleration
            : DrivingEventType.harshBraking,
        peakMps2: 1.1 + i * 0.1,
        startedAt: DateTime(day.year, day.month, day.day, 8, i),
        duration: const Duration(seconds: 2),
      ),
    );

    await pump(
      tester,
      _ScriptedMotion(_SilentStore(motionBox)),
      extraOverrides: <Override>[
        drivingEventsProvider.overrideWith(() => _FixedEvents(events)),
      ],
    );

    // Only the newest eight of the ten events get a tile; peaks run
    // 1.1 … 2.0 m/s² oldest-first, so the two oldest (1.1, 1.2) are cut.
    expect(find.textContaining('m/s²'), findsNWidgets(8));
    expect(find.text('2.0 m/s²'), findsOneWidget);
    expect(find.text('1.3 m/s²'), findsOneWidget);
    expect(find.text('1.2 m/s²'), findsNothing);
    expect(find.text('1.1 m/s²'), findsNothing);

    // The overflow line summarises the two hidden events, below the tiles.
    expect(find.text('2 more'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('2 more')).dy,
      greaterThan(tester.getTopLeft(find.text('1.3 m/s²')).dy),
    );

    // Both maneuver kinds are labelled.
    expect(find.text('Harsh acceleration'), findsWidgets);
    expect(find.text('Hard braking'), findsWidgets);

    // Newest-first: the latest (biggest) peak sits above the oldest shown.
    final double newestDy = tester.getTopLeft(find.text('2.0 m/s²')).dy;
    final double oldestDy = tester.getTopLeft(find.text('1.3 m/s²')).dy;
    expect(newestDy, lessThan(oldestDy));
  });

  // Smoke test for the full dashboard: route, events and history must all be
  // present in one build. History is the last card of a long lazy ListView, so
  // the assertion scrolls to the bottom first.
  testWidgets(
    'the route and events cards share the dashboard with history intact',
    (WidgetTester tester) async {
      final DateTime day = DateTime.now();
      final List<DrivingEvent> events = <DrivingEvent>[
        DrivingEvent(
          type: DrivingEventType.harshBraking,
          peakMps2: -2.4,
          startedAt: DateTime(day.year, day.month, day.day, 9, 5),
          duration: const Duration(seconds: 3),
        ),
        DrivingEvent(
          type: DrivingEventType.harshAcceleration,
          peakMps2: 1.8,
          startedAt: DateTime(day.year, day.month, day.day, 9, 12),
          duration: const Duration(seconds: 2),
        ),
      ];

      final _ScriptedMotion motion = _ScriptedMotion(_SilentStore(motionBox));
      await pump(
        tester,
        motion,
        extraOverrides: <Override>[
          drivingEventsProvider.overrideWith(() => _FixedEvents(events)),
        ],
      );

      // A couple of fixes so the route card has something to draw.
      motion.recordPosition(_fix(0, 0, speed: 9));
      motion.recordPosition(_fix(0.009, 0.001, speed: 14));
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Area timeline'), findsOneWidget);
      expect(find.text('Driving events'), findsOneWidget);
      expect(find.text('2.4 m/s²'), findsOneWidget);
      expect(find.text('1.8 m/s²'), findsOneWidget);

      // History is the last card of a long ListView. A viewport only builds
      // children near its visible range, so scroll all the way down before
      // asking for it — a fixed -400 drag leaves it unbuilt once the events
      // card has two tiles (test fragility, not a missing UI card).
      await tester.drag(find.byType(ListView), const Offset(0, -1600));
      await tester.pump();
      expect(find.text('Trip history'), findsOneWidget);
    },
  );
}



