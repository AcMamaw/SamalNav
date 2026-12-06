import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/models/draft_persistence_status.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/services/itinerary_draft_repository.dart';
import 'package:samal_nav/services/local_itinerary_draft_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _touristId = '10000000-0000-4000-8000-000000000001';
const _otherTouristId = '10000000-0000-4000-8000-000000000002';
const _draftId = '20000000-0000-4000-8000-000000000001';
const _reservationId = '30000000-0000-4000-8000-000000000001';
const _circuitId = '40000000-0000-4000-8000-000000000001';

void main() {
  late _MockHttpClient httpClient;
  late SupabaseClient client;
  late SupabaseItineraryDraftRepository repository;

  setUp(() async {
    httpClient = _MockHttpClient((request) async {
      if (request.url.path == '/auth/v1/user') {
        return _Reply(200, _userJson(_touristId));
      }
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
      accessToken: _jwt(_touristId),
    );
    httpClient.requests.clear();
    repository = SupabaseItineraryDraftRepository(client: client);
  });

  tearDown(() async {
    await client.dispose();
    httpClient.close();
  });

  test(
    'creates an authenticated server draft through the atomic RPC',
    () async {
      httpClient.handler = (request) async {
        expect(request.url.path, '/rest/v1/rpc/save_itinerary_draft');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['p_draft_id'], _draftId);
        expect(body['p_expected_version'], 0);
        expect(body.containsKey('p_tourist_id'), isFalse);
        final payload = Map<String, dynamic>.from(
          body['p_draft_payload'] as Map,
        );
        expect(payload['id'], _draftId);
        expect(payload['method'], 'manualSelection');
        expect(payload['preBookedReservations'], hasLength(1));
        expect(
          (payload['preBookedReservations'] as List).single['id'],
          _reservationId,
        );
        return _Reply(
          200,
          _row(
            draft: ItineraryDraftJsonCodec.encode(_draftWithReservation()),
            version: 1,
          ),
        );
      };

      final stored = await repository.save(_draftWithReservation());

      expect(stored.status, DraftPersistenceStatus.savedToServer);
      expect(stored.touristId, _touristId);
      expect(stored.version, 1);
      expect(stored.draft.preBookedReservations.single.id, _reservationId);
    },
  );

  test(
    'updates with the last observed version and preserves circuit provenance',
    () async {
      final circuitDraft = ItineraryDraft.newCircuit(
        trip: TripConfiguration(durationDays: 1, availableHoursPerDay: 8),
        stops: const [],
        selectedCircuits: const [
          CircuitReference(id: _circuitId, name: 'North'),
        ],
        now: DateTime.utc(2026, 1, 1),
      );
      // Use a stable fixture ID so the fake service response is easy to inspect.
      final draft = ItineraryDraft(
        id: _draftId,
        method: circuitDraft.method,
        stage: circuitDraft.stage,
        createdAt: circuitDraft.createdAt,
        updatedAt: circuitDraft.updatedAt,
        trip: circuitDraft.trip,
        stops: circuitDraft.stops,
        selectedCircuits: circuitDraft.selectedCircuits,
      );
      httpClient.handler = (request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['p_expected_version'], 4);
        expect(body['p_draft_payload']['selectedCircuits'], hasLength(1));
        return _Reply(
          200,
          _row(draft: ItineraryDraftJsonCodec.encode(draft), version: 5),
        );
      };

      final saved = await repository.save(draft, expectedVersion: 4);

      expect(saved.version, 5);
      expect(saved.draft.method, PlanningMethod.circuitBased);
      expect(saved.draft.selectedCircuits.single.id, _circuitId);
    },
  );

  test(
    'list and restore use the authenticated owner filter and shared codec',
    () async {
      final draft = _draftWithReservation();
      httpClient.handler = (request) async {
        expect(request.url.path, '/rest/v1/itinerary_drafts');
        expect(request.url.queryParameters['tourist_id'], 'eq.$_touristId');
        return _Reply(200, [
          _row(draft: ItineraryDraftJsonCodec.encode(draft), version: 3),
        ]);
      };

      final drafts = await repository.listMine();

      expect(drafts, hasLength(1));
      expect(drafts.single.version, 3);
      expect(
        drafts.single.draft.preBookedReservations.single.id,
        _reservationId,
      );
    },
  );

  test(
    'an unavailable or cross-account draft is not treated as a saved draft',
    () async {
      httpClient.handler = (_) async => const _Reply(200, null);
      expect(await repository.getMine(_draftId), isNull);

      httpClient.handler = (request) async {
        expect(request.url.queryParameters['tourist_id'], 'eq.$_touristId');
        return _Reply(
          200,
          _row(
            touristId: _otherTouristId,
            draft: ItineraryDraftJsonCodec.encode(_draftWithReservation()),
          ),
        );
      };
      await expectLater(
        repository.getMine(_draftId),
        throwsA(
          isA<ServerDraftException>().having(
            (error) => error.kind,
            'failure kind',
            ServerDraftFailureKind.invalidResponse,
          ),
        ),
      );
    },
  );

  test(
    'server version conflicts are explicit and never retried as last-write-wins',
    () async {
      httpClient.handler = (_) async => _Reply(409, {
        'code': '40001',
        'message': 'Draft version conflict; reload before saving',
        'details': null,
        'hint': null,
      });

      await expectLater(
        repository.save(_draftWithReservation(), expectedVersion: 2),
        throwsA(
          isA<ServerDraftException>().having(
            (error) => error.kind,
            'failure kind',
            ServerDraftFailureKind.conflict,
          ),
        ),
      );
      expect(httpClient.requests, hasLength(1));
    },
  );

  test('removal sends expected version through owner-derived RPC', () async {
    httpClient.handler = (request) async {
      expect(request.url.path, '/rest/v1/rpc/remove_itinerary_draft');
      expect(jsonDecode(request.body), {
        'p_draft_id': _draftId,
        'p_expected_version': 7,
      });
      expect(request.body.contains('tourist_id'), isFalse);
      return const _Reply(204, null);
    };

    await repository.remove(_draftId, expectedVersion: 7);
    expect(httpClient.requests, hasLength(1));
  });

  test(
    'unauthenticated guest drafts are never uploaded or assigned an owner',
    () async {
      final unauthenticated = SupabaseClient(
        'http://127.0.0.1:54321',
        'synthetic-anon-key',
        httpClient: httpClient,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(unauthenticated.dispose);
      final guestRepository = SupabaseItineraryDraftRepository(
        client: unauthenticated,
      );

      await expectLater(
        guestRepository.save(_draftWithReservation()),
        throwsA(
          isA<ServerDraftException>().having(
            (error) => error.kind,
            'failure kind',
            ServerDraftFailureKind.authentication,
          ),
        ),
      );
      expect(httpClient.requests, isEmpty);
    },
  );

  test(
    'network failure reports server unavailable, not a successful local save',
    () async {
      httpClient.handler = (_) async => throw http.ClientException('offline');

      await expectLater(
        repository.save(_draftWithReservation()),
        throwsA(
          isA<ServerDraftException>()
              .having(
                (error) => error.kind,
                'failure kind',
                ServerDraftFailureKind.network,
              )
              .having(
                (error) => error.status,
                'status',
                DraftPersistenceStatus.serverUnavailable,
              ),
        ),
      );
    },
  );

  test(
    'legacy codec restores absent optional fields using existing behavior',
    () {
      final legacy = ItineraryDraftJsonCodec.encode(_draftWithReservation())
        ..remove('selectedCircuits')
        ..remove('preBookedReservations');
      final restored = ItineraryDraftJsonCodec.decode(legacy, version: 1);
      expect(restored.selectedCircuits, isEmpty);
      expect(restored.preBookedReservations, isEmpty);
    },
  );
}

ItineraryDraft _draftWithReservation() {
  final draft = ItineraryDraft.newManual(
    trip: TripConfiguration(durationDays: 1, availableHoursPerDay: 8),
    stops: const [],
    now: DateTime.utc(2026, 1, 1),
  ).transitionTo(DraftStage.selecting).transitionTo(DraftStage.draftReview);
  final withReservation = draft.withPreBookedReservations([
    PreBookedReservation(
      id: _reservationId,
      type: PreBookedReservationType.dining,
      nameSnapshot: 'Tourist entered dinner',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
  ]);
  return ItineraryDraft(
    id: _draftId,
    method: withReservation.method,
    stage: withReservation.stage,
    createdAt: withReservation.createdAt,
    updatedAt: withReservation.updatedAt,
    trip: withReservation.trip,
    stops: withReservation.stops,
    preBookedReservations: withReservation.preBookedReservations,
  );
}

Map<String, dynamic> _row({
  String touristId = _touristId,
  required Map<String, Object?> draft,
  int version = 1,
}) => {
  'id': _draftId,
  'tourist_id': touristId,
  'planning_method': draft['method'],
  'serialization_version': 1,
  'draft_payload': draft,
  'version': version,
  'created_at': '2026-01-01T00:00:00Z',
  'updated_at': '2026-01-01T00:00:00Z',
};

Map<String, dynamic> _userJson(String id) => {
  'id': id,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'tourist@example.invalid',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-01-01T00:00:00Z',
};

String _jwt(String subject) {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': subject, 'role': 'authenticated', 'aud': 'authenticated', 'iat': now, 'exp': now + 3600})}.'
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
