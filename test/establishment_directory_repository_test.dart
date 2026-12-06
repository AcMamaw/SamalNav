import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:samal_nav/models/public_establishment_record.dart';
import 'package:samal_nav/services/establishment_directory_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _retrievedAt = DateTime.utc(2026, 12, 1);

PublicEstablishmentRecord _record({
  String id = 'est-1',
  String name = 'Island Inn',
  String? category = 'Accommodation',
  EstablishmentListingState publication = EstablishmentListingState.published,
  EstablishmentAccreditationState accreditation =
      EstablishmentAccreditationState.accredited,
  EstablishmentVerificationState verification =
      EstablishmentVerificationState.verified,
  EstablishmentActivityState activity = EstablishmentActivityState.active,
  String? phone = '09000000000',
}) => PublicEstablishmentRecord(
  id: id,
  name: name,
  category: category,
  address: 'Samal Island',
  publicPhone: phone,
  publicationState: publication,
  accreditationState: accreditation,
  verificationState: verification,
  activityState: activity,
  source: PublicEstablishmentSource.syntheticFixture,
  retrievedAt: _retrievedAt,
);

class _ExplicitTestPolicy implements EstablishmentQualificationPolicy {
  const _ExplicitTestPolicy();

  @override
  EstablishmentQualificationDecision qualify(PublicEstablishmentRecord r) {
    final facts = [
      r.publicationState,
      r.accreditationState,
      r.verificationState,
      r.activityState,
    ];
    if (facts.any((fact) => fact.toString().endsWith('.unknown'))) {
      return const EstablishmentQualificationDecision(
        EstablishmentQualificationStatus.unknown,
        'Synthetic fixture lacks qualification evidence.',
      );
    }
    final eligible =
        r.publicationState == EstablishmentListingState.published &&
        r.accreditationState == EstablishmentAccreditationState.accredited &&
        r.verificationState == EstablishmentVerificationState.verified &&
        r.activityState == EstablishmentActivityState.active;
    return EstablishmentQualificationDecision(
      eligible
          ? EstablishmentQualificationStatus.eligible
          : EstablishmentQualificationStatus.ineligible,
      eligible ? 'Synthetic test policy accepted record.' : 'Not eligible.',
    );
  }
}

class _AlwaysEligibleTestPolicy implements EstablishmentQualificationPolicy {
  const _AlwaysEligibleTestPolicy();

  @override
  EstablishmentQualificationDecision qualify(PublicEstablishmentRecord r) =>
      const EstablishmentQualificationDecision(
        EstablishmentQualificationStatus.eligible,
        'synthetic permissive test policy',
      );
}

void main() {
  group('Establishment directory qualification', () {
    test(
      'policy cannot override explicitly unpublished or unaccredited states',
      () async {
        final repository = InMemoryEstablishmentDirectoryRepository(
          qualificationPolicy: const _AlwaysEligibleTestPolicy(),
          records: [
            _record(publication: EstablishmentListingState.unpublished),
            _record(
              id: 'est-2',
              accreditation: EstablishmentAccreditationState.notAccredited,
            ),
          ],
        );

        expect((await repository.listEligible()).establishments, isEmpty);
      },
    );

    test(
      'default qualification fails closed on unknown policy evidence',
      () async {
        final repository = InMemoryEstablishmentDirectoryRepository(
          records: [_record()],
        );

        final result = await repository.listEligible();

        expect(result.establishments, isEmpty);
        expect(result.unresolvedEligibilityCount, 1);
      },
    );

    test(
      'explicit policy excludes unpublished and unaccredited entries',
      () async {
        final repository = InMemoryEstablishmentDirectoryRepository(
          qualificationPolicy: const _ExplicitTestPolicy(),
          clock: () => _retrievedAt,
          records: [
            _record(),
            _record(
              id: 'est-2',
              name: 'Unpublished Inn',
              publication: EstablishmentListingState.unpublished,
            ),
            _record(
              id: 'est-3',
              name: 'Unknown Inn',
              accreditation: EstablishmentAccreditationState.unknown,
            ),
          ],
        );

        final result = await repository.listEligible();

        expect(result.establishments.map((item) => item.id), ['est-1']);
        expect(result.unresolvedEligibilityCount, 1);
        expect(result.retrievedAt, _retrievedAt);
        expect(result.establishments.single.retrievedAt, _retrievedAt);
      },
    );

    test(
      'search and category filters apply only to eligible listings',
      () async {
        final repository = InMemoryEstablishmentDirectoryRepository(
          qualificationPolicy: const _ExplicitTestPolicy(),
          records: [
            _record(),
            _record(id: 'est-2', name: 'Seafood Place', category: 'Dining'),
          ],
        );

        expect(
          (await repository.listEligible(
            search: 'island',
          )).establishments.single.id,
          'est-1',
        );
        expect(
          (await repository.listEligible(
            category: 'Dining',
          )).establishments.single.id,
          'est-2',
        );
      },
    );

    test('public record has no owner identity and omits absent contact', () {
      final record = _record(phone: null);
      expect(record.publicPhone, isNull);
      expect(record.toString(), isNot(contains('ownerId')));
    });

    test('Supabase projection excludes owner and private data fields', () {
      final columns = SupabaseEstablishmentDirectoryRepository.publicProjection
          .split(',');
      expect(columns, containsAll(['id', 'name', 'description', 'address']));
      expect(columns, contains('is_verified'));
      expect(columns, isNot(contains('contact_phone')));
      expect(columns, isNot(contains('owner_id')));
      expect(columns, isNot(contains('email')));
      expect(columns, isNot(contains('accreditation_document')));
      expect(columns, isNot(contains('reservations')));
      expect(columns, isNot(contains('payments')));
    });

    test(
      'Supabase reader pages with a narrow public projection and fails closed',
      () async {
        final rows = [
          {'id': 'est-1', 'name': 'One', 'is_verified': true},
          {'id': 'est-2', 'name': 'Two', 'is_verified': true},
        ];
        late final _MockHttpClient httpClient;
        httpClient = _MockHttpClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/rest/v1/public_establishments');
          expect(
            request.url.queryParameters['select'],
            SupabaseEstablishmentDirectoryRepository.publicProjection,
          );
          expect(request.url.queryParameters['order'], startsWith('id.asc'));
          if (httpClient.requests.length > rows.length) {
            return const _Reply(200, []);
          }
          return _Reply(200, [rows[httpClient.requests.length - 1]]);
        });
        final client = SupabaseClient(
          'http://127.0.0.1:54321',
          'synthetic-anon-key',
          httpClient: httpClient,
        );
        addTearDown(() async {
          await client.dispose();
          httpClient.close();
        });
        final repository = SupabaseEstablishmentDirectoryRepository(
          client: client,
          pageSize: 1,
          clock: () => _retrievedAt,
        );

        final result = await repository.listEligible();

        expect(httpClient.requests, hasLength(3));
        expect(result.establishments, isEmpty);
        expect(result.unresolvedEligibilityCount, 2);
        expect(result.retrievedAt, _retrievedAt);
      },
    );

    test(
      'Supabase authorization errors remain explicit repository failures',
      () async {
        final httpClient = _MockHttpClient(
          (_) async => _Reply(403, {
            'code': '42501',
            'message': 'permission denied',
            'details': null,
            'hint': null,
          }),
        );
        final client = SupabaseClient(
          'http://127.0.0.1:54321',
          'synthetic-anon-key',
          httpClient: httpClient,
        );
        addTearDown(() async {
          await client.dispose();
          httpClient.close();
        });
        final repository = SupabaseEstablishmentDirectoryRepository(
          client: client,
        );

        await expectLater(
          repository.listEligible(),
          throwsA(
            isA<EstablishmentDirectoryException>().having(
              (error) => error.kind,
              'kind',
              EstablishmentDirectoryFailureKind.authorization,
            ),
          ),
        );
      },
    );

    test('unconfigured production source is explicitly unavailable', () async {
      const repository = UnconfiguredEstablishmentDirectoryRepository();
      await expectLater(
        repository.listEligible(),
        throwsA(isA<EstablishmentDirectoryException>()),
      );
    });
  });
}

typedef _Handler = Future<_Reply> Function(http.Request request);

class _Reply {
  final int statusCode;
  final Object? body;
  const _Reply(this.statusCode, this.body);
}

class _MockHttpClient extends http.BaseClient {
  final _Handler handler;
  final List<http.Request> requests = [];
  _MockHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = http.Request(baseRequest.method, baseRequest.url)
      ..headers.addAll(baseRequest.headers);
    requests.add(request);
    final response = await handler(request);
    return http.StreamedResponse(
      response.body == null
          ? const Stream<List<int>>.empty()
          : Stream.value(utf8.encode(jsonEncode(response.body))),
      response.statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }
}
