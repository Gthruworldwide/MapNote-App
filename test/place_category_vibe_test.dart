import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/domain/science/scientific_insight_engine.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/models/backup_data.dart';
import 'package:routenote/src/data/models/backup_validator.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/features/home/widgets/place_card.dart';

/// Guardrails for the hybrid category + 1-Tap Vibe wiring:
/// the badge the home list renders, and the round-trip through Hive/Drive.
void main() {
  final DateTime stamp = DateTime.utc(2026, 1, 2, 3, 4, 5);

  Place place({
    PlaceCategory category = PlaceCategory.general,
    bool isCategoryLocked = false,
    PlaceVibe? vibe,
  }) => Place(
    id: 'p1',
    name: 'Some Place',
    notes: 'note',
    latitude: 30.0444,
    longitude: 31.2357,
    timestamp: stamp,
    category: category,
    isCategoryLocked: isCategoryLocked,
    vibe: vibe,
  );

  group('vibe serialization', () {
    test('every vibe survives toMap/fromMap', () {
      for (final PlaceVibe vibe in PlaceVibe.values) {
        final Place back = Place.fromMap(place(vibe: vibe).toMap());
        expect(back.vibe, vibe, reason: 'vibe ${vibe.name} must round-trip');
      }
    });

    test('a null vibe stays null', () {
      expect(Place.fromMap(place().toMap()).vibe, isNull);
    });

    test('copyWith(clearVibe: true) removes the signal', () {
      final Place cleared = place(
        vibe: PlaceVibe.positive,
      ).copyWith(clearVibe: true);
      expect(cleared.vibe, isNull);
    });

    test('the legacy numeric weight is still readable', () {
      final Map<String, dynamic> legacy = place().toMap()
        ..['vibe'] = '0.5';
      expect(Place.fromMap(legacy).vibe, PlaceVibe.neutral);
    });
  });

  group('backup envelope', () {
    test('accepts the category lock and the vibe keys', () {
      final Place original = place(
        category: PlaceCategory.cafe,
        isCategoryLocked: true,
        vibe: PlaceVibe.negative,
      );

      final BackupEnvelope envelope = parseBackupEnvelope(
        BackupData(places: <Place>[original], lastSynced: stamp).toRaw(),
      );

      final Place back = envelope.places.single;
      expect(back.category, PlaceCategory.cafe);
      expect(back.isCategoryLocked, isTrue);
      expect(back.vibe, PlaceVibe.negative);
    });
  });

  group('auto-detection preview', () {
    test('behaviorInput feeds the same classifier the store uses', () {
      final Place cafe = Place(
        id: 'p2',
        name: 'Blue Bottle coffee',
        notes: 'espresso bar',
        latitude: 30.0,
        longitude: 31.0,
        timestamp: stamp,
      );
      final CategoryClassificationResult result =
          const ScientificInsightEngine().classifyPlace(cafe.behaviorInput);
      expect(result.category, PlaceCategory.cafe);
      expect(result.wasManuallyLocked, isFalse);
    });

    test('a pinned category is never re-classified', () {
      final Place pinned = place(
        category: PlaceCategory.home,
        isCategoryLocked: true,
      );
      final CategoryClassificationResult result =
          const ScientificInsightEngine().classifyPlace(pinned.behaviorInput);
      expect(result.category, PlaceCategory.home);
      expect(result.wasManuallyLocked, isTrue);
    });
  });

  group('PlaceCard category badge', () {
    Future<void> pumpCard(WidgetTester tester, Place value) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PlaceCard(place: value, onTap: () {}, onNavigate: () {}),
          ),
        ),
      );
    }

    testWidgets('renders the icon of the stored category', (
      WidgetTester tester,
    ) async {
      await pumpCard(
        tester,
        place(category: PlaceCategory.restaurant, isCategoryLocked: true),
      );
      expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);
    });

    testWidgets('renders the vibe glyph when one is stored', (
      WidgetTester tester,
    ) async {
      await pumpCard(tester, place(vibe: PlaceVibe.positive));
      expect(
        find.byIcon(Icons.sentiment_satisfied_alt_outlined),
        findsOneWidget,
      );
    });
  });
}
