import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:routenote/src/data/local/road_hazard_repository.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/road_hazard.dart';
import 'package:routenote/src/data/models/road_segment.dart';
import 'package:routenote/src/services/motion_sensor_hub.dart';
import 'package:routenote/src/services/osm_road_enricher_service.dart';
import 'package:routenote/src/services/road_awareness_engine.dart';
import 'package:routenote/src/services/speed_bump_detector.dart';

const double _baseLat = 30.0444;
const double _baseLon = 31.2357;
const double _metersPerDegLat = 111320.0;

double _northOfBase(double meters) => _baseLat + meters / _metersPerDegLat;

Place _place({
  required String id,
  required String name,
  required double latitude,
  required double longitude,
  String? emoji,
  bool isLocked = false,
  bool isHidden = false,
}) {
  return Place(
    id: id,
    name: name,
    notes: '',
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime.utc(2026, 1, 1),
    emoji: emoji,
    isLocked: isLocked,
    isHidden: isHidden,
  );
}

void main() {
  late Directory tempDir;
  late Box<dynamic> hazardsBox;
  late Box<dynamic> tilesBox;
  late RoadHazardRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('mapnote_road_phase3_');
    Hive.init(tempDir.path);
    hazardsBox = await Hive.openBox<dynamic>('road_hazards_box');
    tilesBox = await Hive.openBox<dynamic>('road_tiles_box');
    repository = RoadHazardRepository(
      hazardsBox: hazardsBox,
      tilesBox: tilesBox,
    );
  });

  tearDown(() async {
    if (hazardsBox.isOpen) await hazardsBox.close();
    if (tilesBox.isOpen) await tilesBox.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  OsmRoadEnricherService offlineEnricher() => OsmRoadEnricherService(
    repository: repository,
    fetchEnabled: () => false,
  );

  RoadAwarenessEngine createEngine({
    required OsmRoadEnricherService enricher,
    List<Place> Function()? savedPlaces,
    void Function()? onChime,
    String languageCode = 'en',
  }) {
    final RoadAwarenessEngine engine = RoadAwarenessEngine(
      repository: repository,
      enricher: enricher,
      savedPlaces: savedPlaces,
      onChime: onChime,
      languageCode: languageCode,
    );
    return engine;
  }

  group('SpeedBumpDetector', () {
    test('detects a Z-axis impulse followed by an opposite rebound', () async {
      double speedKmh = 30;
      RoadPosition? position = (latitude: _baseLat, longitude: _baseLon);
      final SpeedBumpDetector detector = SpeedBumpDetector(
        repository: repository,
        speedKmhProvider: () => speedKmh,
        positionProvider: () => position,
      );
      addTearDown(detector.flush);

      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);
      detector.observeSample(AccelerometerSample(0, 0, 9.81, t0));
      detector.observeSample(
        AccelerometerSample(0, 0, 9.81, t0.add(const Duration(milliseconds: 20))),
      );
      // +5 m/s² vertical impulse above 1 g.
      detector.observeSample(
        AccelerometerSample(0, 0, 14.81, t0.add(const Duration(milliseconds: 100))),
      );
      // Opposite rebound 250 ms later (within the 150–450 ms window).
      detector.observeSample(
        AccelerometerSample(0, 0, 4.81, t0.add(const Duration(milliseconds: 350))),
      );
      await detector.flush();

      expect(detector.detectionCount, 1);
      expect(detector.lastVerticalJerk, greaterThan(0));
      final List<RoadHazard> hazards = repository.allHazards();
      expect(hazards, hasLength(1));
      expect(hazards.single.type, RoadHazardType.speedBump);
      expect(hazards.single.source, RoadHazardSource.learnedSensor);
      expect(hazards.single.latitude, closeTo(_baseLat, 1e-9));
      expect(hazards.single.longitude, closeTo(_baseLon, 1e-9));

      // A second identical bump within 25 m increments confirmations instead
      // of creating a duplicate.
      final DateTime t1 = t0.add(const Duration(seconds: 1));
      detector.observeSample(AccelerometerSample(0, 0, 9.81, t1));
      detector.observeSample(
        AccelerometerSample(0, 0, 15.0, t1.add(const Duration(milliseconds: 100))),
      );
      detector.observeSample(
        AccelerometerSample(0, 0, 4.5, t1.add(const Duration(milliseconds: 350))),
      );
      await detector.flush();
      expect(detector.detectionCount, 2);
      expect(repository.allHazards(), hasLength(1));
      expect(repository.allHazards().single.confirmations, 2);
    });

    test('ignores bumps while speed is at or below 12 km/h', () async {
      final SpeedBumpDetector detector = SpeedBumpDetector(
        repository: repository,
        speedKmhProvider: () => 10,
        positionProvider: () => (latitude: _baseLat, longitude: _baseLon),
      );
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);
      detector.observeSample(AccelerometerSample(0, 0, 9.81, t0));
      detector.observeSample(
        AccelerometerSample(0, 0, 14.81, t0.add(const Duration(milliseconds: 50))),
      );
      detector.observeSample(
        AccelerometerSample(0, 0, 4.81, t0.add(const Duration(milliseconds: 250))),
      );
      await detector.flush();
      expect(detector.detectionCount, 0);
      expect(repository.allHazards(), isEmpty);
    });

    test('ignores rebounds outside the 150–450 ms window', () async {
      final SpeedBumpDetector detector = SpeedBumpDetector(
        repository: repository,
        speedKmhProvider: () => 30,
        positionProvider: () => (latitude: _baseLat, longitude: _baseLon),
      );
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);

      // Rebound too early (100 ms).
      detector.observeSample(AccelerometerSample(0, 0, 9.81, t0));
      detector.observeSample(
        AccelerometerSample(0, 0, 14.81, t0.add(const Duration(milliseconds: 100))),
      );
      detector.observeSample(
        AccelerometerSample(0, 0, 4.81, t0.add(const Duration(milliseconds: 200))),
      );
      detector.observeSample(
        AccelerometerSample(0, 0, 9.81, t0.add(const Duration(milliseconds: 700))),
      );

      // Rebound too late (500 ms).
      final DateTime t1 = t0.add(const Duration(seconds: 2));
      detector.observeSample(AccelerometerSample(0, 0, 9.81, t1));
      detector.observeSample(
        AccelerometerSample(0, 0, 14.81, t1.add(const Duration(milliseconds: 100))),
      );
      detector.observeSample(
        AccelerometerSample(0, 0, 4.81, t1.add(const Duration(milliseconds: 600))),
      );
      detector.observeSample(
        AccelerometerSample(0, 0, 9.81, t1.add(const Duration(milliseconds: 900))),
      );
      await detector.flush();
      expect(detector.detectionCount, 0);
      expect(repository.allHazards(), isEmpty);
    });
  });

  group('RoadHazardRepository', () {
    test('dedups same-type hazards within 25 m and confirms them', () async {
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);
      final RoadHazard first = await repository.addOrConfirm(
        type: RoadHazardType.speedBump,
        latitude: _baseLat,
        longitude: _baseLon,
        source: RoadHazardSource.manual,
        at: t0,
      );
      expect(first.confirmations, 1);

      // ~11 m away, same type → same record, confirmations +1.
      final RoadHazard second = await repository.addOrConfirm(
        type: RoadHazardType.speedBump,
        latitude: _northOfBase(11),
        longitude: _baseLon,
        source: RoadHazardSource.learnedSensor,
        at: t0.add(const Duration(seconds: 10)),
      );
      expect(second.id, first.id);
      expect(second.confirmations, 2);
      expect(repository.allHazards(), hasLength(1));

      // ~45 m away → a separate physical hazard.
      final RoadHazard third = await repository.addOrConfirm(
        type: RoadHazardType.speedBump,
        latitude: _northOfBase(45),
        longitude: _baseLon,
        source: RoadHazardSource.manual,
        at: t0.add(const Duration(seconds: 20)),
      );
      expect(third.id, isNot(first.id));
      expect(third.confirmations, 1);
      expect(repository.allHazards(), hasLength(2));

      // Same spot but different type is a distinct hazard.
      final RoadHazard roundabout = await repository.addOrConfirm(
        type: RoadHazardType.roundabout,
        latitude: _baseLat,
        longitude: _baseLon,
        source: RoadHazardSource.manual,
        at: t0.add(const Duration(seconds: 30)),
      );
      expect(roundabout.id, isNot(first.id));
      expect(repository.allHazards(), hasLength(3));

      final RoadHazard manual = await repository.addOrConfirm(
        type: RoadHazardType.sharpCurve,
        latitude: _northOfBase(100),
        longitude: _baseLon,
        source: RoadHazardSource.manual,
        at: t0,
      );
      expect(manual.type, RoadHazardType.sharpCurve);
      final SpeedBumpDetector detector = SpeedBumpDetector(
        repository: repository,
        speedKmhProvider: () => 0,
        positionProvider: () => null,
      );
      final RoadHazard viaDetector = await detector.recordManualHazard(
        _baseLat,
        _baseLon,
        RoadHazardType.speedBump,
      );
      expect(viaDetector.id, first.id);
      expect(viaDetector.confirmations, 3);
    });

    test('hazards and cached tiles survive Hive close and reopen', () async {
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);
      final RoadHazard saved = await repository.addOrConfirm(
        type: RoadHazardType.speedBump,
        latitude: _baseLat,
        longitude: _baseLon,
        source: RoadHazardSource.learnedSensor,
        at: t0,
      );
      final String key = RoadHazardRepository.tileKey(_baseLat, _baseLon);
      await repository.cacheTile(
        key,
        RoadTileData(
          segments: const <RoadSegment>[
            RoadSegment(
              id: 'way_1',
              nameAr: 'التحرير',
              nameEn: 'Tahrir',
              points: <RoadPoint>[
                RoadPoint(_baseLat, _baseLon),
                RoadPoint(30.0450, 31.2360),
              ],
            ),
          ],
          cachedAt: t0,
        ),
      );

      await hazardsBox.close();
      await tilesBox.close();
      hazardsBox = await Hive.openBox<dynamic>('road_hazards_box');
      tilesBox = await Hive.openBox<dynamic>('road_tiles_box');
      final RoadHazardRepository reopened = RoadHazardRepository(
        hazardsBox: hazardsBox,
        tilesBox: tilesBox,
      );

      expect(reopened.allHazards(), hasLength(1));
      expect(reopened.allHazards().single.id, saved.id);
      expect(
        reopened.allHazards().single.source,
        RoadHazardSource.learnedSensor,
      );
      expect(reopened.hasCachedTile(key), isTrue);
      expect(
        reopened.roadNameAt(_baseLat, _baseLon, languageCode: 'en'),
        'Tahrir',
      );
      expect(
        reopened.roadNameAt(_baseLat, _baseLon, languageCode: 'ar'),
        'التحرير',
      );
    });
  });

  group('RoadAwarenessEngine look-ahead', () {
    test('uses dynamic look-ahead clamped to 40–150 m and a ±25° cone', () async {
      expect(
        RoadAwarenessEngine.lookAheadMetersFor(36),
        closeTo(45, 1e-9),
      );
      expect(RoadAwarenessEngine.lookAheadMetersFor(0), 40);
      expect(RoadAwarenessEngine.lookAheadMetersFor(200), 150);

      // Bump 80 m due north.
      await repository.addOrConfirm(
        type: RoadHazardType.speedBump,
        latitude: _northOfBase(80),
        longitude: _baseLon,
        source: RoadHazardSource.manual,
        at: DateTime.utc(2026, 12, 16, 7),
      );
      final OsmRoadEnricherService enricher = offlineEnricher();
      final RoadAwarenessEngine engine = createEngine(enricher: enricher);
      addTearDown(() async {
        await engine.dispose();
        await enricher.dispose();
      });
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);

      // 36 km/h → 45 m look-ahead, bump at 80 m is out of range.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 36,
        headingDeg: 0,
        timestamp: t0,
      );
      expect(engine.state.lookAheadMeters, closeTo(45, 1e-9));
      expect(engine.state.activeAlert, isNull);

      // 10 km/h clamps to 40 m.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 10,
        headingDeg: 0,
        timestamp: t0.add(const Duration(seconds: 1)),
      );
      expect(engine.state.lookAheadMeters, 40);
      expect(engine.state.activeAlert, isNull);

      // 144 km/h clamps to 150 m; outside the ±25° cone → no alert.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 144,
        headingDeg: 26,
        timestamp: t0.add(const Duration(seconds: 2)),
      );
      expect(engine.state.lookAheadMeters, 150);
      expect(engine.state.activeAlert, isNull);

      // 144 km/h heading 25°: exactly on the cone boundary → alert.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 144,
        headingDeg: 25,
        timestamp: t0.add(const Duration(seconds: 3)),
      );
      final RoadAlert? alert = engine.state.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.type, RoadAlertType.speedBump);
      expect(alert.distanceMeters, closeTo(80, 2));

      // Heading away (south) no longer triggers.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 144,
        headingDeg: 180,
        timestamp: t0.add(const Duration(seconds: 70)),
      );
      expect(engine.state.activeAlert, isNull);

      // Same target is suppressed for 60 s after alerting.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 144,
        headingDeg: 0,
        timestamp: t0.add(const Duration(seconds: 40)),
      );
      expect(engine.state.activeAlert, isNull);
    });

    test('roundabout ahead triggers the roundabout alert', () async {
      await repository.addOrConfirm(
        type: RoadHazardType.roundabout,
        latitude: _northOfBase(60),
        longitude: _baseLon,
        source: RoadHazardSource.osm,
        at: DateTime.utc(2026, 12, 16, 7),
      );
      final OsmRoadEnricherService enricher = offlineEnricher();
      final RoadAwarenessEngine engine = createEngine(enricher: enricher);
      addTearDown(() async {
        await engine.dispose();
        await enricher.dispose();
      });
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 50,
        headingDeg: 0,
        timestamp: DateTime.utc(2026, 12, 16, 8),
      );
      expect(engine.state.activeAlert?.type, RoadAlertType.roundabout);
    });
  });

  group('RoadAwarenessEngine forward saved-place radar', () {
    test('alerts on saved places within 1500 m and ±25° ahead', () async {
      final List<Place> places = <Place>[
        _place(
          id: 'far',
          name: 'Too Far',
          latitude: _northOfBase(1500),
          longitude: _baseLon,
        ),
        _place(
          id: 'locked',
          name: 'Secret',
          latitude: _northOfBase(100),
          longitude: _baseLon,
          isLocked: true,
        ),
        _place(
          id: 'coffee',
          name: 'Cafe',
          latitude: _northOfBase(500),
          longitude: _baseLon,
          emoji: '☕',
        ),
      ];
      final OsmRoadEnricherService enricher = offlineEnricher();
      final RoadAwarenessEngine engine = createEngine(
        enricher: enricher,
        savedPlaces: () => places,
      );
      addTearDown(() async {
        await engine.dispose();
        await enricher.dispose();
      });
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);

      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 50,
        headingDeg: 0,
        timestamp: t0,
      );
      final RoadAlert? alert = engine.state.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.type, RoadAlertType.savedPlace);
      expect(alert.placeId, 'coffee');
      expect(alert.placeName, 'Cafe');
      expect(alert.placeEmoji, '☕');
      expect(alert.distanceMeters, closeTo(500, 5));

      // Heading east moves the saved place outside the ±25° cone.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 50,
        headingDeg: 90,
        timestamp: t0.add(const Duration(seconds: 61)),
      );
      expect(engine.state.activeAlert, isNull);
    });
  });

  group('RoadAwarenessEngine fatigue monitor', () {
    test('computes the fatigue index and emits a coffee reminder at 90m+', () async {
      expect(
        RoadAwarenessEngine.fatigueIndexFor(
          driveMinutes: 90,
          suddenCorrections: 10,
        ),
        closeTo(2.0, 1e-9),
      );
      expect(
        RoadAwarenessEngine.fatigueIndexFor(
          driveMinutes: 45,
          suddenCorrections: 0,
        ),
        closeTo(0.5, 1e-9),
      );

      final OsmRoadEnricherService enricher = offlineEnricher();
      int chimes = 0;
      final RoadAwarenessEngine engine = createEngine(
        enricher: enricher,
        onChime: () => chimes += 1,
      );
      addTearDown(() async {
        await engine.dispose();
        await enricher.dispose();
      });
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);

      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 80,
        headingDeg: 0,
        timestamp: t0,
      );
      for (int i = 1; i <= 10; i++) {
        engine.observeFix(
          latitude: _baseLat,
          longitude: _baseLon,
          speedKmh: 80,
          headingDeg: 0,
          timestamp: t0.add(Duration(minutes: 9 * i)),
        );
      }
      expect(engine.state.continuousDriveMinutes, closeTo(90, 1e-6));
      expect(engine.state.fatigueIndex, closeTo(1.0, 1e-6));
      expect(engine.state.activeAlert?.type, RoadAlertType.fatigue);
      expect(
        engine.state.alerts.where((RoadAlert a) => a.type == RoadAlertType.fatigue),
        hasLength(1),
      );
      expect(chimes, greaterThanOrEqualTo(1));
    });

    test('sudden steering corrections raise the fatigue index', () async {
      final OsmRoadEnricherService enricher = offlineEnricher();
      final RoadAwarenessEngine engine = createEngine(enricher: enricher);
      addTearDown(() async {
        await engine.dispose();
        await enricher.dispose();
      });
      final DateTime t0 = DateTime.utc(2026, 12, 16, 8);
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 80,
        headingDeg: 0,
        timestamp: t0,
      );
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 80,
        headingDeg: 0,
        timestamp: t0.add(const Duration(minutes: 60)),
      );
      expect(engine.state.continuousDriveMinutes, closeTo(60, 1e-6));
      expect(engine.state.fatigueIndex, closeTo(60 / 90, 1e-6));

      final DateTime gyroStart = t0.add(const Duration(minutes: 61));
      for (int i = 0; i < 5; i++) {
        engine.observeGyroscope(
          GyroscopeSample(
            0,
            0,
            0.6,
            gyroStart.add(Duration(seconds: i)),
          ),
        );
      }
      expect(engine.state.suddenSteeringCorrections, 5);
      expect(engine.state.fatigueIndex, closeTo(1.0, 1e-6));
      expect(engine.state.activeAlert?.type, RoadAlertType.fatigue);

      // Dropping below the high-speed threshold resets the stretch.
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 60,
        headingDeg: 0,
        timestamp: t0.add(const Duration(minutes: 62)),
      );
      expect(engine.state.continuousDriveMinutes, 0);
      expect(engine.state.suddenSteeringCorrections, 0);
      expect(engine.state.fatigueIndex, 0);
    });
  });

  group('OsmRoadEnricherService', () {
    test('caches Overpass roads/hazards and resolves names offline', () async {
      final List<http.Request> requests = <http.Request>[];
      final MockClient client = MockClient((http.Request request) async {
        requests.add(request);
        expect(request.method, 'POST');
        expect(
          request.headers['User-Agent'],
          contains('MapNote'),
        );
        expect(request.body, contains('traffic_calming'));
        return http.Response(
          jsonEncode(<String, dynamic>{
            'elements': <Map<String, dynamic>>[
              <String, dynamic>{
                'type': 'way',
                'id': 101,
                'tags': <String, String>{
                  'highway': 'primary',
                  'name': 'Tahrir',
                  'name:en': 'Tahrir',
                  'name:ar': 'التحرير',
                },
                'geometry': <Map<String, double>>[
                  <String, double>{
                    'lat': _baseLat,
                    'lon': _baseLon,
                  },
                  <String, double>{
                    'lat': _baseLat,
                    'lon': 31.2360,
                  },
                ],
              },
              <String, dynamic>{
                'type': 'node',
                'id': 202,
                'lat': _northOfBase(20),
                'lon': _baseLon,
                'tags': <String, String>{'traffic_calming': 'bump'},
              },
              <String, dynamic>{
                'type': 'way',
                'id': 303,
                'tags': <String, String>{'junction': 'roundabout'},
                'geometry': <Map<String, double>>[
                  <String, double>{
                    'lat': _northOfBase(40),
                    'lon': _baseLon,
                  },
                  <String, double>{
                    'lat': _northOfBase(42),
                    'lon': _baseLon,
                  },
                ],
              },
            ],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final OsmRoadEnricherService online = OsmRoadEnricherService(
        repository: repository,
        client: client,
      );
      addTearDown(online.dispose);
      await online.ensureTileFor(_baseLat, _baseLon);
      expect(requests, hasLength(1));

      final String key = RoadHazardRepository.tileKey(_baseLat, _baseLon);
      expect(key, '${(_baseLat * 33).floor()}_${(_baseLon * 33).floor()}');
      expect(repository.hasCachedTile(key), isTrue);
      final List<RoadHazard> hazards = repository.allHazards();
      expect(
        hazards.map((RoadHazard h) => h.type).toSet(),
        <RoadHazardType>{RoadHazardType.speedBump, RoadHazardType.roundabout},
      );
      expect(
        hazards.every((RoadHazard h) => h.source == RoadHazardSource.osm),
        isTrue,
      );
      expect(
        online.currentRoadName(_baseLat, _baseLon, languageCode: 'en'),
        'Tahrir',
      );
      expect(
        online.currentRoadName(_baseLat, _baseLon, languageCode: 'ar'),
        'التحرير',
      );

      // Offline reuse: no client calls are needed once the tile is cached.
      final OsmRoadEnricherService offline = offlineEnricher();
      addTearDown(offline.dispose);
      await offline.ensureTileFor(_baseLat, _baseLon);
      expect(requests, hasLength(1));
      expect(
        offline.currentRoadName(_baseLat, _baseLon, languageCode: 'en'),
        'Tahrir',
      );

      // Engine consumes the cached road name and switches language.
      final RoadAwarenessEngine engine = createEngine(
        enricher: offline,
        languageCode: 'en',
      );
      addTearDown(engine.dispose);
      engine.observeFix(
        latitude: _baseLat,
        longitude: _baseLon,
        speedKmh: 30,
        headingDeg: 0,
        timestamp: DateTime.utc(2026, 12, 16, 8),
      );
      expect(engine.state.currentRoadName, 'Tahrir');
      engine.setLanguageCode('ar');
      expect(engine.state.currentRoadName, 'التحرير');
    });

    test('silently falls back offline when the request fails', () async {
      final MockClient failing = MockClient((http.Request request) async {
        throw const SocketException('offline');
      });
      final OsmRoadEnricherService service = OsmRoadEnricherService(
        repository: repository,
        client: failing,
        timeout: const Duration(milliseconds: 100),
      );
      addTearDown(service.dispose);
      await service.ensureTileFor(_baseLat, _baseLon);
      expect(
        repository.hasCachedTile(
          RoadHazardRepository.tileKey(_baseLat, _baseLon),
        ),
        isFalse,
      );
      expect(
        service.currentRoadName(_baseLat, _baseLon, languageCode: 'en'),
        isNull,
      );
    });
  });
}
