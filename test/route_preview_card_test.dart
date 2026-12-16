import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/features/place_detail/widgets/route_preview_card.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/location_service.dart';

class _FixedLocationService extends LocationService {
  const _FixedLocationService(this.result);
  final LocationResult result;
  @override
  Future<LocationResult> determinePosition() async => result;
}

Place _place() => Place(
      id: 'p1',
      name: 'Cairo Tower',
      notes: '',
      latitude: 30.0444,
      longitude: 31.2357,
      timestamp: DateTime.utc(2026, 1, 1),
    );

void main() {
  Future<void> pumpCard(
    WidgetTester tester, {
    required LocationResult locationResult,
    Locale locale = const Locale('en'),
  }) async {
    final List<Override> overrides = <Override>[
      locationServiceProvider.overrideWithValue(_FixedLocationService(locationResult)),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.daylight(),
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: RoutePreviewCard(place: _place())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows distance and direction summary when location available', (WidgetTester tester) async {
    await pumpCard(
      tester,
      locationResult: const LocationSuccess(latitude: 30.0459, longitude: 31.2243),
    );
    expect(find.text('Distance & direction'), findsOneWidget);
    expect(find.textContaining('km away'), findsOneWidget);
    expect(find.textContaining('°'), findsOneWidget);
    expect(find.textContaining('+'), findsWidgets); // plus code
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows unavailable state when location is off', (WidgetTester tester) async {
    await pumpCard(
      tester,
      locationResult: const LocationPermissionDenied(permanentlyDenied: false),
    );
    expect(find.text('Distance & direction'), findsOneWidget);
    expect(find.text('Turn on location to see your distance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
