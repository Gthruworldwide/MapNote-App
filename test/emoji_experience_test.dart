import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/src/core/utils/daily_story_builder.dart';
import 'package:routenote/src/core/utils/place_emoji_resolver.dart';
import 'package:routenote/src/core/utils/quick_note_formatter.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/src/features/home/widgets/place_card.dart';
import 'package:routenote/src/features/places/widgets/vibe_chip_selector.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

Place _place({
  String id = 'p1',
  String name = 'Place',
  String? emoji,
  PlaceVibe? vibe,
  PlaceCategory category = PlaceCategory.general,
  String notes = '',
}) {
  return Place(
    id: id,
    name: name,
    notes: notes,
    latitude: 30.0,
    longitude: 31.0,
    timestamp: DateTime.utc(2026, 1, 1),
    emoji: emoji,
    vibe: vibe,
    category: category,
  );
}

Widget _wrap(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('PlaceEmojiResolver', () {
    test('infers emojis from Arabic/English names', () {
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'البيت'), '🏠');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'Home'), '🏠');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'محطة سي بي سي'), '⛽');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'بنزينة وطنية'), '⛽');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'Petromin Station'), '⛽');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'Ola Energy'), '⛽');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'قهوة الصباح'), '☕');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'Cafe Bloom'), '☕');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'ورشة صيانة'), '🛠️');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'شركة النور'), '🏢');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'Work Office'), '🏢');
      expect(PlaceEmojiResolver.inferFromNameAndCategory(name: 'مكان مجهول'), '📍');
    });

    test('uses explicit emoji over inferred', () {
      final p = _place(name: 'محطة سي بي سي', emoji: '⭐');
      expect(PlaceEmojiResolver.resolve(p), '⭐');
    });

    test('matches emoji and mood filters', () {
      final fuel = _place(name: 'محطة سي بي سي');
      final home = _place(name: 'البيت');
      final smooth = _place(name: 'Cafe', vibe: PlaceVibe.positive);
      final crowded = _place(name: 'Cafe', vibe: PlaceVibe.negative);

      expect(PlaceEmojiResolver.matchesEmojiFilter(fuel, '⛽'), isTrue);
      expect(PlaceEmojiResolver.matchesEmojiFilter(home, '⛽'), isFalse);
      expect(PlaceEmojiResolver.matchesEmojiFilter(smooth, '😍'), isTrue);
      expect(PlaceEmojiResolver.matchesEmojiFilter(crowded, '😤'), isTrue);
      expect(PlaceEmojiResolver.matchesEmojiFilter(crowded, '😍'), isFalse);
      expect(PlaceEmojiResolver.matchesEmojiFilter(fuel, null), isTrue);
    });
  });

  group('Place emoji persistence', () {
    test('toMap/fromMap keeps emoji (backward compatible)', () {
      final p = _place(name: 'Cafe', emoji: '☕');
      final map = p.toMap();
      expect(map['emoji'], '☕');
      final restored = Place.fromMap(map);
      expect(restored.emoji, '☕');

      // Old records without emoji.
      final old = Place.fromMap(<String, dynamic>{
        'id': 'x',
        'name': 'Old',
        'notes': '',
        'latitude': 1.0,
        'longitude': 2.0,
        'timestamp': DateTime.utc(2026, 1, 1).toIso8601String(),
      });
      expect(old.emoji, isNull);
    });

    test('copyWith updates and clears emoji', () {
      final p = _place(name: 'Cafe', emoji: '☕');
      expect(p.copyWith(emoji: '🏠').emoji, '🏠');
      expect(p.copyWith(clearEmoji: true).emoji, isNull);
    });
  });

  group('QuickNoteFormatter', () {
    test('appends timestamped emoji note', () {
      final now = DateTime(2026, 5, 10, 14, 5);
      final line = QuickNoteFormatter.formatLine(emoji: '⛽', note: 'Refueled', now: now);
      expect(line, '⛽ Refueled · 2026-05-10 14:05');

      final appended = QuickNoteFormatter.append(
        existingNotes: 'old note',
        emoji: '⛽',
        note: 'Refueled',
        now: now,
      );
      expect(appended, 'old note\n⛽ Refueled · 2026-05-10 14:05');
    });
  });

  group('DailyStoryBuilder', () {
    test('builds warm Arabic story with timeline and smoothness', () {
      final story = DailyStoryBuilder.build(
        localeCode: 'ar',
        distanceKm: 12.4,
        steps: 1200,
        smoothnessPercent: 100,
        visitedPlaceNames: const ['البيت', 'محطة سي بي سي'],
      );
      expect(story, contains('12.4'));
      expect(story, contains('البيت ← محطة سي بي سي'));
      expect(story, contains('1200'));
      expect(story, contains('100%'));
      expect(story, contains('🚗'));
    });

    test('builds English story and quiet-day fallback', () {
      final story = DailyStoryBuilder.build(
        localeCode: 'en',
        distanceKm: 5.0,
        steps: 0,
        smoothnessPercent: 72,
        visitedPlaceNames: const ['Home'],
      );
      expect(story, contains('5.0 km'));
      expect(story, contains('Home'));
      expect(story, contains('72%'));

      final quiet = DailyStoryBuilder.build(
        localeCode: 'en',
        distanceKm: 0,
        steps: 0,
        smoothnessPercent: 100,
        visitedPlaceNames: const [],
      );
      expect(quiet, contains('Quiet day'));
    });
  });

  testWidgets('PlaceCard renders emoji badge', (WidgetTester tester) async {
    final place = _place(name: 'محطة سي بي سي');
    await tester.pumpWidget(_wrap(PlaceCard(
      place: place,
      onTap: () {},
      onNavigate: () {},
    )));
    expect(find.text('⛽'), findsOneWidget);
    // No generic blue circle icon for the category.
    expect(find.byIcon(Icons.local_gas_station), findsNothing);
  });

  testWidgets('VibeChipSelector shows emoji mood chips (English)', (WidgetTester tester) async {
    PlaceVibe? selected;
    await tester.pumpWidget(_wrap(StatefulBuilder(
      builder: (context, setState) => VibeChipSelector(
        vibe: selected,
        onChanged: (v) => setState(() => selected = v),
      ),
    ), locale: const Locale('en')));

    expect(find.text('😍 Smooth'), findsOneWidget);
    expect(find.text('😐 Okay'), findsOneWidget);
    expect(find.text('😤 Crowded'), findsOneWidget);

    await tester.tap(find.text('😍 Smooth'));
    await tester.pump();
    expect(selected, PlaceVibe.positive);
  });

  testWidgets('VibeChipSelector shows emoji mood chips (Arabic)', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(VibeChipSelector(
      vibe: null,
      onChanged: (_) {},
    ), locale: const Locale('ar')));
    await tester.pumpAndSettle();

    expect(find.text('😍 رايق'), findsOneWidget);
    expect(find.text('😐 عادي'), findsOneWidget);
    expect(find.text('😤 زحمة'), findsOneWidget);
  });

  testWidgets('weather care copy is conversational (Arabic)', (WidgetTester tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        l10n = AppLocalizations.of(context);
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l10n.weatherCareHeatInline('39'), contains('جو حر جداً'));
    expect(l10n.weatherCareFog, contains('شبورة'));
    expect(l10n.weatherCareRainSoon('بعد شوية'), contains('مطر'));
    expect(l10n.weatherCareNiceInline('24'), contains('الجو رايق'));
  });
}

