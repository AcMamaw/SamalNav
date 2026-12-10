import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/config/routes.dart';
import 'package:samal_nav/screens/auth_screens/mainlanding.dart';

void main() {
  const buttons = {
    'Get Started': AppRoutes.home,
    'Login Account': AppRoutes.login,
    'Register': AppRoutes.register,
    'Establishment or Admin? Management Sign In': AppRoutes.managementLogin,
  };

  testWidgets('landing actions fit and navigate on a small phone', (
    tester,
  ) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: const MainLandingPage(),
        routes: {
          for (final route in buttons.values)
            route: (_) => Scaffold(body: Center(child: Text('Opened $route'))),
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Explore\nSamal\nIsland'), findsOneWidget);
    expect(find.text('Get Started').hitTestable(), findsOneWidget);
    expect(find.text('Our Connections'), findsOneWidget);
    expect(find.text('About SamalNav'), findsOneWidget);
    for (final button in buttons.entries) {
      final target = find.text(button.key);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
      final destination = find.text('Opened ${button.value}');
      expect(destination, findsOneWidget);
      Navigator.of(tester.element(destination)).pop();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('landing remains scrollable with large text on a small phone', (
    tester,
  ) async {
    _setPhoneViewport(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MaterialApp(home: MainLandingPage()));
    await tester.pumpAndSettle();
    final staff = find.text('Establishment or Admin? Management Sign In');
    await tester.ensureVisible(staff);
    await tester.pumpAndSettle();

    expect(staff.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
