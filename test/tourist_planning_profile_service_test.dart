import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/models/tourist_planning_profile.dart';
import 'package:samal_nav/services/tourist_planning_profile_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '9a45a12c-20a2-4a1d-b67a-1713b4f8d9bc';
const _profileId = '2f16d423-e5d3-4e2f-9fa9-85a7bb2ca504';
const _otherUserId = 'af346923-d4e5-4a55-9037-cb0eddf07fd0';

void main() {
  late _MockHttpClient httpClient;
  late SupabaseClient supabase;
  late TouristPlanningProfileService service;

  setUp(() async {
    httpClient = _MockHttpClient((request) async {
      if (request.url.path == '/auth/v1/user') {
        return _Reply(200, _userJson());
      }
      throw StateError('Unexpected local mock request path.');
    });
    supabase = SupabaseClient(
      'http://127.0.0.1:54321',
      'test-anon-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await supabase.auth.setSession(
      'test-refresh-token',
      accessToken: _testJwt(),
    );
    httpClient.clearRequests();
    service = TouristPlanningProfileService(client: supabase);
  });

  tearDown(() async {
    await supabase.dispose();
    httpClient.close();
  });

  test(
    'fetch returns only the session user profile and parses database fields',
    () async {
      httpClient.handler = (_) async => _Reply(200, [_profileJson()]);

      final snapshot = await service.fetchCurrent();

      expect(snapshot, isNotNull);
      expect(snapshot!.profile.id, _profileId);
      expect(snapshot.profile.userId, _userId);
      expect(snapshot.profile.budgetMin, 0.0);
      expect(snapshot.profile.budgetMax, 5000.0);
      expect(snapshot.profile.availableHoursPerDay, 9);
      expect(snapshot.profile.tripDurationDays, 1);
      expect(snapshot.profile.preferredCategories, isEmpty);
      expect(snapshot.profile.currentLat, isNull);
      expect(snapshot.profile.currentLng, isNull);
      expect(snapshot.profile.travelMode, 'walking');
      expect(
        snapshot.profile.createdAt,
        DateTime.parse('2026-03-12T08:30:00Z'),
      );
      expect(snapshot.profile.numberOfTourists, 1);
      expect(snapshot.profile.childrenCount, 0);
      expect(snapshot.profile.eldersCount, 0);
      expect(snapshot.preferencesConfirmed, isFalse);

      final request = httpClient.requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/rest/v1/tourist_details');
      expect(request.url.queryParameters['user_id'], 'eq.$_userId');
    },
  );

  test('profile mode accepts explicit JSON null but not missing or empty', () {
    final nullProfile = TouristPlanningProfile.fromJson(
      _profileJson(travelMode: null),
    );
    expect(nullProfile.travelMode, isNull);
    expect(nullProfile.toJson().containsKey('travel_mode'), isTrue);
    expect(nullProfile.toJson()['travel_mode'], isNull);

    final missingMode = _profileJson()..remove('travel_mode');
    expect(
      () => TouristPlanningProfile.fromJson(missingMode),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => TouristPlanningProfile.fromJson(_profileJson(travelMode: '')),
      throwsA(isA<FormatException>()),
    );
  });

  test('missing or malformed confirmation fields deserialize unconfirmed', () {
    final missing = _profileJson()
      ..remove('preferences_confirmed')
      ..remove('preferences_confirmed_at');
    expect(
      TouristPlanningProfile.fromJson(missing).preferencesConfirmed,
      isFalse,
    );
    expect(
      TouristPlanningProfile.fromJson(missing).preferencesConfirmedAt,
      isNull,
    );

    final malformed = _profileJson(
      preferencesConfirmed: true,
      preferencesConfirmedAt: 'not-a-timestamp',
    );
    final profile = TouristPlanningProfile.fromJson(malformed);
    expect(profile.preferencesConfirmed, isFalse);
    expect(profile.preferencesConfirmedAt, isNull);

    final inconsistent = _profileJson(
      preferencesConfirmed: false,
      preferencesConfirmedAt: '2026-11-29T09:00:00Z',
    );
    expect(
      TouristPlanningProfile.fromJson(inconsistent).preferencesConfirmed,
      isFalse,
    );
  });

  test(
    'null and empty arrays remain unconfirmed unless explicitly confirmed',
    () {
      final nullArray = _profileJson(
        preferencesConfirmed: false,
        preferencesConfirmedAt: null,
      );
      nullArray['preferred_categories'] = null;
      expect(
        TouristPlanningProfile.fromJson(nullArray).preferencesConfirmed,
        isFalse,
      );

      final nullArrayWithConfirmationFields = _profileJson(
        preferredCategories: null,
        preferencesConfirmed: true,
        preferencesConfirmedAt: '2026-11-29T09:00:00Z',
      );
      expect(
        TouristPlanningProfile.fromJson(
          nullArrayWithConfirmationFields,
        ).preferencesConfirmed,
        isFalse,
      );

      final emptyUnconfirmed = _profileJson(
        preferencesConfirmed: false,
        preferencesConfirmedAt: null,
      );
      expect(
        TouristPlanningProfile.fromJson(emptyUnconfirmed).preferencesConfirmed,
        isFalse,
      );

      final confirmedEmpty = _profileJson(
        preferencesConfirmed: true,
        preferencesConfirmedAt: '2026-11-29T09:00:00Z',
      );
      final confirmed = TouristPlanningProfile.fromJson(confirmedEmpty);
      expect(confirmed.preferencesConfirmed, isTrue);
      expect(confirmed.preferencesConfirmedAt, DateTime.utc(2026, 11, 29, 9));

      final selectedButUnconfirmed = TouristPlanningProfile.fromJson(
        _profileJson(
          preferredCategories: <String>['unverified-category'],
          preferencesConfirmed: true,
          preferencesConfirmedAt: '2026-11-29T09:00:00Z',
        ),
      );
      expect(selectedButUnconfirmed.preferencesConfirmed, isFalse);
      expect(selectedButUnconfirmed.preferencesConfirmedAt, isNull);
    },
  );

  test(
    'editable profile serialization omits server-controlled confirmation',
    () {
      final profile = TouristPlanningProfile.fromJson(
        _profileJson(
          preferencesConfirmed: true,
          preferencesConfirmedAt: '2026-11-29T09:00:00Z',
        ),
      );
      expect(profile.toJson().containsKey('preferences_confirmed'), isFalse);
      expect(profile.toJson().containsKey('preferences_confirmed_at'), isFalse);
    },
  );

  test(
    'fetch returns null for an empty result, not for request errors',
    () async {
      httpClient.handler = (_) async => _Reply(200, []);

      expect(await service.fetchCurrent(), isNull);
      expect(httpClient.requests.single.method, 'GET');
    },
  );

  test('create inserts only the session-derived user_id', () async {
    var getCount = 0;
    httpClient.handler = (request) async {
      if (request.method == 'GET') {
        getCount++;
        return _Reply(200, []);
      }
      if (request.method == 'POST') {
        return _Reply(201, _profileJson());
      }
      throw StateError('Unexpected local mock request method.');
    };

    final snapshot = await service.createIfMissing();

    expect(snapshot.profile.userId, _userId);
    expect(snapshot.preferencesConfirmed, isFalse);
    expect(getCount, 1);
    final insert = httpClient.requests.last;
    expect(insert.method, 'POST');
    expect(insert.url.path, '/rest/v1/tourist_details');
    expect(jsonDecode(insert.body), {'user_id': _userId});
  });

  test(
    'create reloads the profile after a duplicate user_id response',
    () async {
      var getCount = 0;
      httpClient.handler = (request) async {
        if (request.method == 'GET') {
          getCount++;
          return _Reply(200, getCount == 1 ? [] : [_profileJson()]);
        }
        if (request.method == 'POST') {
          return _Reply(409, {
            'code': '23505',
            'message': 'duplicate key value violates unique constraint',
            'details': null,
            'hint': null,
          });
        }
        throw StateError('Unexpected local mock request method.');
      };

      final snapshot = await service.createIfMissing();

      expect(snapshot.profile.id, _profileId);
      expect(snapshot.preferencesConfirmed, isFalse);
      expect(getCount, 2);
      expect(httpClient.requests.map((request) => request.method), [
        'GET',
        'POST',
        'GET',
      ]);
    },
  );

  test(
    'update writes editable fields through the authenticated owner filter',
    () async {
      httpClient.handler = (_) async => _Reply(
        200,
        _profileJson(
          preferencesConfirmed: true,
          preferencesConfirmedAt: '2026-11-29T09:00:00Z',
        ),
      );

      final snapshot = await service.updateCurrent(
        _profile(),
        policy: _testPolicy(),
      );

      expect(snapshot.profile.userId, _userId);
      expect(snapshot.preferencesConfirmed, isTrue);
      final request = httpClient.requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.path, '/rest/v1/tourist_details');
      expect(request.url.queryParameters['user_id'], 'eq.$_userId');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['budget_min'], 0.0);
      expect(body['budget_max'], 5000.0);
      expect(body.containsKey('travel_mode'), isFalse);
      expect(body.containsKey('preferences_confirmed'), isFalse);
      expect(body.containsKey('preferences_confirmed_at'), isFalse);
      expect(body.containsKey('user_id'), isFalse);
      expect(body.containsKey('id'), isFalse);
    },
  );

  test(
    'explicit no-preference confirmation invokes zero-argument RPC then reloads',
    () async {
      httpClient.handler = (request) async {
        if (request.url.path ==
            '/rest/v1/rpc/confirm_no_category_preferences') {
          return _Reply(204, null);
        }
        if (request.method == 'GET') {
          return _Reply(200, [
            _profileJson(
              preferredCategories: <String>[],
              preferencesConfirmed: true,
              preferencesConfirmedAt: '2026-11-29T09:00:00Z',
            ),
          ]);
        }
        throw StateError('Unexpected confirmation request.');
      };

      final snapshot = await service.confirmNoCategoryPreferences();

      expect(snapshot.preferencesConfirmed, isTrue);
      expect(snapshot.profile.preferredCategories, isEmpty);
      expect(
        snapshot.preferencesConfirmedAt,
        DateTime.parse('2026-11-29T09:00:00Z'),
      );
      expect(httpClient.requests, hasLength(2));
      final rpc = httpClient.requests.first;
      expect(rpc.method, 'POST');
      expect(rpc.url.path, '/rest/v1/rpc/confirm_no_category_preferences');
      // Supabase/PostgREST serializes the zero-argument RPC body as JSON null.
      // Empty-object and omitted-body transports are also valid zero-arg forms.
      expect(rpc.body.trim(), anyOf(isEmpty, 'null', '{}'));
      expect(rpc.body, isNot(contains(_userId)));
      expect(rpc.body, isNot(contains('preferred_categories')));
      expect(httpClient.requests.last.method, 'GET');
      expect(httpClient.requests.last.url.path, '/rest/v1/tourist_details');
    },
  );

  test(
    'failed confirmation RPC does not reload or return a confirmed snapshot',
    () async {
      httpClient.handler = (_) async => _Reply(403, {
        'code': '42501',
        'message': 'permission denied',
        'details': null,
        'hint': null,
      });

      await expectLater(
        service.confirmNoCategoryPreferences(),
        throwsA(isA<TouristPlanningProfileStorageException>()),
      );
      expect(httpClient.requests, hasLength(1));
      expect(
        httpClient.requests.single.url.path,
        '/rest/v1/rpc/confirm_no_category_preferences',
      );
    },
  );

  test(
    'successful confirmation with failed reload is reported as unverified',
    () async {
      httpClient.handler = (request) async {
        if (request.url.path ==
            '/rest/v1/rpc/confirm_no_category_preferences') {
          return _Reply(204, null);
        }
        if (request.method == 'GET') return _Reply(503, {'message': 'offline'});
        throw StateError('Unexpected confirmation request.');
      };

      await expectLater(
        service.confirmNoCategoryPreferences(),
        throwsA(
          isA<TouristPlanningProfileConfirmationUnverifiedException>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('Confirmation may have been saved'),
              isNot(contains('was not saved')),
              isNot(contains('last saved profile is unchanged')),
            ),
          ),
        ),
      );
      expect(httpClient.requests, hasLength(greaterThanOrEqualTo(2)));
      expect(httpClient.requests.first.method, 'POST');
      expect(httpClient.requests.last.method, 'GET');
      expect(
        httpClient.requests.skip(1).every((request) => request.method == 'GET'),
        isTrue,
      );
    },
  );

  test(
    'empty preference array without persisted confirmation is rejected',
    () async {
      httpClient.handler = (request) async {
        if (request.url.path ==
            '/rest/v1/rpc/confirm_no_category_preferences') {
          return _Reply(204, null);
        }
        return _Reply(200, [_profileJson(preferredCategories: <String>[])]);
      };

      await expectLater(
        service.confirmNoCategoryPreferences(),
        throwsA(isA<TouristPlanningProfileConfirmationUnverifiedException>()),
      );
    },
  );

  test(
    'unrelated updates preserve canonical, legacy, unknown, and historical values',
    () async {
      for (final rawValue in [
        'walking',
        'bicycle',
        'motorcycle',
        'car',
        'public transportation',
        'publicTransportation',
        'public_transportation',
        'jeepney',
        'tricycle',
        'multicab',
        'van',
        'bus',
        'ferry',
        'boat',
        'retired_local_mode',
        'inactive_historical_mode',
      ]) {
        httpClient.clearRequests();
        httpClient.handler = (request) async {
          if (request.method == 'GET') {
            return _Reply(200, [_profileJson(travelMode: rawValue)]);
          }
          if (request.method == 'PATCH') {
            return _Reply(200, _profileJson(travelMode: rawValue));
          }
          throw StateError('Unexpected request method: ${request.method}');
        };

        final loaded = (await service.fetchCurrent())!;
        expect(loaded.profile.travelMode, rawValue);
        final updated = await service.updateCurrent(
          loaded.profile,
          policy: _testPolicy(supportedTravelModes: {rawValue}),
        );
        expect(updated.profile.travelMode, rawValue);
        final patch = httpClient.requests.last;
        expect(patch.method, 'PATCH');
        expect(
          (jsonDecode(patch.body) as Map<String, dynamic>).containsKey(
            'travel_mode',
          ),
          isFalse,
        );
      }
    },
  );

  test('nullable local mode never becomes a remote null write', () async {
    httpClient.handler = (request) async {
      if (request.method == 'PATCH') return _Reply(200, _profileJson());
      throw StateError('Unexpected local mock request method.');
    };

    final profile = TouristPlanningProfile.fromJson(
      _profileJson(travelMode: null),
    );
    final saved = await service.updateCurrent(profile, policy: _testPolicy());

    final body = jsonDecode(httpClient.requests.single.body) as Map;
    expect(body.containsKey('travel_mode'), isFalse);
    expect(saved.profile.travelMode, 'walking');
    expect(saved.preferencesConfirmed, isFalse);
  });

  test('update distinguishes storage and network failures', () async {
    httpClient.handler = (_) async => _Reply(403, {
      'code': '42501',
      'message': 'permission denied by row-level security policy',
      'details': null,
      'hint': null,
    });
    await expectLater(
      service.updateCurrent(_profile(), policy: _testPolicy()),
      throwsA(isA<TouristPlanningProfileStorageException>()),
    );

    httpClient.clearRequests();
    httpClient.handler = (_) async =>
        throw const SocketException('Synthetic transport failure.');
    await expectLater(
      service.updateCurrent(_profile(), policy: _testPolicy()),
      throwsA(isA<TouristPlanningProfileNetworkException>()),
    );
  });

  test('update rejects another user before sending an HTTP request', () async {
    final profile = _profile(userId: _otherUserId);

    await expectLater(
      service.updateCurrent(profile, policy: _testPolicy()),
      throwsA(isA<TouristPlanningProfileServiceException>()),
    );
    expect(httpClient.requests, isEmpty);
  });

  test('unauthenticated access throws without an HTTP request', () async {
    final unauthenticatedClient = SupabaseClient(
      'http://127.0.0.1:54321',
      'test-anon-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(unauthenticatedClient.dispose);
    final unauthenticatedService = TouristPlanningProfileService(
      client: unauthenticatedClient,
    );

    await expectLater(
      unauthenticatedService.fetchCurrent(),
      throwsA(isA<TouristPlanningProfileAuthenticationException>()),
    );
    expect(httpClient.requests, isEmpty);
  });

  test('unauthenticated no-preference confirmation sends no RPC', () async {
    final unauthenticatedClient = SupabaseClient(
      'http://127.0.0.1:54321',
      'test-anon-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(unauthenticatedClient.dispose);
    final unauthenticatedService = TouristPlanningProfileService(
      client: unauthenticatedClient,
    );

    await expectLater(
      unauthenticatedService.confirmNoCategoryPreferences(),
      throwsA(isA<TouristPlanningProfileAuthenticationException>()),
    );
    expect(httpClient.requests, isEmpty);
  });

  test(
    'RLS or permission errors propagate instead of becoming no profile',
    () async {
      httpClient.handler = (_) async => _Reply(403, {
        'code': '42501',
        'message': 'permission denied by row-level security policy',
        'details': null,
        'hint': null,
      });

      await expectLater(
        service.fetchCurrent(),
        throwsA(isA<PostgrestException>()),
      );
      expect(httpClient.requests.single.method, 'GET');
    },
  );

  test('network errors propagate instead of becoming no profile', () async {
    httpClient.handler = (_) async =>
        throw const SocketException('Synthetic transport failure.');

    await expectLater(service.fetchCurrent(), throwsA(isA<SocketException>()));
    expect(httpClient.requests, isNotEmpty);
    expect(
      httpClient.requests.every((request) => request.method == 'GET'),
      isTrue,
    );
  });
}

TouristPlanningProfileValidationPolicy _testPolicy({
  Set<String> supportedTravelModes = const {'walking'},
}) => TouristPlanningProfileValidationPolicy(
  // Synthetic values for this test fixture only; these are not project
  // validation decisions or deployed category/travel-mode values.
  maximumHoursPerDay: 24,
  maximumTripDays: 30,
  validCategoryCodes: {'test-category'},
  supportedTravelModes: supportedTravelModes,
);

TouristPlanningProfile _profile({String userId = _userId}) =>
    TouristPlanningProfile.fromJson(_profileJson(userId: userId));

Map<String, dynamic> _profileJson({
  String userId = _userId,
  Object? travelMode = 'walking',
  Object? preferredCategories = const <String>[],
  bool preferencesConfirmed = false,
  Object? preferencesConfirmedAt,
}) => {
  'id': _profileId,
  'user_id': userId,
  'budget_min': 0,
  'budget_max': 5000,
  'available_hours_per_day': 9,
  'trip_duration_days': 1,
  'preferred_categories': preferredCategories,
  'current_lat': null,
  'current_lng': null,
  'travel_mode': travelMode,
  'created_at': '2026-03-12T08:30:00Z',
  'number_of_tourists': 1,
  'children_count': 0,
  'elders_count': 0,
  'preferences_confirmed': preferencesConfirmed,
  'preferences_confirmed_at': preferencesConfirmedAt,
};

Map<String, dynamic> _userJson() => {
  'id': _userId,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'synthetic-user@example.invalid',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-03-12T08:00:00Z',
};

String _testJwt() {
  String encode(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final signature = base64Url
      .encode(utf8.encode('synthetic-test-signature'))
      .replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': _userId, 'role': 'authenticated', 'aud': 'authenticated', 'iat': now, 'exp': now + 3600})}.$signature';
}

class _Reply {
  final int statusCode;
  final Object? body;

  const _Reply(this.statusCode, this.body);
}

typedef _RequestHandler = Future<_Reply> Function(http.Request request);

class _MockHttpClient extends http.BaseClient {
  _RequestHandler handler;
  final List<http.Request> requests = [];

  _MockHttpClient(this.handler);

  void clearRequests() => requests.clear();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final bytes = await baseRequest.finalize().toBytes();
    final request = http.Request(baseRequest.method, baseRequest.url)
      ..headers.addAll(baseRequest.headers)
      ..bodyBytes = bytes;
    requests.add(request);
    final reply = await handler(request);
    final responseBody = reply.statusCode == 204 || reply.body == null
        ? const Stream<List<int>>.empty()
        : Stream.value(utf8.encode(jsonEncode(reply.body)));
    return http.StreamedResponse(
      responseBody,
      reply.statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }
}
