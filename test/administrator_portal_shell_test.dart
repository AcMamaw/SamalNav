import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/app_role.dart';
import 'package:samal_nav/widgets/role_dashboard_shell.dart';

void main() {
  Widget buildShell() => MaterialApp(
    home: RoleDashboardShell(
      role: AppRole.administrator,
      subtitle: 'Tourism Office Control Panel',
      useAdminPortalStyle: true,
      navItems: const [
        RoleNavItem(icon: Icons.analytics, label: 'Overview'),
        RoleNavItem(icon: Icons.place, label: 'Destinations'),
        RoleNavItem(icon: Icons.verified, label: 'Locations'),
        RoleNavItem(icon: Icons.alt_route, label: 'Circuits'),
        RoleNavItem(icon: Icons.store, label: 'Applications'),
      ],
      pages: const [
        Center(child: Text('Overview content')),
        Center(child: Text('Destination content')),
        Center(child: Text('Location content')),
        Center(child: Text('Circuit content')),
        Center(child: Text('Application content')),
      ],
    ),
  );

  Future<void> setViewport(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('administrator portal navigation adapts across widths', (
    tester,
  ) async {
    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      await setViewport(tester, width);
      await tester.pumpWidget(buildShell());
      await tester.pumpAndSettle();

      expect(find.text('SAMAL NAV'), findsOneWidget);
      expect(find.text('Tourism Office Control Panel'), findsOneWidget);
      expect(find.text('Overview content'), findsOneWidget);
      if (width < 700) {
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
      } else {
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
      }
    }
  });

  testWidgets('administrator navigation switches visible module content', (
    tester,
  ) async {
    await setViewport(tester, 390);
    await tester.pumpWidget(buildShell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Destinations'));
    await tester.pumpAndSettle();

    expect(find.text('Destination content'), findsOneWidget);
  });

  testWidgets(
    'standard Super Administrator shell stays on its existing style',
    (tester) async {
      await setViewport(tester, 1280);
      await tester.pumpWidget(
        MaterialApp(
          home: RoleDashboardShell(
            role: AppRole.superAdmin,
            subtitle: 'System Control Center',
            navItems: const [RoleNavItem(icon: Icons.history, label: 'Audit')],
            pages: const [Text('Audit content')],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SamalNav'), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('Audit content'), findsOneWidget);
    },
  );
}
