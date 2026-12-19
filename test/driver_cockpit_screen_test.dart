import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/local/road_hazard_repository.dart';
import 'package:routenote/src/data/models/live_area_state.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/road_hazard.dart';
import 'package:routenote/src/features/automotion/driver_cockpit_screen.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/live_telemetry_engine.dart';
import 'package:routenote/src/services/motion_sensor_hub.dart';
import 'package:routenote/src/services/road_awareness_engine.dart';
import 'package:routenote/src/services/osm_road_enricher_service.dart';
import 'package:routenote/src/services/road_hazard_sync_service.dart';
import 'package:routenote/src/services/speed_bump_detector.dart';

class _FakePlacesNotifier extends PlacesNotifier {
  _FakePlacesNotifier(this._initial);
  final List<Place> _initial;

  @override
  Future<List<Place>> build() async => _initial;

  @override
  Future<void> save(Place place) async {
    final List<Place> current = List<Place>.from(state.value ?? _initial);
    final int idx = current.indexWhere((Place p) => p.id == place.id);
    if (idx >= 0) {
      current[idx] = place;
    } else {
      current.add(place);
    }
    state = AsyncData<List<Place>>(current);
  }
}

class _FixedTelemetryNotifier extends LiveTelemetryNotifier {
  _FixedTelemetryNotifier(this._initial);
  final LiveTelemetryState _initial;
  @override
  LiveTelemetryState build() => _initial;
}

class _FixedRoadNotifier extends RoadAwarenessNotifier {
  _FixedRoadNotifier(this._initial);
  final RoadAwarenessState _initial;
  @override
  RoadAwarenessState build() => _initial;
}

class _FakeRoadHazardSyncService extends RoadHazardSyncService {
  _FakeRoadHazardSyncService(RoadHazardRepository repo)
      : super(repository: repo);

  @override
  Future<void> syncDetectedHazard(RoadHazard hazard) async {}

  @override
  Future<void> syncPendingUpward() async {}

  @override
  Future<List<RoadHazard>> maybeFetchNearby({
    required double latitude,
    required double longitude,
    bool force = false,
  }) async => const <RoadHazard>[];
}

Widget _wrap(
  Widget child, {
  required LiveTelemetryState telemetry,
  required RoadAwarenessState road,
  required LiveAreaState? area,
  required RoadAwarenessEngine engine,
  required RoadHazardRepository repo,
  required List<Place> places,
}) {
  return ProviderScope(
    overrides: [
      liveTelemetryProvider.overrideWith(() => _FixedTelemetryNotifier(telemetry)),
      roadAwarenessProvider.overrideWith(() => _FixedRoadNotifier(road)),
      liveAreaStateProvider.overrideWith((ref) => Stream<LiveAreaState?>.value(area)),
      weatherPayloadProvider.overrideWith((ref, args) async => null),
      roadAwarenessEngineProvider.overrideWithValue(engine),
      roadHazardSyncServiceProvider.overrideWithValue(_FakeRoadHazardSyncService(repo)),
      placesProvider.overrideWith(() => _FakePlacesNotifier(places)),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel wakelockChannel = MethodChannel('dev.fluttercommunity.plus/wakelock_plus');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(wakelockChannel, (MethodCall call) async => true);
  const MethodChannel wakelockChannel2 = MethodChannel('wakelock_plus');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(wakelockChannel2, (MethodCall call) async => true);

  late Directory tempDir;
  late Box<dynamic> hazardsBox;
  late Box<dynamic> tilesBox;
  late RoadHazardRepository hazardRepo;
  late RoadAwarenessEngine engine;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cockpit_test_');
    Hive.init(tempDir.path);
    hazardsBox = await Hive.openBox<dynamic>('road_hazards_box');
    tilesBox = await Hive.openBox<dynamic>('road_tiles_box');
    await Hive.openBox<String>('cockpit_quick_notes_box');
    hazardRepo = RoadHazardRepository(hazardsBox: hazardsBox, tilesBox: tilesBox);
    engine = RoadAwarenessEngine(
      repository: hazardRepo,
      enricher: OsmRoadEnricherService(repository: hazardRepo, fetchEnabled: () => false),
    );
  });

  tearDown(() async {
    await engine.dispose();
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('renders cockpit with automatic P/D status badges and live data', (WidgetTester tester) async {
    final telemetry = LiveTelemetryState(
      smoothedSpeedKmh: 88,
      drivingScore: 96,
      ecoIndex: 0.8,
      forwardAccelMs2: 1.2,
      headingDeg: 45,
      latestTurn: TurnKind.right,
      turnDetectedAt: DateTime.now(),
      latitude: 30.0,
      longitude: 31.0,
      distanceKm: 12.3,
    );
    final road = RoadAwarenessState(
      currentRoadName: 'Test Road',
      activeAlert: RoadAlert(
        type: RoadAlertType.speedBump,
        distanceMeters: 150,
        at: DateTime.now(),
      ),
      fatigueIndex: 1.2,
    );
    final area = LiveAreaState(
      areaName: 'Cairo',
      emoji: '📍',
      arrivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      latitude: 30.0,
      longitude: 31.0,
      lastUpdatedAt: DateTime.now().toUtc(),
    );

    await tester.pumpWidget(_wrap(
      const DriverCockpitScreen(),
      telemetry: telemetry,
      road: road,
      area: area,
      engine: engine,
      repo: hazardRepo,
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('cockpitSpeed')), findsOneWidget);
    expect(find.text('88'), findsWidgets);
    expect(find.textContaining('Test Road'), findsOneWidget);
    expect(find.textContaining('Cairo'), findsOneWidget);
    expect(find.textContaining('🌤️'), findsWidgets);
    expect(find.byKey(const Key('cockpitTurn')), findsOneWidget);
    expect(find.byKey(const Key('cockpitScore')), findsOneWidget);
    expect(find.byKey(const Key('cockpitRadar')), findsOneWidget);
    expect(find.byKey(const Key('cockpitRadarLabel')), findsOneWidget);
    expect(find.textContaining('150'), findsWidgets);
    expect(find.byKey(const Key('cockpitFatigue')), findsOneWidget);
    expect(find.byKey(const Key('cockpitTripComputer')), findsOneWidget);
    // Automatic P/D status badges (read-only)
    expect(find.byKey(const Key('cockpitGearP')), findsOneWidget);
    expect(find.byKey(const Key('cockpitGearD')), findsOneWidget);
    // Only two tactical buttons
    expect(find.byKey(const Key('cockpitRadarButton')), findsOneWidget);
    expect(find.byKey(const Key('cockpitQuickPinButton')), findsOneWidget);
    expect(find.byKey(const Key('cockpitClose')), findsOneWidget);

    // Drain pulse animation timer.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('smart radar button saves speed camera when idle', (WidgetTester tester) async {
    final telemetry = const LiveTelemetryState(
      smoothedSpeedKmh: 30,
      latitude: 30.05,
      longitude: 31.05,
    );
    final area = LiveAreaState(
      areaName: 'Heliopolis',
      emoji: '📍',
      arrivedAt: DateTime.now().toUtc(),
      latitude: 30.05,
      longitude: 31.05,
      lastUpdatedAt: DateTime.now().toUtc(),
    );

    await tester.pumpWidget(_wrap(
      const DriverCockpitScreen(),
      telemetry: telemetry,
      road: const RoadAwarenessState(),
      area: area,
      engine: engine,
      repo: hazardRepo,
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(hazardRepo.allHazards(), isEmpty);
    expect(find.byKey(const Key('cockpitRadarButtonLabel')), findsOneWidget);

    // The tap handler writes to Hive (real file IO), so run it inside a real
    // async window instead of the fake-async widget clock; otherwise the write
    // never completes and the test hangs.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('cockpitRadarButton')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(milliseconds: 500));

    final List<RoadHazard> hazards = hazardRepo.allHazards();
    expect(hazards, isNotEmpty);
    expect(hazards.first.type, RoadHazardType.speedCamera);
    expect(hazards.first.source, RoadHazardSource.manual);
    expect(hazards.first.latitude, closeTo(30.05, 0.001));
    expect(hazards.first.longitude, closeTo(31.05, 0.001));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('smart radar button flashes countdown when camera is ahead', (WidgetTester tester) async {
    final telemetry = const LiveTelemetryState(
      smoothedSpeedKmh: 60,
      latitude: 30.0,
      longitude: 31.0,
      headingDeg: 90,
    );
    final road = RoadAwarenessState(
      activeSpeedCameraAlert: RoadAlert(
        type: RoadAlertType.speedCamera,
        distanceMeters: 250,
        at: DateTime.now(),
        targetId: 'cam1',
      ),
      activeAlert: RoadAlert(
        type: RoadAlertType.speedCamera,
        distanceMeters: 250,
        at: DateTime.now(),
        targetId: 'cam1',
      ),
    );

    await tester.pumpWidget(_wrap(
      const DriverCockpitScreen(),
      telemetry: telemetry,
      road: road,
      area: null,
      engine: engine,
      repo: hazardRepo,
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('cockpitRadarButton')), findsOneWidget);
    expect(find.textContaining('250m'), findsWidgets);
    expect(find.textContaining('📷'), findsWidgets);

    // Pulse animation advances without hanging.
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('quick pin button persists a spatial note', (WidgetTester tester) async {
    final telemetry = const LiveTelemetryState(
      smoothedSpeedKmh: 10,
      latitude: 30.0,
      longitude: 31.0,
    );
    final area = LiveAreaState(
      areaName: 'Maadi',
      emoji: '📍',
      arrivedAt: DateTime.now().toUtc(),
      latitude: 30.0,
      longitude: 31.0,
      lastUpdatedAt: DateTime.now().toUtc(),
    );

    await tester.pumpWidget(_wrap(
      const DriverCockpitScreen(),
      telemetry: telemetry,
      road: const RoadAwarenessState(),
      area: area,
      engine: engine,
      repo: hazardRepo,
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    // Same as the radar test: the handler does real Hive IO, so the tap runs
    // in a real async window and the test is bounded.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('cockpitQuickPinButton')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(milliseconds: 500));

    final Box<String> notesBox = Hive.box<String>('cockpit_quick_notes_box');
    expect(notesBox.isNotEmpty, isTrue);
    final String stored = notesBox.values.first;
    expect(stored, contains('📍'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('automatic detection distinguishes speed bump and pothole', () async {
    // Speed bump: positive impulse then negative rebound (smooth crest-trough).
    final detector = SpeedBumpDetector(
      repository: hazardRepo,
      speedKmhProvider: () => 40,
      positionProvider: () => (latitude: 30.1, longitude: 31.2),
    );

    DateTime t = DateTime.utc(2026, 1, 1, 12);
    // baseline gravity ~9.81 on Z
    for (int i = 0; i < 5; i++) {
      detector.observeSample(AccelerometerSample(0, 0, 9.81, t));
      t = t.add(const Duration(milliseconds: 50));
    }
    // positive impulse (up over bump)
    detector.observeSample(AccelerometerSample(0, 0, 15.0, t));
    t = t.add(const Duration(milliseconds: 200));
    // negative rebound
    detector.observeSample(AccelerometerSample(0, 0, 4.0, t));
    await detector.flush();

    final List<RoadHazard> hazards = hazardRepo.allHazards();
    expect(hazards.any((h) => h.type == RoadHazardType.speedBump), isTrue);

    // Pothole: negative impulse then positive rebound (sharp dip then up).
    final Box<dynamic> hazardsBox2 = await Hive.openBox<dynamic>('road_hazards_box2');
    final Box<dynamic> tilesBox2 = await Hive.openBox<dynamic>('road_tiles_box2');
    final repo2 = RoadHazardRepository(hazardsBox: hazardsBox2, tilesBox: tilesBox2);
    final detector2 = SpeedBumpDetector(
      repository: repo2,
      speedKmhProvider: () => 40,
      positionProvider: () => (latitude: 30.2, longitude: 31.3),
    );
    DateTime t2 = DateTime.utc(2026, 1, 1, 13);
    for (int i = 0; i < 5; i++) {
      detector2.observeSample(AccelerometerSample(0, 0, 9.81, t2));
      t2 = t2.add(const Duration(milliseconds: 50));
    }
    // negative impulse (drop into pothole)
    detector2.observeSample(AccelerometerSample(0, 0, 4.0, t2));
    t2 = t2.add(const Duration(milliseconds: 150));
    // positive rebound
    detector2.observeSample(AccelerometerSample(0, 0, 15.5, t2));
    await detector2.flush();

    final List<RoadHazard> hazards2 = repo2.allHazards();
    expect(hazards2.any((h) => h.type == RoadHazardType.pothole), isTrue);
  });

  testWidgets('HUD mirror toggle flips the cockpit', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      const DriverCockpitScreen(),
      telemetry: const LiveTelemetryState(),
      road: const RoadAwarenessState(),
      area: null,
      engine: engine,
      repo: hazardRepo,
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('hudMirrorToggle')), findsOneWidget);
    await tester.tap(find.byKey(const Key('hudMirrorToggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('HUD Mirror ON'), findsOneWidget);
    expect(find.byType(Transform), findsWidgets);

    // Drain pulse animation timer.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}

