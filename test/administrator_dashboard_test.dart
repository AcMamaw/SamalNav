import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/config/routes.dart';
import 'package:samal_nav/screens/admin_screens/administrator_dashboard.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _administratorId = '90000000-0000-4000-8000-000000000001';

void main() {
  late _MockHttpClient httpClient;
  String role = 'administrator';
  String aal = 'aal2';
  List<Map<String, Object?>> destinations = [
    {
      'id': '80000000-0000-4000-8000-000000000001',
      'name': 'Long Coastal Destination Name',
      'location': 'Samal Island',
      'category': 'Beach',
      'status': 'active',
      'is_verified': true,
      'lat': 7.0,
      'lng': 125.7,
    },
  ];
  List<Map<String, Object?>> pendingLocations = [];
  List<Map<String, Object?>> events = [];

  Future<_Reply> handle(http.Request request) async {
    final path = request.url.path;
    if (path == '/auth/v1/user') return _Reply(200, _userJson());
    if (path == '/auth/v1/token') {
      return _Reply(200, {
        'access_token': _jwt(_administratorId, aal),
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        'refresh_token': 'synthetic-refresh-token',
        'user': _userJson(),
      });
    }
    if (path == '/rest/v1/profiles') {
      return _Reply(200, [
        {'role': role},
      ]);
    }
    if (path == '/rest/v1/destinations') return _Reply(200, destinations);
    if (path == '/rest/v1/location_verifications') {
      return _Reply(200, pendingLocations);
    }
    if (path == '/rest/v1/events') return _Reply(200, events);
    if (path == '/rest/v1/rpc/admin_set_destination_active') {
      return _Reply(204, null);
    }
    if (path == '/rest/v1/rpc/approve_location_verification' ||
        path == '/rest/v1/rpc/reject_location_verification') {
      return _Reply(204, null);
    }
    throw StateError('Unexpected request: ${request.method} ${request.url}');
  }

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object?>{} : true,
        );
    httpClient = _MockHttpClient((request) => handle(request));
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'ui-test-publishable-key',
      httpClient: httpClient,
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  setUp(() async {
    role = 'administrator';
    aal = 'aal2';
    destinations = [
      {
        'id': '80000000-0000-4000-8000-000000000001',
        'name': 'Long Coastal Destination Name',
        'location': 'Samal Island',
        'category': 'Beach',
        'status': 'active',
        'is_verified': true,
        'lat': 7.0,
        'lng': 125.7,
      },
    ];
    pendingLocations = [];
    events = [];
    await Supabase.instance.client.auth.setSession(
      'synthetic-refresh-token',
      accessToken: _jwt(_administratorId, aal),
    );
    httpClient.requests.clear();
  });

  Future<void> pumpAdmin(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: const AdministratorDashboard(),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Scaffold(
            body: Text(
              settings.name == AppRoutes.adminMfa
                  ? 'Administrator MFA'
                  : 'Tourist home',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('administrator route keeps MFA gate and responsive overview', (
    tester,
  ) async {
    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      await pumpAdmin(tester, width);
      expect(find.text('Tourism Office Overview and Reports'), findsOneWidget);
      expect(find.text('Destinations'), findsWidgets);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Events and announcements'), findsWidgets);
      expect(find.text('0'), findsWidgets);
      expect(
        find.byKey(const Key('admin_review_moderation_unavailable')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
    expect(
      httpClient.requests.any(
        (request) =>
            request.url.path == '/rest/v1/profiles' &&
            request.url.queryParameters['id'] == 'eq.$_administratorId',
      ),
      isTrue,
    );
  });

  testWidgets('destination search filters actual UUID-backed records', (
    tester,
  ) async {
    await pumpAdmin(tester, 1280);
    await tester.tap(find.text('Destinations').first);
    await tester.pumpAndSettle();

    expect(find.text('Long Coastal Destination Name'), findsOneWidget);
    final search = find.byType(TextField).first;
    await tester.enterText(search, 'does not match');
    await tester.pumpAndSettle();
    expect(find.text('Long Coastal Destination Name'), findsNothing);
    expect(find.text('No destinations match these filters.'), findsOneWidget);
  });

  testWidgets(
    'administrator at AAL1 is routed to MFA before dashboard access',
    (tester) async {
      aal = 'aal1';
      await pumpAdmin(tester, 390);

      expect(find.text('Administrator MFA'), findsOneWidget);
      expect(find.text('Tourism Office Overview and Reports'), findsNothing);
    },
  );

  testWidgets('location queue labels submitted coordinates unverified', (
    tester,
  ) async {
    pendingLocations = [
      {
        'id': 'verification-id',
        'name': 'Submitted Place',
        'address': 'Samal Island',
        'lat': 7.1,
        'lng': 125.8,
        'category': 'Beach',
        'status': 'pending',
        'created_at': '2026-12-01T00:00:00Z',
      },
    ];
    await pumpAdmin(tester, 1280);
    await tester.tap(find.text('Verify Locations'));
    await tester.pumpAndSettle();

    expect(find.text('Submitted Place'), findsOneWidget);
    expect(
      find.textContaining('Submitted coordinates (unverified): 7.1, 125.8'),
      findsOneWidget,
    );
  });

  testWidgets('unauthorized role is redirected without admin content', (
    tester,
  ) async {
    role = 'tourist';
    await pumpAdmin(tester, 390);

    expect(find.text('Tourist home'), findsOneWidget);
    expect(find.text('Tourism Office Overview and Reports'), findsNothing);
  });
}

Map<String, Object?> _userJson() => {
  'id': _administratorId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'admin@example.invalid',
  'app_metadata': <String, Object?>{},
  'user_metadata': <String, Object?>{},
  'factors': [
    {
      'id': 'verified-factor',
      'friendly_name': 'Test authenticator',
      'factor_type': 'totp',
      'status': 'verified',
      'created_at': '2026-12-01T00:00:00Z',
      'updated_at': '2026-12-01T00:00:00Z',
    },
  ],
  'created_at': '2026-12-01T00:00:00Z',
};

String _jwt(String subject, String aal) {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': subject, 'role': 'authenticated', 'aud': 'authenticated', 'aal': aal, 'iat': now, 'exp': now + 3600})}.'
      '${base64Url.encode(utf8.encode('synthetic-signature')).replaceAll('=', '')}';
}

class _Reply {
  const _Reply(this.statusCode, this.body);
  final int statusCode;
  final Object? body;
}

class _MockHttpClient extends http.BaseClient {
  _MockHttpClient(this.handler);
  final Future<_Reply> Function(http.Request request) handler;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final bytes = await baseRequest.finalize().toBytes();
    final request = http.Request(baseRequest.method, baseRequest.url)
      ..headers.addAll(baseRequest.headers)
      ..bodyBytes = bytes;
    requests.add(request);
    final reply = await handler(request);
    return http.StreamedResponse(
      reply.statusCode == 204 || reply.body == null
          ? const Stream<List<int>>.empty()
          : Stream.value(utf8.encode(jsonEncode(reply.body))),
      reply.statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }
}
