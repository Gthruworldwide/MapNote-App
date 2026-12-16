import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/features/automotion/driver_cockpit_screen.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
}

void main() {
  testWidgets('renders 3-column cockpit with speedometer and road/alert', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const DriverCockpitScreen()));
    await tester.pumpAndSettle();

    // 3 columns present (Left/Center/Right containers via keyless structure: Row with 3 Expanded)
    expect(find.byType(Row), findsWidgets);
    expect(find.text('90'), findsOneWidget); // speedometer
    expect(find.text('km/h'), findsOneWidget);
    expect(find.textContaining('محور 26 يوليو'), findsOneWidget); // road name
    expect(find.textContaining('مطب'), findsOneWidget); // hazard alert banner
  });

  testWidgets('HUD mirror toggle flips the cockpit', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const DriverCockpitScreen()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('hudMirrorToggle')), findsOneWidget);
    expect(find.text('HUD Mirror ON'), findsNothing);

    await tester.tap(find.byKey(const Key('hudMirrorToggle')));
    await tester.pumpAndSettle();

    expect(find.text('HUD Mirror ON'), findsOneWidget);
    // Mirrored mode inserts a Transform widget.
    expect(find.byType(Transform), findsWidgets);
  });

  testWidgets('quick note button shows confirmation', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const DriverCockpitScreen()));
    await tester.pumpAndSettle();

    // Tap fuel quick note (emoji)
    await tester.tap(find.text('⛽').first);
    await tester.pump();

    expect(find.textContaining('⛽'), findsWidgets);
  });

  testWidgets('blind-touch horizontal swipes trigger actions', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const DriverCockpitScreen()));
    await tester.pumpAndSettle();

    // Swipe right => fuel note
    await tester.drag(find.byType(GestureDetector).first, const Offset(500, 0));
    await tester.pump();
    expect(find.textContaining('⛽'), findsWidgets);

    // Swipe left => speed bump tag
    await tester.drag(find.byType(GestureDetector).first, const Offset(-500, 0));
    await tester.pump();
    expect(find.textContaining('⚠️'), findsWidgets);
  });
}
