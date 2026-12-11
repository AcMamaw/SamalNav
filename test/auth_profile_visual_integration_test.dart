import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/config/routes.dart';
import 'package:samal_nav/models/app_role.dart';
import 'package:samal_nav/screens/auth_screens/complete_social_profile_page.dart';
import 'package:samal_nav/screens/auth_screens/email_verification_page.dart';
import 'package:samal_nav/screens/auth_screens/management_login_page.dart';
import 'package:samal_nav/screens/auth_screens/login_page.dart';
import 'package:samal_nav/screens/auth_screens/password_recovery_page.dart';
import 'package:samal_nav/screens/auth_screens/register_page.dart';
import 'package:samal_nav/screens/tourist_screens/profile_page.dart';
import 'package:samal_nav/services/role_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => <String, Object?>{},
        );
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'ui-test-publishable-key',
    );
  });

  testWidgets('tourist login and registration remain responsive', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back!'), findsOneWidget);
      expect(find.text('Email or Username'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'login width=$width');

      await tester.pumpWidget(const MaterialApp(home: RegisterPage()));
      await tester.pumpAndSettle();
      expect(find.text('Create Account').first, findsOneWidget);
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'register width=$width');
    }
  });

  testWidgets('management sign-in remains usable across target viewports', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(const MaterialApp(home: ManagementLoginPage()));
      await tester.pumpAndSettle();

      expect(find.text('Management sign in'), findsOneWidget);
      expect(find.text('Work Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Tourist? Go to Tourist Sign In'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
  });

  testWidgets('verification and recovery forms scroll with the keyboard', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);

    await tester.pumpWidget(
      const MaterialApp(
        home: EmailVerificationPage(email: 'traveler@example.test'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verify your email'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpWidget(
      const MaterialApp(
        home: PasswordRecoveryPage(initialEmail: 'traveler@example.test'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Send recovery code'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpWidget(
      const MaterialApp(home: CompleteSocialProfilePage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save username'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.tap(find.byType(TextFormField).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile presentation fits the target viewport widths', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
      await tester.pumpAndSettle();

      expect(find.text('My Profile'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'profile width=$width');
    }
  });

  test('all four roles retain distinct destinations', () {
    final routes = AppRole.values.map(RoleService.homeRouteFor).toSet();

    expect(routes, {
      AppRoutes.home,
      AppRoutes.establishmentOwner,
      AppRoutes.administrator,
      AppRoutes.superAdmin,
    });
    expect(routes, hasLength(4));
  });
}
