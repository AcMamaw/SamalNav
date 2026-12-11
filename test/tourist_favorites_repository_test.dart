import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/services/tourist_favorites_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '10000000-0000-4000-8000-000000000001';
const _destinationId = '20000000-0000-4000-8000-000000000001';
const _favoriteId = '30000000-0000-4000-8000-000000000001';

void main() {
  late _MockClient httpClient;
  late SupabaseClient client;
  late SupabaseTouristFavoritesRepository repository;

  setUp(() async {
    httpClient = _MockClient((request) async {
      if (request.url.path == '/auth/v1/user') return _Response(200, _user());
      throw StateError('Unexpected ${request.method} ${request.url}');
    });
    client = SupabaseClient(
      'http://127.0.0.1:54321',
      'synthetic-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.setSession(
      'synthetic-refresh-token',
      accessToken: _jwt(),
    );
    httpClient.requests.clear();
    repository = SupabaseTouristFavoritesRepository(client);
  });

  tearDown(() async {
    await client.dispose();
    httpClient.close();
  });

  test(
    'fetch scopes rows to the authenticated user and preserves destination UUID',
    () async {
      httpClient.handler = (request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/rest/v1/favorites');
        expect(request.url.queryParameters['user_id'], 'eq.$_userId');
        expect(
          request.url.queryParameters['select'],
          contains('destination_id'),
        );
        return _Response(200, [
          {
            'id': _favoriteId,
            'destination_id': _destinationId,
            'place_name': 'Cove',
            'location': 'Samal',
            'category': 'Beach',
          },
          {
            'id': 'legacy',
            'destination_id': null,
            'place_name': 'Legacy',
            'location': '',
            'category': '',
          },
        ]);
      };

      final favorites = await repository.fetchCurrentUserFavorites();

      expect(favorites, hasLength(1));
      expect(favorites.single.destinationId, _destinationId);
      expect(favorites.single.rowId, _favoriteId);
    },
  );

  test(
    'add uses destination UUID and does not send rating or price snapshots',
    () async {
      httpClient.handler = (request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/rest/v1/favorites');
        expect(
          request.url.queryParameters['on_conflict'],
          'user_id,destination_id',
        );
        expect(
          request.headers['prefer'],
          contains('resolution=ignore-duplicates'),
        );
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['user_id'], _userId);
        expect(body['destination_id'], _destinationId);
        expect(body.keys, {
          'user_id',
          'destination_id',
          'place_name',
          'location',
          'category',
        });
        return const _Response(204, null);
      };

      await repository.add(_destination());
      expect(httpClient.requests, hasLength(1));
    },
  );

  test('remove filters by authenticated user and destination UUID', () async {
    httpClient.handler = (request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/rest/v1/favorites');
      expect(request.url.queryParameters['user_id'], 'eq.$_userId');
      expect(
        request.url.queryParameters['destination_id'],
        'eq.$_destinationId',
      );
      return const _Response(204, null);
    };

    await repository.remove(_destinationId);
  });

  test('add rejects fallback source and invalid UUID identity', () async {
    final fallback = DestinationRecord(
      id: 'fb-1',
      name: 'Fallback',
      location: 'Samal',
      lat: 7,
      lng: 125,
      category: 'Beach',
      rating: null,
      status: 'active',
      isVerified: false,
      source: DestinationRecordSource.fallback,
    );
    await expectLater(repository.add(fallback), throwsA(isA<ArgumentError>()));
    await expectLater(repository.remove('fb-1'), throwsA(isA<ArgumentError>()));
    expect(httpClient.requests, isEmpty);
  });
}

DestinationRecord _destination() => const DestinationRecord(
  id: _destinationId,
  name: 'Cove',
  location: 'Samal',
  lat: 7,
  lng: 125,
  category: 'Beach',
  rating: null,
  status: 'active',
  isVerified: false,
  source: DestinationRecordSource.database,
);

Map<String, dynamic> _user() => {
  'id': _userId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'tourist@example.invalid',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-01-01T00:00:00Z',
};

String _jwt() {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'sub': _userId, 'role': 'authenticated', 'aud': 'authenticated', 'iat': now, 'exp': now + 3600})}.${base64Url.encode(utf8.encode('synthetic-signature')).replaceAll('=', '')}';
}

class _Response {
  const _Response(this.status, this.body);
  final int status;
  final Object? body;
}

class _MockClient extends http.BaseClient {
  _MockClient(this.handler);
  Future<_Response> Function(http.Request request) handler;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = await request.finalize().toBytes();
    final copied = http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..bodyBytes = bytes;
    requests.add(copied);
    final response = await handler(copied);
    return http.StreamedResponse(
      response.status == 204 || response.body == null
          ? const Stream<List<int>>.empty()
          : Stream.value(utf8.encode(jsonEncode(response.body))),
      response.status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }
}
