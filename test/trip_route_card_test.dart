import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/trip_segment.dart';
import 'package:routenote/src/features/automotion/widgets/trip_route_card.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/area_resolver_service.dart';

class _EmptyPlaces extends PlacesNotifier {
  @override
  Future<List<Place>> build() async => const <Place>[];
}

void main() {
  testWidgets('shows area timeline card with empty state', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          motionHistoryProvider.overrideWithValue(const <TripSegment>[]),
          areaResolverServiceProvider.overrideWith((ref) async => AreaResolverService()),
          placesProvider.overrideWith(() => _EmptyPlaces()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Padding(padding: EdgeInsets.all(16), child: TripRouteCard()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Area timeline'), findsOneWidget);
    expect(find.text('No areas recorded for this day yet.'), findsOneWidget);
  });
}
