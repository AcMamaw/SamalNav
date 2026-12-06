import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/models/app_role.dart';
import 'package:samal_nav/models/tourism_circuit.dart';
import 'package:samal_nav/services/supabase_tourism_circuit_repository.dart';
import 'package:samal_nav/services/tourism_circuit_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _adminId = '10000000-0000-4000-8000-000000000001';
const _circuitId = '20000000-0000-4000-8000-000000000001';
const _destinationA = '30000000-0000-4000-8000-000000000001';
const _destinationB = '30000000-0000-4000-8000-000000000002';

void main() {
  late _MockHttpClient httpClient;
  late SupabaseClient client;
  late SupabaseTourismCircuitRepository repository;

  setUp(() async {
    httpClient = _MockHttpClient((request) async {
      if (request.url.path == '/auth/v1/user') return _Reply(200, _userJson());
      throw StateError('Unexpected request ${request.url.path}');
    });
    client = SupabaseClient(
      'http://127.0.0.1:54321',
      'synthetic-anon-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.setSession(
      'synthetic-refresh-token',
      accessToken: _jwt(),
    );
    httpClient.requests.clear();
    repository = SupabaseTourismCircuitRepository(client: client);
  });

  tearDown(() async {
    await client.dispose();
    httpClient.close();
  });

  test(
    'tourist catalogue reads only published circuits and preserves order',
    () async {
      httpClient.handler = (request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/rest/v1/tourism_circuits');
        expect(
          request.url.queryParameters['publication_state'],
          'eq.published',
        );
        return _Reply(200, [_circuitRow()]);
      };

      final circuits = await repository.listPublished();

      expect(circuits, hasLength(1));
      expect(circuits.single.destinationIds, [_destinationA, _destinationB]);
      expect(circuits.single.isPublished, isTrue);
    },
  );

  test(
    'administrator management retrieval uses RLS-filtered catalogue',
    () async {
      httpClient.handler = (request) async {
        expect(request.url.path, '/rest/v1/tourism_circuits');
        expect(
          request.url.queryParameters.containsKey('publication_state'),
          isFalse,
        );
        return _Reply(200, [_circuitRow(state: 'unpublished')]);
      };

      final circuits = await repository.listAll();

      expect(
        circuits.single.publicationState,
        TourismCircuitPublicationState.unpublished,
      );
    },
  );

  test(
    'create and reorder send one atomic RPC without client authority claims',
    () async {
      httpClient.handler = (request) async {
        if (request.url.path == '/rest/v1/tourism_circuits') {
          return _Reply(200, _circuitRow(state: 'unpublished'));
        }
        expect(request.url.path, '/rest/v1/rpc/save_tourism_circuit');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body.keys, {
          'p_circuit_id',
          'p_name',
          'p_description',
          'p_publication_state',
          'p_destination_ids',
          'p_create',
        });
        expect(body.containsKey('actor_id'), isFalse);
        expect(body.containsKey('role'), isFalse);
        return _Reply(
          200,
          _circuitRpcResponse(
            ids: List<String>.from(body['p_destination_ids'] as List),
          ),
        );
      };

      final circuit = TourismCircuit(
        id: _circuitId,
        name: 'North grouping',
        description: 'A geographic grouping',
        destinationIds: const [_destinationA, _destinationB],
        publicationState: TourismCircuitPublicationState.unpublished,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      final actor = const CircuitManagementActor(
        userId: _adminId,
        role: AppRole.administrator,
      );

      final created = await repository.create(circuit, actor: actor);
      final reordered = await repository.reorderDestinations(circuit.id, [
        _destinationB,
        _destinationA,
      ], actor: actor);

      expect(created.id, _circuitId);
      expect(created.destinationIds, [_destinationA, _destinationB]);
      expect(reordered.destinationIds, [_destinationB, _destinationA]);
      expect(
        httpClient.requests.where(
          (r) => r.url.path.endsWith('/save_tourism_circuit'),
        ),
        hasLength(2),
      );
    },
  );

  test(
    'client role checks reject owner or super admin before sending mutations',
    () async {
      final circuit = TourismCircuit(
        id: _circuitId,
        name: 'North grouping',
        description: 'A geographic grouping',
        destinationIds: const [_destinationA],
        publicationState: TourismCircuitPublicationState.unpublished,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      for (final role in [AppRole.establishmentOwner, AppRole.superAdmin]) {
        await expectLater(
          repository.create(
            circuit,
            actor: CircuitManagementActor(userId: _adminId, role: role),
          ),
          throwsA(
            isA<CircuitRepositoryException>().having(
              (error) => error.kind,
              'failure kind',
              CircuitRepositoryFailure.authorization,
            ),
          ),
        );
      }
      expect(httpClient.requests, isEmpty);
    },
  );

  test(
    'server authorization errors are not hidden as successful local storage',
    () async {
      httpClient.handler = (_) async => _Reply(403, {
        'code': '42501',
        'message': 'Tourism Office Administrator authorization is required',
        'details': null,
        'hint': null,
      });
      final circuit = TourismCircuit(
        id: _circuitId,
        name: 'North grouping',
        description: 'A geographic grouping',
        destinationIds: const [_destinationA],
        publicationState: TourismCircuitPublicationState.unpublished,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      await expectLater(
        repository.create(
          circuit,
          actor: const CircuitManagementActor(
            userId: _adminId,
            role: AppRole.administrator,
          ),
        ),
        throwsA(
          isA<CircuitRepositoryException>().having(
            (error) => error.kind,
            'failure kind',
            CircuitRepositoryFailure.authorization,
          ),
        ),
      );
    },
  );

  test(
    'malformed membership and timestamps are reported as invalid response',
    () async {
      httpClient.handler = (_) async => _Reply(200, [
        {..._circuitRow(), 'created_at': 'not-a-time'},
      ]);
      await expectLater(
        repository.listPublished(),
        throwsA(isA<CircuitRepositoryException>()),
      );
    },
  );
}

Map<String, dynamic> _circuitRow({String state = 'published'}) => {
  'id': _circuitId,
  'name': 'North grouping',
  'description': 'A geographic grouping',
  'publication_state': state,
  'created_by': _adminId,
  'updated_by': _adminId,
  'created_at': '2026-01-01T00:00:00Z',
  'updated_at': '2026-01-02T00:00:00Z',
  'tourism_circuit_destinations': [
    {'destination_id': _destinationB, 'position': 1},
    {'destination_id': _destinationA, 'position': 0},
  ],
};

Map<String, dynamic> _circuitRpcResponse({required List<String> ids}) => {
  'id': _circuitId,
  'name': 'North grouping',
  'description': 'A geographic grouping',
  'publication_state': 'unpublished',
  'created_by': _adminId,
  'updated_by': _adminId,
  'created_at': '2026-01-01T00:00:00Z',
  'updated_at': '2026-01-02T00:00:00Z',
  'destination_ids': ids,
};

Map<String, dynamic> _userJson() => {
  'id': _adminId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'admin@example.invalid',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-01-01T00:00:00Z',
};

String _jwt() {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': _adminId, 'role': 'authenticated', 'aud': 'authenticated', 'iat': now, 'exp': now + 3600})}.'
      '${base64Url.encode(utf8.encode('synthetic-signature')).replaceAll('=', '')}';
}

class _Reply {
  final int statusCode;
  final Object? body;
  const _Reply(this.statusCode, this.body);
}

typedef _Handler = Future<_Reply> Function(http.Request request);

class _MockHttpClient extends http.BaseClient {
  _Handler handler;
  final List<http.Request> requests = [];
  _MockHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final bytes = await baseRequest.finalize().toBytes();
    final request = http.Request(baseRequest.method, baseRequest.url)
      ..headers.addAll(baseRequest.headers)
      ..bodyBytes = bytes;
    requests.add(request);
    final response = await handler(request);
    return http.StreamedResponse(
      response.statusCode == 204 || response.body == null
          ? const Stream<List<int>>.empty()
          : Stream.value(utf8.encode(jsonEncode(response.body))),
      response.statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }
}
