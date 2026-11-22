import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/local/place_local_data_source.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/station_manager.dart';
import 'package:routenote/src/data/repositories/place_repository.dart';
import 'package:routenote/src/features/admin/admin_approval_screen.dart';
import 'package:routenote/src/features/place_detail/widgets/modern_contact_dialog.dart';
import 'package:routenote/src/providers/app_providers.dart';

/// Records the place handed to [PlaceRepository.saveLocalEdit]. Overriding the
/// repository keeps the widget test free of real Hive I/O (whose writes never
/// settle inside FakeAsync).
class _RecordingPlaceRepository extends PlaceRepository {
  _RecordingPlaceRepository(super.local);

  Place? saved;

  @override
  Future<void> saveLocalEdit(Place place, {DateTime? now}) async {
    saved = place;
  }

  @override
  Future<List<Place>> getAll() async =>
      saved == null ? const <Place>[] : <Place>[saved!];
}

class _FakeAdminSession extends AdminSessionNotifier {
  @override
  bool build() => false;
}

/// Hosts the dialog on a real route so the confirm button's `Navigator.pop`
/// behaves exactly as it does in the app.
class _DialogHarness extends ConsumerWidget {
  const _DialogHarness({required this.place, required this.onReady});

  final Place place;
  final void Function(WidgetRef ref) onReady;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Mirrors PlaceDetailScreen, which watches placesProvider.
    ref.watch(placesProvider);
    onReady(ref);
    return ElevatedButton(
      onPressed: () => showDialog<bool>(
        context: context,
        builder: (_) => ModernContactDialog(place: place),
      ),
      child: const Text('open'),
    );
  }
}

void main() {
  final AppLocalizations l10n = lookupAppLocalizations(const Locale('en'));
  late Directory tempDir;
  late Box<dynamic> placesBox;
  late Box<dynamic> settingsBox;
  late _RecordingPlaceRepository repository;
  WidgetRef? harnessRef;

  Place place() => Place(
    id: 'stn_1',
    name: 'Cairo Station',
    notes: '',
    latitude: 30.0444,
    longitude: 31.2357,
    timestamp: DateTime.utc(2026, 11, 21),
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'routenote_contact_dialog_',
    );
    Hive.init(tempDir.path);
    placesBox = await Hive.openBox<dynamic>('test_places_contact');
    settingsBox = await Hive.openBox<dynamic>('test_settings_contact');
    final HiveDatabase database = HiveDatabase(
      placesBox: placesBox,
      settingsBox: settingsBox,
    );
    repository = _RecordingPlaceRepository(PlaceLocalDataSource(database));
    harnessRef = null;
  });

  tearDown(() async {
    await placesBox.close();
    await settingsBox.close();
    await tempDir.delete(recursive: true);
  });

  List<Override> overrides() => <Override>[
    placeRepositoryProvider.overrideWithValue(repository),
    adminSession.overrideWith(() => _FakeAdminSession()),
  ];

  Future<void> pumpDialog(WidgetTester tester, Place value) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: _DialogHarness(
              place: value,
              onReady: (WidgetRef ref) => harnessRef = ref,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // The editable form lives on the second tab.
    await tester.tap(find.text(l10n.stationContactNewEntryTab));
    await tester.pumpAndSettle();
  }

  group('role ("supervisor code") persistence', () {
    test('StationManager.role round-trips through toMap/fromMap', () {
      const StationManager manager = StationManager(
        name: 'Supervisor',
        phone: '01001234567',
        role: 'supervisor',
      );

      final StationManager back = StationManager.fromMap(manager.toMap());

      expect(back.role, 'supervisor');
      expect(back, manager);
    });

    test('legacy manager maps without a role degrade to null', () {
      final StationManager back = StationManager.fromMap(<String, dynamic>{
        'name': 'Manager',
        'phone': '0100',
      });

      expect(back.role, isNull);
    });

    test('Place.toMap/fromMap keeps the role on the added contact', () {
      final Place source = place().copyWith(
        managers: const <StationManager>[
          StationManager(name: 'Supervisor', phone: '0100', role: 'supervisor'),
        ],
      );

      final Place back = Place.fromMap(source.toMap());

      expect(back.managers.single.role, 'supervisor');
      expect(back.managers, source.managers);
    });
  });

  group('ModernContactDialog', () {
    testWidgets('pre-fills name and phone from the place', (
      WidgetTester tester,
    ) async {
      final Place source = place().copyWith(
        displayName: 'Pipe from picker',
        phoneNumber: '+201234567890',
      );
      await pumpDialog(tester, source);

      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).at(0))
            .controller
            .text,
        'Pipe from picker',
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).at(1))
            .controller
            .text,
        '+201234567890',
      );
      // No false validation message when a valid name is already present.
      expect(find.text(l10n.stationContactNameAndPhoneRequired), findsNothing);
    });

    testWidgets('shows a validation error when the fields are empty', (
      WidgetTester tester,
    ) async {
      await pumpDialog(tester, place());

      await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.stationContactNameAndPhoneRequired),
        findsOneWidget,
      );
      expect(repository.saved, isNull);
      // Still on the dialog.
      expect(find.byType(ModernContactDialog), findsOneWidget);
    });

    testWidgets('saves the trimmed contact and role, then refreshes the list', (
      WidgetTester tester,
    ) async {
      await pumpDialog(tester, place());

      // Select "supervisor" as the role tag (the "supervisor code").
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.stationContactRoleSupervisor).last);
      await tester.pumpAndSettle();

      final List<EditableText> fields = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .toList();
      await tester.enterText(find.byWidget(fields[0]), '  Supervisor Name  ');
      await tester.enterText(find.byWidget(fields[1]), '  010099887766  ');
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
      await tester.pumpAndSettle();

      expect(repository.saved, isNotNull);
      final Place saved = repository.saved!;
      expect(saved.managers, hasLength(1));
      expect(saved.managers.single.name, 'Supervisor Name');
      expect(saved.managers.single.phone, '010099887766');
      expect(saved.managers.single.role, 'supervisor');
      expect(find.textContaining('Error saving contact:'), findsNothing);
      expect(find.byType(ModernContactDialog), findsNothing);

      // Place Details watches placesProvider. The refresh is visible without
      // navigating away because the dialog invalidated that provider.
      harnessRef!.read(placesProvider);
      await tester.pump();
      await tester.pump();
      final List<Place>? refreshed = harnessRef!.read(placesProvider).value;
      expect(refreshed, hasLength(1));
      expect(refreshed!.single.managers.single.role, 'supervisor');
    });

    testWidgets(
      'the legacy contact survives adding the first managed contact',
      (WidgetTester tester) async {
        await pumpDialog(
          tester,
          place().copyWith(
            displayName: 'Legacy Manager',
            phoneNumber: '+201000000001',
          ),
        );

        final List<EditableText> fields = tester
            .widgetList<EditableText>(find.byType(EditableText))
            .toList();
        await tester.enterText(find.byWidget(fields[0]), 'New Supervisor');
        await tester.enterText(find.byWidget(fields[1]), '+201000000002');
        await tester.pump();

        await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
        await tester.pumpAndSettle();

        expect(repository.saved, isNotNull);
        expect(repository.saved!.managers, hasLength(2));
        expect(repository.saved!.managers.first.name, 'Legacy Manager');
        expect(repository.saved!.managers.first.phone, '+201000000001');
        expect(repository.saved!.managers.last.name, 'New Supervisor');
        expect(repository.saved!.managers.last.role, 'manager');
      },
    );

    testWidgets('re-saving an existing contact keeps its role edit', (
      WidgetTester tester,
    ) async {
      await pumpDialog(
        tester,
        place().copyWith(
          managers: const <StationManager>[
            StationManager(name: 'Existing', phone: '0100', role: 'manager'),
          ],
        ),
      );

      final List<EditableText> fields = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .toList();
      await tester.enterText(find.byWidget(fields[0]), 'Existing');
      await tester.enterText(find.byWidget(fields[1]), '0100');
      await tester.pump();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.stationContactRoleStaff).last);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
      await tester.pumpAndSettle();

      expect(repository.saved!.managers, hasLength(1));
      expect(repository.saved!.managers.single.role, 'staff');
    });
  });
}
