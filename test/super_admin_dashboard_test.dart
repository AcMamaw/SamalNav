import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/config/routes.dart';
import 'package:samal_nav/screens/admin_screens/super_admin_dashboard.dart';
import 'package:samal_nav/services/admin_mfa_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _superAdminId = '90000000-0000-4000-8000-000000000009';
const _touristId = '90000000-0000-4000-8000-000000000001';
const _adminId = '90000000-0000-4000-8000-000000000002';

void main() {
  late _DashboardHttpClient httpClient;
  String role = 'super_admin';
  String aal = 'aal2';
  bool failAuditRead = false;
  final routePushes = <String?>[];

  final users = <Map<String, Object?>>[
    {
      'id': _superAdminId,
      'email': 'root@example.invalid',
      'display_name': 'Root Account',
      'role': 'super_admin',
    },
    {
      'id': _touristId,
      'email': 'tourist@example.invalid',
      'display_name': 'Tourist Account',
      'role': 'tourist',
    },
    {
      'id': _adminId,
      'email': 'admin@example.invalid',
      'display_name': 'Tourism Administrator',
      'role': 'administrator',
    },
  ];

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path == '/auth/v1/token') {
      final accessToken = _jwt(_superAdminId, aal);
      return http.Response(
        jsonEncode({
          'access_token': accessToken,
          'token_type': 'bearer',
          'expires_in': 3600,
          'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
          'refresh_token': 'synthetic-refresh-token',
          'user': _userJson(),
        }),
        200,
      );
    }
    if (path == '/auth/v1/user') {
      return http.Response(jsonEncode(_userJson()), 200);
    }
    if (path == '/auth/v1/factors') {
      final factor = _verifiedFactor;
      return http.Response(
        jsonEncode({
          'all': [factor],
          'totp': [factor],
          'phone': [],
        }),
        200,
      );
    }
    if (path == '/auth/v1/logout') return http.Response('', 204);
    if (path == '/rest/v1/profiles') {
      if (request.url.queryParameters['select'] == 'role') {
        return http.Response(
          jsonEncode([
            {'role': role},
          ]),
          200,
        );
      }
      return http.Response(jsonEncode(users), 200);
    }
    if (path == '/rest/v1/audit_logs') {
      if (failAuditRead) return http.Response('Unavailable', 503);
      return http.Response(jsonEncode(<Object?>[]), 200);
    }
    if (path == '/rest/v1/system_settings') {
      return http.Response('null', 200);
    }
    if (path == '/rest/v1/rpc/admin_assign_user_role') {
      return http.Response('', 204);
    }
    throw StateError('Unexpected request: ${request.method} ${request.url}');
  }

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object?>{} : true,
        );
    httpClient = _DashboardHttpClient(handle);
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'ui-test-publishable-key',
      httpClient: httpClient,
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  setUp(() async {
    role = 'super_admin';
    aal = 'aal2';
    failAuditRead = false;
    routePushes.clear();
    await Supabase.instance.client.auth.setSession(
      'synthetic-refresh-token',
      accessToken: _jwt(_superAdminId, aal),
    );
    httpClient.requests.clear();
  });

  Future<void> pumpDashboard(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        initialRoute: AppRoutes.superAdmin,
        navigatorObservers: [_RoutePushRecorder(routePushes)],
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => switch (settings.name) {
            AppRoutes.superAdmin => const SuperAdminDashboard(),
            AppRoutes.adminMfa => const Scaffold(
              body: Text('Administrative MFA'),
            ),
            _ => const Scaffold(body: Text('Tourist home')),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Super Administrator portal adapts across target widths', (
    tester,
  ) async {
    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      await pumpDashboard(tester, width);
      expect(find.text('SAMAL NAV'), findsOneWidget, reason: 'width=$width');
      expect(find.text('System Governance'), findsWidgets);
      expect(find.text('Activity'), findsWidgets);
      expect(find.text('Users'), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'width=$width');
      if (width < 700) {
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
      } else {
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
      }
    }
  });

  testWidgets('tourist, owner, and Tourism Administrator roles are rejected', (
    tester,
  ) async {
    for (final forbiddenRole in ['tourist', 'establishment', 'administrator']) {
      role = forbiddenRole;
      await pumpDashboard(tester, 390);
      expect(find.text('Tourist home'), findsOneWidget, reason: forbiddenRole);
      expect(
        find.text('System Governance'),
        findsNothing,
        reason: forbiddenRole,
      );
    }
  });

  testWidgets('Super Administrator at AAL1 is sent to MFA', (tester) async {
    aal = 'aal1';
    await Supabase.instance.client.auth.setSession(
      'synthetic-refresh-token',
      accessToken: _jwt(_superAdminId, aal),
    );
    expect(
      (await AdminMfaService.supabase().inspect()).disposition,
      AdminMfaDisposition.challengeRequired,
    );
    await pumpDashboard(tester, 390);
    expect(find.text('Administrative MFA'), findsOneWidget);
    expect(find.text('System Governance'), findsNothing);
  });

  testWidgets(
    'recovery screen distinguishes review unavailability and disabled execution',
    (tester) async {
      await pumpDashboard(tester, 1280);
      await tester.tap(find.text('Security'));
      await tester.pumpAndSettle();
      expect(find.text('MFA recovery review'), findsOneWidget);
      expect(find.text('Unavailable in dashboard'), findsOneWidget);
      expect(find.text('Recovery execution'), findsOneWidget);
      expect(find.text('Disabled'), findsOneWidget);
      expect(
        find.textContaining('no authorized request-list/read contract'),
        findsOneWidget,
      );
      expect(
        httpClient.requests.any(
          (request) => request.url.path.contains('task100e_'),
        ),
        isFalse,
      );
    },
  );

  testWidgets('Super Administrator account controls are disabled', (
    tester,
  ) async {
    await pumpDashboard(tester, 1280);
    await tester.tap(find.text('Users'));
    await tester.pumpAndSettle();
    expect(find.text('Root Account'), findsOneWidget);
    expect(
      find.byTooltip(
        'Super Administrator changes require controlled project-owner action',
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip(
                'Super Administrator changes require controlled project-owner action',
              ),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    expect(
      httpClient.requests.any(
        (request) => request.url.path == '/rest/v1/rpc/admin_assign_user_role',
      ),
      isFalse,
    );
  });

  testWidgets('role assignment requires a reason and uses the protected RPC', (
    tester,
  ) async {
    await pumpDashboard(tester, 1280);
    await tester.tap(find.text('Users'));
    await tester.pumpAndSettle();
    final touristCard = find
        .ancestor(
          of: find.text('Tourist Account'),
          matching: find.byType(Container),
        )
        .first;
    await tester.tap(
      find.descendant(of: touristCard, matching: find.byTooltip('Change role')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Administrator').last);
    await tester.pumpAndSettle();

    final continueButton = tester.widget<FilledButton>(
      find.byKey(const Key('super_admin_role_change_continue')),
    );
    expect(continueButton.onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('super_admin_role_change_reason')),
      'Approved staffing change',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('super_admin_role_change_continue')));
    await tester.pumpAndSettle();

    final call = httpClient.requests.firstWhere(
      (request) => request.url.path == '/rest/v1/rpc/admin_assign_user_role',
    );
    final body = jsonDecode(call.body) as Map<String, dynamic>;
    expect(body['p_user_id'], _touristId);
    expect(body['p_role'], 'administrator');
    expect(body['p_reason'], 'Approved staffing change');
    expect(find.text('Role change recorded.'), findsOneWidget);
  });

  testWidgets('audit retrieval failure is shown as unavailable, not empty', (
    tester,
  ) async {
    failAuditRead = true;
    await pumpDashboard(tester, 768);
    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Audit log is unavailable.'), findsOneWidget);
    expect(find.text('No audit entries yet.'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('successful empty audit read is shown as an empty state', (
    tester,
  ) async {
    await pumpDashboard(tester, 768);
    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pumpAndSettle();
    expect(find.text('No audit entries yet.'), findsOneWidget);
    expect(find.text('Audit log is unavailable.'), findsNothing);
  });

  testWidgets(
    'Super Administrator logout clears the session and returns home',
    (tester) async {
      await pumpDashboard(tester, 390);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(Supabase.instance.client.auth.currentSession, isNull);
      expect(routePushes, contains(AppRoutes.landing));
    },
  );
}

final _verifiedFactor = <String, Object?>{
  'id': 'synthetic-verified-factor',
  'friendly_name': 'Synthetic authenticator',
  'factor_type': 'totp',
  'status': 'verified',
  'created_at': '2026-12-01T00:00:00Z',
  'updated_at': '2026-12-01T00:00:00Z',
};

Map<String, Object?> _userJson() => {
  'id': _superAdminId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'root@example.invalid',
  'app_metadata': <String, Object?>{},
  'user_metadata': <String, Object?>{},
  'factors': [_verifiedFactor],
  'created_at': '2026-12-01T00:00:00Z',
};

String _jwt(String subject, String assurance) {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': subject, 'role': 'authenticated', 'aud': 'authenticated', 'aal': assurance, 'iat': now, 'exp': now + 3600})}.'
      '${base64Url.encode(utf8.encode('synthetic-signature')).replaceAll('=', '')}';
}

class _DashboardHttpClient extends http.BaseClient {
  _DashboardHttpClient(this.handler);

  final Future<http.Response> Function(http.Request request) handler;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final body = await baseRequest.finalize().toBytes();
    final request = http.Request(baseRequest.method, baseRequest.url)
      ..headers.addAll(baseRequest.headers)
      ..bodyBytes = body;
    requests.add(request);
    final response = await handler(request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

class _RoutePushRecorder extends NavigatorObserver {
  _RoutePushRecorder(this.names);

  final List<String?> names;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    names.add(route.settings.name);
    super.didPush(route, previousRoute);
  }
}
