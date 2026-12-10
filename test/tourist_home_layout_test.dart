import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/config/routes.dart';
import 'package:samal_nav/screens/tourist_screens/home_page.dart';

void main() {
  testWidgets('a Home circuit card lifts and settles on mouse hover', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomePage())),
    );
    await tester.pumpAndSettle();

    final cardTitle = find.text('Sun and Beach Leisure');
    await tester.ensureVisible(cardTitle);
    await tester.pumpAndSettle();
    final rest = tester.getCenter(cardTitle);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    await mouse.moveTo(rest);
    await tester.pumpAndSettle();
    expect(tester.getCenter(cardTitle).dy, closeTo(rest.dy - 3, 0.1));

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getCenter(cardTitle).dy, closeTo(rest.dy, 0.1));
  });

  testWidgets('tourist home search and planner link work on a phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const Scaffold(body: HomePage()),
        routes: {
          AppRoutes.plan: (_) => const Scaffold(body: Text('Trip planner')),
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Explore Samal'), findsOneWidget);
    expect(find.text('Samal local time'), findsOneWidget);
    expect(find.text('Circuit Planning'), findsOneWidget);
    expect(find.text('Sun and Beach Leisure'), findsOneWidget);
    expect(find.text('Central Adventure'), findsOneWidget);
    expect(find.text('North Eco Park'), findsOneWidget);
    expect(find.text('South Gardens'), findsOneWidget);
    expect(find.text('View official tourism listing'), findsOneWidget);

    expect(
      find.text('Tap the heart on a place to save it here.'),
      findsOneWidget,
    );
    final heart = find.byTooltip('Save Kaputian Beach to favorites').first;
    await tester.ensureVisible(heart);
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect(
      find.text('Tap the heart on a place to save it here.'),
      findsNothing,
    );
    expect(
      find.byTooltip('Remove Kaputian Beach from favorites'),
      findsWidgets,
    );

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'no-destination-matches');
    await tester.pumpAndSettle();
    expect(find.text('Search results'), findsOneWidget);
    expect(find.textContaining('No places match'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Let’s plan a trip'));
    await tester.tap(find.text('Let’s plan a trip'));
    await tester.pumpAndSettle();
    expect(find.text('Trip planner'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
