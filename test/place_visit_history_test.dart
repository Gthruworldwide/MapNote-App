import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/models/daily_gps_summary.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/track_point.dart';
import 'package:routenote/src/features/place_detail/place_detail_screen.dart';
import 'package:routenote/src/features/place_detail/widgets/place_visit_history_card.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/daily_track_engine.dart';
import 'package:routenote/src/services/location_service.dart';
import 'package:routenote/src/services/polyline_smoother.dart';

import 'helpers/route_preview_harness.dart';

/// Supplies one saved place without standing up a Hive box.
class _FixedPlaces extends PlacesNotifier {
  _FixedPlaces(this.places);

  final List<Place> places;

  @override
  Future<List<Place>> build() async => places;
}

/// Supplies fixed AutoMotion history without touching the platform tracker.
class _FixedHistory extends AutoMotionHistoryController {
  _FixedHistory(this.days);

  final List<DailyGpsSummary> days;

  @override
  List<DailyGpsSummary> build() => days;
}

/// Keeps the encrypted-vault entry points hidden (no settings box needed).
class _FixedVault extends BiometricVaultEnabledController {
  @override
  bool build() => false;
}

/// Returns a deterministic device fix for the place route preview.
class _FixedLocationService extends LocationService {
  const _FixedLocationService();

  @override
  Future<LocationResult> determinePosition() async =>
      const LocationSuccess(latitude: 30.0, longitude: 31.0);
}

const double _placeLat = 30.0444;
const double _placeLon = 31.2357;

List<TrackPoint> _stationaryStay(
  DateTime start, {
  double latitude = _placeLat,
  double longitude = _placeLon,
  int minutes = 5,
}) => <TrackPoint>[
  for (int i = 0; i <= minutes; i++)
    TrackPoint(
      latitude: latitude,
      longitude: longitude,
      timestamp: start.add(Duration(minutes: i)),
      speed: 0,
      hasSpeed: true,
      steps: 0,
    ),
];

List<TrackPoint> _drivePast(DateTime start) => <TrackPoint>[
  for (int i = 0; i <= 5; i++)
    TrackPoint(
      latitude: _placeLat + i * 0.0002,
      longitude: _placeLon,
      timestamp: start.add(Duration(minutes: i)),
      speed: 20 / 3.6,
      hasSpeed: true,
      steps: 0,
    ),
];

DailyGpsSummary _summary(DateTime day, List<TrackPoint> points) =>
    DailyGpsSummary(date: day, totalKm: 1, trackPoints: points);

void main() {
  group('DailyTrackEngine.visitStatsForPlace', () {
    test('counts stopovers within the geofence and reports the latest', () {
      final DateTime firstStop = DateTime.utc(2026, 1, 1, 10);
      final DateTime secondStop = DateTime.utc(2026, 1, 3, 9);
      final List<DailyGpsSummary> days = <DailyGpsSummary>[
        _summary(DateTime(2026, 1), _stationaryStay(firstStop)),
        _summary(DateTime(2026, 1, 2), _drivePast(DateTime.utc(2026, 1, 2, 8))),
        _summary(DateTime(2026, 1, 3), _stationaryStay(secondStop)),
        // A stopover ~1.1 km away is outside the default 120 m geofence.
        _summary(
          DateTime(2026, 1, 4),
          _stationaryStay(
            DateTime.utc(2026, 1, 4, 12),
            latitude: _placeLat + 0.01,
          ),
        ),
      ];

      final PlaceVisitStats stats = DailyTrackEngine.visitStatsForPlace(
        days: days,
        latitude: _placeLat,
        longitude: _placeLon,
      );

      expect(stats.totalVisits, 2);
      expect(stats.hasVisits, isTrue);
      expect(stats.lastVisitedAt, secondStop.add(const Duration(minutes: 5)));
      expect(stats.radiusMeters, DailyTrackEngine.placeVisitRadiusMeters);
    });

    test('matches a stopover from a legacy path-only summary', () {
      final DateTime start = DateTime.utc(2026, 2, 1, 14);
      final DailyGpsSummary legacy = DailyGpsSummary(
        date: DateTime(2026, 2, 1),
        totalKm: 1,
        path: <RoutePoint>[
          for (int i = 0; i <= 5; i++)
            RoutePoint(
              latitude: _placeLat,
              longitude: _placeLon,
              at: start.add(Duration(minutes: i)),
            ),
        ],
      );

      final PlaceVisitStats stats = DailyTrackEngine.visitStatsForPlace(
        days: <DailyGpsSummary>[legacy],
        latitude: _placeLat,
        longitude: _placeLon,
      );

      expect(stats.totalVisits, 1);
      expect(stats.lastVisitedAt, start.add(const Duration(minutes: 5)));
    });

    test('honours a custom geofence radius and rejects invalid input', () {
      // ~111 m north of the saved place: inside 120 m, outside a 50 m radius.
      final DailyGpsSummary near = _summary(
        DateTime(2026, 3, 1),
        _stationaryStay(
          DateTime.utc(2026, 3, 1, 10),
          latitude: _placeLat + 0.001,
        ),
      );

      expect(
        DailyTrackEngine.visitStatsForPlace(
          days: <DailyGpsSummary>[near],
          latitude: _placeLat,
          longitude: _placeLon,
        ).totalVisits,
        1,
      );
      expect(
        DailyTrackEngine.visitStatsForPlace(
          days: <DailyGpsSummary>[near],
          latitude: _placeLat,
          longitude: _placeLon,
          radiusMeters: 50,
        ).totalVisits,
        0,
      );
      expect(
        DailyTrackEngine.visitStatsForPlace(
          days: <DailyGpsSummary>[near],
          latitude: double.nan,
          longitude: _placeLon,
        ).totalVisits,
        0,
      );
    });

    test('no history yields an empty summary', () {
      final PlaceVisitStats stats = DailyTrackEngine.visitStatsForPlace(
        days: const <DailyGpsSummary>[],
        latitude: _placeLat,
        longitude: _placeLon,
      );

      expect(stats.totalVisits, 0);
      expect(stats.hasVisits, isFalse);
      expect(stats.lastVisitedAt, isNull);
    });
  });

  group('PlaceVisitHistoryCard', () {
    Future<void> pumpCard(
      WidgetTester tester,
      PlaceVisitStats stats, {
      Locale locale = const Locale('en'),
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: PlaceVisitHistoryCard(stats: stats)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the empty state when no visits were recorded', (
      WidgetTester tester,
    ) async {
      await pumpCard(tester, const PlaceVisitStats.none());

      expect(find.text('Visit History'), findsOneWidget);
      expect(find.text('No recorded visits yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows visit count and last visited timestamp', (
      WidgetTester tester,
    ) async {
      await pumpCard(
        tester,
        PlaceVisitStats(
          totalVisits: 2,
          lastVisitedAt: DateTime(2026, 1, 3, 9, 5),
        ),
      );

      expect(find.text('2 recorded visits'), findsOneWidget);
      expect(find.textContaining('Last visited '), findsOneWidget);

      await pumpCard(
        tester,
        PlaceVisitStats(
          totalVisits: 1,
          lastVisitedAt: DateTime(2026, 1, 3, 9, 5),
        ),
      );
      expect(find.text('1 recorded visit'), findsOneWidget);
    });

    testWidgets('renders localized Arabic empty state', (
      WidgetTester tester,
    ) async {
      await pumpCard(
        tester,
        const PlaceVisitStats.none(),
        locale: const Locale('ar'),
      );

      expect(find.text('سجل الزيارات'), findsOneWidget);
      expect(find.text('لا توجد زيارات مسجلة بعد'), findsOneWidget);
    });
  });

  testWidgets(
    'PlaceDetailScreen renders visit history from AutoMotion provider',
    (WidgetTester tester) async {
      final Place place = Place(
        id: 'place-visits',
        name: 'Nile Stop',
        notes: '',
        latitude: _placeLat,
        longitude: _placeLon,
        timestamp: DateTime.utc(2026, 1, 1),
      );
      final DateTime start = DateTime.utc(2026, 1, 3, 9);
      final DailyGpsSummary day = _summary(
        DateTime(2026, 1, 3),
        _stationaryStay(start),
      );

      final List<Override> overrides = <Override>[
        placesProvider.overrideWith(() => _FixedPlaces(<Place>[place])),
        autoMotionHistoryProvider.overrideWith(
          () => _FixedHistory(<DailyGpsSummary>[day]),
        ),
        biometricVaultEnabledProvider.overrideWith(() => _FixedVault()),
        locationServiceProvider.overrideWithValue(
          const _FixedLocationService(),
        ),
        routeTileProviderProvider.overrideWithValue(NoImageryTiles()),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: PlaceDetailScreen(placeId: place.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Finder historyCard = find.byKey(
        const ValueKey<String>('place-visit-history'),
      );
      await tester.scrollUntilVisible(
        historyCard,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(historyCard, findsOneWidget);
      expect(find.text('Visit History'), findsOneWidget);
      expect(find.text('1 recorded visit'), findsOneWidget);
      expect(find.textContaining('Last visited '), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
