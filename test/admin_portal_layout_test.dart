import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/screens/auth_screens/management_login_page.dart';
import 'package:samal_nav/widgets/admin_portal_shell.dart';
import 'package:samal_nav/widgets/role_dashboard_shell.dart';

void main() {
  for (final width in [320.0, 768.0, 1280.0]) {
    testWidgets('admin sign-in fits at ${width.toInt()} px', (tester) async {
      _setViewport(tester, width);

      await tester.pumpWidget(
        const MaterialApp(
          home: ManagementLoginPage(administratorPortal: true),
        ),
      );

      expect(find.text('Samal Nav Administrator'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin navigation adapts at ${width.toInt()} px', (tester) async {
      _setViewport(tester, width);

      await tester.pumpWidget(
        const MaterialApp(
          home: AdminPortalShell(
            navItems: [
              RoleNavItem(icon: Icons.place_rounded, label: 'Destinations'),
              RoleNavItem(
                icon: Icons.verified_rounded,
                label: 'Verify Locations',
              ),
            ],
            pages: [Text('Destination list'), Text('Verification list')],
          ),
        ),
      );

      if (width < 700) {
        expect(find.byType(NavigationBar), findsOneWidget);
      } else {
        final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(rail.extended, width >= 1040);
      }

      await tester.tap(find.byIcon(Icons.verified_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Verification list'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

void _setViewport(WidgetTester tester, double width) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 720);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
