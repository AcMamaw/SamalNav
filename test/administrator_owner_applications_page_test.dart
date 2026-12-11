import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/screens/admin_screens/establishment_owner_applications_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late _MockHttpClient httpClient;
  var rows = <Map<String, Object?>>[
    {
      'id': 'application-uuid',
      'applicant_id': 'private-applicant-uuid',
      'establishment_name': 'Coastal View Inn',
      'application_data': {
        'address': 'Samal Island',
        'category': 'Accommodation',
      },
      'created_at': '2026-12-01T00:00:00Z',
    },
  ];

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => <String, Object?>{},
        );
    httpClient = _MockHttpClient((request) async {
      if (request.url.path == '/rest/v1/establishment_owner_applications' &&
          request.method == 'GET') {
        return _Reply(200, rows);
      }
      if (request.url.path ==
              '/rest/v1/rpc/decide_establishment_owner_application' &&
          request.method == 'POST') {
        rows = [];
        return _Reply(204, null);
      }
      throw StateError('Unexpected request: ${request.method} ${request.url}');
    });
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'ui-test-publishable-key',
      httpClient: httpClient,
    );
  });

  setUp(() {
    rows = [
      {
        'id': 'application-uuid',
        'applicant_id': 'private-applicant-uuid',
        'establishment_name': 'Coastal View Inn',
        'application_data': {
          'address': 'Samal Island',
          'category': 'Accommodation',
        },
        'created_at': '2026-12-01T00:00:00Z',
      },
    ];
    httpClient.requests.clear();
  });

  testWidgets('loads application details without exposing applicant UUID', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: EstablishmentOwnerApplicationsPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Coastal View Inn'), findsOneWidget);
    expect(find.text('Address: Samal Island'), findsOneWidget);
    expect(find.text('Category: Accommodation'), findsOneWidget);
    expect(find.text('private-applicant-uuid'), findsNothing);
    expect(
      httpClient.requests.single.url.path,
      '/rest/v1/establishment_owner_applications',
    );
  });

  testWidgets('records an explicit reason through the established RPC', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: EstablishmentOwnerApplicationsPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve owner'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Application reviewed');
    await tester.tap(find.text('Record decision'));
    await tester.pumpAndSettle();

    final rpc = httpClient.requests.singleWhere(
      (request) => request.url.path.endsWith(
        '/rpc/decide_establishment_owner_application',
      ),
    );
    final body = jsonDecode(rpc.body) as Map<String, dynamic>;
    expect(body, {
      'p_application_id': 'application-uuid',
      'p_approve': true,
      'p_reason': 'Application reviewed',
    });
    expect(find.text('No pending applications.'), findsOneWidget);
    expect(find.text('Verified'), findsNothing);
    expect(find.text('Published'), findsNothing);
  });

  testWidgets('empty application list is not an unavailable state', (
    tester,
  ) async {
    rows = [];
    await tester.pumpWidget(
      const MaterialApp(home: EstablishmentOwnerApplicationsPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('No pending applications.'), findsOneWidget);
    expect(find.byKey(const Key('owner_applications_error')), findsNothing);
  });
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
