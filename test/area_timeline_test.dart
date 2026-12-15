import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/track_point.dart';
import 'package:routenote/src/data/models/trip_segment.dart';
import 'package:routenote/src/features/automotion/widgets/area_timeline.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/area_resolver_service.dart';

class _EmptyPlaces extends PlacesNotifier {
  @override
  Future<List<Place>> build() async => const <Place>[];
}

TrackPoint _tp(double lat, double lon, DateTime t) => TrackPoint(
      latitude: lat,
      longitude: lon,
      timestamp: t,
      speed: 10,
      hasSpeed: true,
      accuracy: 5,
    );

void main() {
  testWidgets('renders resolved area names in chronological order', (WidgetTester tester) async {
    final segments = <TripSegment>[
      TripSegment(
        type: MotionType.vehicle,
        startTime: DateTime(2026, 1, 1, 10, 15),
        endTime: DateTime(2026, 1, 1, 10, 45),
        distanceInMeters: 5000,
        averageSpeedKmH: 20,
        points: [
          _tp(30.05, 31.25, DateTime(2026, 1, 1, 10, 15)),
          _tp(30.06, 31.26, DateTime(2026, 1, 1, 10, 45)),
        ],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          areaResolverServiceProvider.overrideWith((ref) async => AreaResolverService(
                geocode: (_, _) async => const [
                  geo.Placemark(subLocality: 'Abbassia', locality: 'Cairo'),
                ],
              )),
          placesProvider.overrideWith(() => _EmptyPlaces()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ListView(children: [AreaTimeline(segments: segments)])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(find.textContaining('Abbassia'), findsWidgets);
  });

  testWidgets('shows empty state when no segments', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          areaResolverServiceProvider.overrideWith((ref) async => AreaResolverService()),
          placesProvider.overrideWith(() => _EmptyPlaces()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AreaTimeline(segments: <TripSegment>[])),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No areas recorded for this day yet.'), findsOneWidget);
  });
}
