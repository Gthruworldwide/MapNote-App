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
import 'package:routenote/src/services/road_awareness_engine.dart';
import 'package:routenote/src/services/osm_road_enricher_service.dart';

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

Widget _wrap(
  Widget child, {
  required LiveTelemetryState telemetry,
  required RoadAwarenessState road,
  required LiveAreaState? area,
  required RoadAwarenessEngine engine,
  required List<Place> places,
}) {
  return ProviderScope(
    overrides: [
      liveTelemetryProvider.overrideWith(() => _FixedTelemetryNotifier(telemetry)),
      roadAwarenessProvider.overrideWith(() => _FixedRoadNotifier(road)),
      liveAreaStateProvider.overrideWith((ref) => Stream<LiveAreaState?>.value(area)),
      weatherPayloadProvider.overrideWith((ref, args) async => null),
      roadAwarenessEngineProvider.overrideWithValue(engine),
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

  testWidgets('renders live provider data (speed, road, area, weather, turn, score)', (WidgetTester tester) async {
    final telemetry = LiveTelemetryState(
      smoothedSpeedKmh: 88,
      drivingScore: 96,
      ecoIndex: 0.8,
      forwardAccelMs2: 1.2,
      headingDeg: 45,
      heavyTraffic: true,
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
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('cockpitSpeed')), findsOneWidget);
    expect(find.text('88'), findsOneWidget);
    expect(find.textContaining('Test Road'), findsOneWidget);
    expect(find.textContaining('Cairo'), findsOneWidget);
    expect(find.textContaining('🌤️'), findsWidgets);
    expect(find.byKey(const Key('cockpitTurn')), findsOneWidget);
    expect(find.text('↪️'), findsOneWidget);
    expect(find.byKey(const Key('cockpitScore')), findsOneWidget);
    expect(find.textContaining('96%'), findsOneWidget);
    expect(find.textContaining('🚦'), findsWidgets);
    expect(find.byKey(const Key('cockpitRadar')), findsOneWidget);
    expect(find.byKey(const Key('cockpitRadarLabel')), findsOneWidget);
    expect(find.textContaining('150'), findsWidgets);
    expect(find.textContaining('⚠️'), findsWidgets);
    expect(find.byKey(const Key('cockpitFatigue')), findsOneWidget);
    expect(find.byKey(const Key('cockpitTripComputer')), findsOneWidget);
    expect(find.byKey(const Key('cockpitGearP')), findsOneWidget);
    expect(find.byKey(const Key('cockpitGearD')), findsOneWidget);
    expect(find.byKey(const Key('cockpitClose')), findsOneWidget);
  });

  testWidgets('quick note tap persists to Hive (cockpit quick log fallback)', (WidgetTester tester) async {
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
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('cockpitFuelKey')));
    // Let the async quick-note handler complete.
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    // Drain the 2s feedback snackbar timer so the test ends cleanly.
    await tester.pump(const Duration(seconds: 3));

    final Box<String> notesBox = Hive.box<String>('cockpit_quick_notes_box');
    expect(notesBox.isNotEmpty, isTrue);
    final String stored = notesBox.values.first;
    expect(stored, contains('⛽'));
  });

  testWidgets('speed bump key persists manual speed bump to road hazards Hive box', (WidgetTester tester) async {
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
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(hazardRepo.allHazards(), isEmpty);

    await tester.tap(find.byKey(const Key('cockpitBumpKey')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    // Drain the 2s feedback snackbar timer so the test ends cleanly.
    await tester.pump(const Duration(seconds: 3));

    final List<RoadHazard> hazards = hazardRepo.allHazards();
    expect(hazards, isNotEmpty);
    expect(hazards.first.type, RoadHazardType.speedBump);
    expect(hazards.first.source, RoadHazardSource.manual);
    expect(hazards.first.latitude, closeTo(30.05, 0.001));
    expect(hazards.first.longitude, closeTo(31.05, 0.001));
  });

  testWidgets('HUD mirror toggle flips the cockpit', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      const DriverCockpitScreen(),
      telemetry: const LiveTelemetryState(),
      road: const RoadAwarenessState(),
      area: null,
      engine: engine,
      places: const <Place>[],
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('hudMirrorToggle')), findsOneWidget);
    await tester.tap(find.byKey(const Key('hudMirrorToggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('HUD Mirror ON'), findsOneWidget);
    expect(find.byType(Transform), findsWidgets);
  });
}
