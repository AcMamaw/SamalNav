import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/config/routes.dart';
import 'package:samal_nav/screens/auth_screens/mainlanding.dart';

void main() {
  const routes = <String, String>{
    'Get Started': AppRoutes.home,
    'Login Account': AppRoutes.login,
    'Log In': AppRoutes.login,
    'Register': AppRoutes.register,
    'Establishment or Admin? Management Sign In': AppRoutes.managementLogin,
  };

  testWidgets('landing entry points remain usable across viewport widths', (
    tester,
  ) async {
    const viewports = <Size>[
      Size(360, 800),
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 900),
      Size(1440, 1000),
    ];
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final viewport in viewports) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport;
      await tester.pumpWidget(
        MaterialApp(
          home: const MainLandingPage(),
          routes: {
            for (final route in routes.values)
              route: (_) =>
                  Scaffold(body: Center(child: Text('Opened $route'))),
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Explore\nSamal\nIsland'), findsOneWidget);
      expect(find.byKey(const ValueKey('landing-hero-image')), findsOneWidget);
      expect(find.text('Our Connections'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets('landing routes guest, tourist, and management actions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const MainLandingPage(),
        routes: {
          for (final route in routes.values)
            route: (_) => Scaffold(body: Center(child: Text('Opened $route'))),
        },
      ),
    );
    await tester.pumpAndSettle();

    for (final entry in routes.entries) {
      final action = find.text(entry.key);
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('Opened ${entry.value}'), findsOneWidget);
      Navigator.of(tester.element(find.text('Opened ${entry.value}'))).pop();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large text remains scrollable and management sign-in is visible',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(const MaterialApp(home: MainLandingPage()));
      await tester.pumpAndSettle();
      final managementAction = find.text(
        'Establishment or Admin? Management Sign In',
      );
      await tester.ensureVisible(managementAction);
      await tester.pumpAndSettle();

      expect(managementAction.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('required local hero asset is declared and loads', (
    tester,
  ) async {
    await rootBundle.load('assets/images/landing_samal_golden_hour.png');
    await tester.pumpWidget(const MaterialApp(home: MainLandingPage()));
    await tester.pump();
    expect(find.byKey(const ValueKey('landing-hero-image')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
