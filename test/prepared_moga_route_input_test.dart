import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/cars_weather_osrm_evidence_adapter.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/price_info.dart';

void main() {
  final assessedAt = DateTime.utc(2026, 12, 8, 4);
  final date = DateTime.utc(2026, 12, 10);
  final coords = <String, TravelCoordinate>{
    'O': const TravelCoordinate(7, 125),
    'A': const TravelCoordinate(7.1, 125.1),
    'B': const TravelCoordinate(7.2, 125.2),
    'C': const TravelCoordinate(7.3, 125.3),
  };
  final endpoints = {
    for (final entry in coords.entries)
      entry.key: OptimizerRouteEndpoint(
        identity: entry.key,
        kind: entry.key == 'O'
            ? OptimizerEndpointKind.tripOrigin
            : OptimizerEndpointKind.destination,
        coordinates: entry.value,
        destinationUuid: entry.key == 'O' ? null : entry.key,
      ),
  };
  final expected = <String, (double, double)>{
    'O->A': (4, 20),
    'O->B': (6, 35),
    'O->C': (5, 25),
    'A->B': (3, 15),
    'A->C': (7, 45),
    'B->A': (4, 20),
    'B->C': (2, 10),
    'C->A': (6, 40),
    'C->B': (3, 15),
  };

  group('directed route preparation and pure evaluation', () {
    test(
      'prepares nine directed legs and independently matches all six orders',
      () async {
        final days = [
          PreparedOptimizerDay(
            dayNumber: 1,
            destinationIds: const ['A', 'B', 'C'],
            suppliedOrigin: endpoints['O'],
          ),
        ];
        final required = requiredRouteLegsForAssignedDays(
          days: days,
          originsByDay: const {},
          destinationEndpoints: endpoints,
        );
        expect(required.length, 9);
        final provider = _SyntheticProvider(expected, coords, assessedAt, date);
        final matrix = await PreparedRouteMatrixBuilder(provider: provider)
            .prepare(
              requiredLegs: [
                ...required,
                required.first,
                const RequiredDirectedRouteLeg(
                  from: OptimizerRouteEndpoint(
                    identity: 'A',
                    kind: OptimizerEndpointKind.destination,
                    coordinates: TravelCoordinate(7.1, 125.1),
                    destinationUuid: 'A',
                  ),
                  to: OptimizerRouteEndpoint(
                    identity: 'A',
                    kind: OptimizerEndpointKind.destination,
                    coordinates: TravelCoordinate(7.1, 125.1),
                    destinationUuid: 'A',
                  ),
                ),
              ],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        expect(matrix.entries, hasLength(9));
        expect(provider.calls, 9);

        final visits = {
          'A': _visit('A', 60, assessedAt),
          'B': _visit('B', 45, assessedAt),
          'C': _visit('C', 30, assessedAt),
        };
        const orders = <List<String>>[
          ['A', 'B', 'C'],
          ['A', 'C', 'B'],
          ['B', 'A', 'C'],
          ['B', 'C', 'A'],
          ['C', 'A', 'B'],
          ['C', 'B', 'A'],
        ];
        const expectedTotals = <(double, double, double)>[
          (9, 45, 180),
          (14, 80, 215),
          (17, 100, 235),
          (14, 85, 220),
          (14, 80, 215),
          (12, 60, 195),
        ];
        final evaluator = const PreparedRouteEvaluator();
        for (var index = 0; index < orders.length; index++) {
          final result = evaluator.evaluate(
            matrix: matrix,
            assessmentContextId: 'assessment-1',
            itineraryDate: date,
            mode: PreferredTravelMode.car,
            origin: endpoints['O'],
            destinationIdsInOrder: orders[index],
            destinationEndpoints: endpoints,
            visitDurationEvidence: visits,
          );
          expect(result.diagnostics, isEmpty);
          expect(result.totalDistanceKm, expectedTotals[index].$1);
          expect(result.totalTravelMinutes, expectedTotals[index].$2);
          expect(result.totalTravelPlusStayMinutes, expectedTotals[index].$3);
        }
        expect(
          provider.calls,
          9,
          reason: 'Evaluation must not call the routing provider.',
        );
      },
    );

    test(
      'does not mirror direction, add a return leg, or request a self-leg',
      () async {
        final required = requiredRouteLegsForAssignedDays(
          days: [
            PreparedOptimizerDay(
              dayNumber: 1,
              destinationIds: const ['A', 'B'],
              suppliedOrigin: endpoints['O'],
            ),
          ],
          originsByDay: const {},
          destinationEndpoints: endpoints,
        );
        expect(
          required
              .map((leg) => '${leg.from.identity}->${leg.to.identity}')
              .toSet(),
          {'O->A', 'O->B', 'A->B', 'B->A'},
        );
        expect(
          required.any((leg) => leg.from.identity == leg.to.identity),
          isFalse,
        );
      },
    );

    test(
      'date-specific route evidence is not reused for another day',
      () async {
        final nextDay = date.add(const Duration(days: 1));
        final provider = _SyntheticProvider(expected, coords, assessedAt, date);
        final matrix = await PreparedRouteMatrixBuilder(provider: provider)
            .prepare(
              requiredLegs: [
                RequiredDirectedRouteLeg(
                  from: endpoints['O']!,
                  to: endpoints['A']!,
                  itineraryDate: date,
                ),
                RequiredDirectedRouteLeg(
                  from: endpoints['O']!,
                  to: endpoints['A']!,
                  itineraryDate: nextDay,
                ),
              ],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        expect(matrix.entries, hasLength(2));
        expect(
          matrix[DirectedRouteKey(
                'O',
                'A',
                itineraryDate: date,
                mode: PreferredTravelMode.car,
              )]
              ?.isQualified,
          isTrue,
        );
        expect(
          matrix[DirectedRouteKey(
                'O',
                'A',
                itineraryDate: nextDay,
                mode: PreferredTravelMode.car,
              )]
              ?.isQualified,
          isTrue,
        );
        expect(provider.calls, 2);
      },
    );

    test(
      'extension assessment reuses only evidence still qualified in context',
      () async {
        final provider = _SyntheticProvider(expected, coords, assessedAt, date);
        final builder = PreparedRouteMatrixBuilder(provider: provider);
        final leg = RequiredDirectedRouteLeg(
          from: endpoints['O']!,
          to: endpoints['A']!,
          itineraryDate: date,
        );
        final original = await builder.prepare(
          requiredLegs: [leg],
          context: _context(date, assessedAt),
          assessedAt: assessedAt,
        );
        expect(provider.calls, 1);
        final revisedAt = assessedAt.add(const Duration(hours: 1));
        final reused = await builder.prepare(
          requiredLegs: [leg],
          context: _context(date, revisedAt, id: 'extension-revision-2'),
          assessedAt: revisedAt,
          previousMatrix: original,
        );
        expect(provider.calls, 1);
        expect(reused.assessmentContextId, 'extension-revision-2');
        expect(
          reused.entries.values.single.reason,
          contains('Reused route evidence'),
        );

        final nextDay = date.add(const Duration(days: 1));
        final staleAt = assessedAt.add(const Duration(days: 2));
        final refreshed = await builder.prepare(
          requiredLegs: [
            RequiredDirectedRouteLeg(
              from: endpoints['O']!,
              to: endpoints['A']!,
              itineraryDate: nextDay,
            ),
          ],
          context: _context(nextDay, staleAt, id: 'extension-revision-3'),
          assessedAt: staleAt,
          previousMatrix: reused,
        );
        expect(provider.calls, 2);
        expect(
          refreshed.entries.values.single.status,
          PreparedRouteStatus.stale,
        );
      },
    );

    test(
      'keeps qualified zero distinct and does not road-route a required transfer',
      () async {
        final withZero = Map<String, (double, double)>.from(expected)
          ..['O->A'] = (0, 0);
        final provider = _SyntheticProvider(withZero, coords, assessedAt, date);
        final legs = requiredRouteLegsForAssignedDays(
          days: [
            PreparedOptimizerDay(
              dayNumber: 1,
              destinationIds: const ['A', 'B'],
              suppliedOrigin: endpoints['O'],
            ),
          ],
          originsByDay: const {},
          destinationEndpoints: endpoints,
        );
        final matrix = await PreparedRouteMatrixBuilder(provider: provider)
            .prepare(
              requiredLegs: legs,
              requiredTransfers: const [
                RequiredTransfer(
                  fromDestinationId: 'A',
                  toDestinationId: 'B',
                  kind: RequiredTransferKind.ferry,
                ),
              ],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        final zero =
            matrix[DirectedRouteKey(
              'O',
              'A',
              itineraryDate: date,
              mode: PreferredTravelMode.car,
            )]!;
        expect(zero.status, PreparedRouteStatus.qualified);
        expect(zero.distanceKm, 0);
        expect(zero.durationMinutes, 0);
        final transfer =
            matrix[DirectedRouteKey(
              'A',
              'B',
              itineraryDate: date,
              mode: PreferredTravelMode.car,
            )]!;
        expect(transfer.status, PreparedRouteStatus.unsupportedTransfer);
        expect(transfer.distanceKm, isNull);
        expect(transfer.reason, contains('no land route was substituted'));
        expect(provider.calls, 3);
      },
    );

    test(
      'missing, stale, invalid and identity-mismatched evidence never gains values',
      () async {
        final leg = RequiredDirectedRouteLeg(
          from: endpoints['O']!,
          to: endpoints['A']!,
        );
        final stale =
            await PreparedRouteMatrixBuilder(
              provider: _SyntheticProvider(expected, coords, assessedAt, date),
            ).prepare(
              requiredLegs: [leg],
              context: _context(
                date,
                assessedAt,
                policy: _FreshnessPolicy(always: false),
              ),
              assessedAt: assessedAt,
            );
        expect(stale.entries.values.single.status, PreparedRouteStatus.stale);
        expect(stale.entries.values.single.distanceKm, isNull);

        final mismatch =
            await PreparedRouteMatrixBuilder(
              provider: _SyntheticProvider(
                expected,
                coords,
                assessedAt,
                date,
                mismatchTo: true,
              ),
            ).prepare(
              requiredLegs: [leg],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        expect(
          mismatch.entries.values.single.status,
          PreparedRouteStatus.identityMismatch,
        );
        expect(mismatch.entries.values.single.durationMinutes, isNull);

        final unavailable =
            await PreparedRouteMatrixBuilder(
              provider: _FailingProvider(TravelRouteResultStatus.noRoute),
            ).prepare(
              requiredLegs: [leg],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        expect(
          unavailable.entries.values.single.status,
          PreparedRouteStatus.unavailable,
        );
        expect(unavailable.entries.values.single.distanceKm, isNull);
      },
    );

    test(
      'rejects negative and non-finite route values and unsupported modes',
      () async {
        final leg = RequiredDirectedRouteLeg(
          from: endpoints['O']!,
          to: endpoints['A']!,
        );
        for (final distance in [-1.0, double.nan, double.infinity]) {
          final invalidValues = Map<String, (double, double)>.from(expected)
            ..['O->A'] = (distance, 10);
          final matrix =
              await PreparedRouteMatrixBuilder(
                provider: _SyntheticProvider(
                  invalidValues,
                  coords,
                  assessedAt,
                  date,
                ),
              ).prepare(
                requiredLegs: [leg],
                context: _context(date, assessedAt),
                assessedAt: assessedAt,
              );
          expect(
            matrix.entries.values.single.status,
            PreparedRouteStatus.invalidProviderResponse,
          );
          expect(matrix.entries.values.single.distanceKm, isNull);
        }
        final unsupported =
            await PreparedRouteMatrixBuilder(
              provider: _UnsupportedProvider(),
            ).prepare(
              requiredLegs: [leg],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        expect(
          unsupported.entries.values.single.status,
          PreparedRouteStatus.unsupportedMode,
        );
      },
    );

    test(
      'evaluator reports a missing required leg and mismatched context',
      () async {
        final matrix = PreparedRouteMatrix(
          entries: const {},
          assessmentContextId: 'assessment-1',
          assessedAt: assessedAt,
        );
        final result = const PreparedRouteEvaluator().evaluate(
          matrix: matrix,
          assessmentContextId: 'assessment-1',
          itineraryDate: date,
          mode: PreferredTravelMode.car,
          origin: endpoints['O'],
          destinationIdsInOrder: const ['A'],
          destinationEndpoints: endpoints,
          visitDurationEvidence: {'A': _visit('A', 60, assessedAt)},
        );
        expect(result.totalDistanceKm, isNull);
        expect(result.diagnostics, contains(contains('O->A')));
        final noOrigin = const PreparedRouteEvaluator().evaluate(
          matrix: matrix,
          assessmentContextId: 'assessment-1',
          itineraryDate: date,
          mode: PreferredTravelMode.car,
          origin: null,
          destinationIdsInOrder: const ['A'],
          destinationEndpoints: endpoints,
          visitDurationEvidence: {'A': _visit('A', 60, assessedAt)},
        );
        expect(noOrigin.totalDistanceKm, isNull);
        expect(noOrigin.diagnostics, contains(contains('No supplied origin')));
        final wrongContext = const PreparedRouteEvaluator().evaluate(
          matrix: matrix,
          assessmentContextId: 'new-assessment',
          itineraryDate: date,
          mode: PreferredTravelMode.car,
          origin: endpoints['O'],
          destinationIdsInOrder: const ['A'],
          destinationEndpoints: endpoints,
          visitDurationEvidence: const {},
        );
        expect(
          wrongContext.diagnostics,
          contains('Prepared route matrix context mismatch.'),
        );
        final qualifiedMatrix =
            await PreparedRouteMatrixBuilder(
              provider: _SyntheticProvider(expected, coords, assessedAt, date),
            ).prepare(
              requiredLegs: [
                RequiredDirectedRouteLeg(
                  from: endpoints['O']!,
                  to: endpoints['A']!,
                ),
              ],
              context: _context(date, assessedAt),
              assessedAt: assessedAt,
            );
        final missingVisitEvidence = const PreparedRouteEvaluator().evaluate(
          matrix: qualifiedMatrix,
          assessmentContextId: 'assessment-1',
          itineraryDate: date,
          mode: PreferredTravelMode.car,
          origin: endpoints['O'],
          destinationIdsInOrder: const ['A'],
          destinationEndpoints: endpoints,
          visitDurationEvidence: const {},
        );
        expect(missingVisitEvidence.totalDistanceKm, isNull);
        expect(
          missingVisitEvidence.diagnostics,
          contains(contains('visit-duration')),
        );
        final futureVisitEvidence = const PreparedRouteEvaluator().evaluate(
          matrix: qualifiedMatrix,
          assessmentContextId: 'assessment-1',
          itineraryDate: date,
          mode: PreferredTravelMode.car,
          origin: endpoints['O'],
          destinationIdsInOrder: const ['A'],
          destinationEndpoints: endpoints,
          visitDurationEvidence: {
            'A': _visit('A', 60, assessedAt.add(const Duration(minutes: 1))),
          },
        );
        expect(futureVisitEvidence.totalTravelPlusStayMinutes, isNull);
        expect(
          futureVisitEvidence.diagnostics,
          contains(contains('visit-duration')),
        );
      },
    );

    test(
      'draft conversion preserves UUIDs, day assignment, origin, and Pre-Booked snapshot',
      () {
        final timestamp = assessedAt;
        final trip = TripConfiguration(
          startDate: date,
          durationDays: 1,
          availableHoursPerDay: 8,
          origin: const TripOrigin(
            latitude: 7,
            longitude: 125,
            label: 'Selected start',
          ),
          travelMode: PreferredTravelMode.car,
        );
        const destinationId = '123e4567-e89b-42d3-a456-426614174000';
        final snapshot = DestinationDisplaySnapshot(
          id: destinationId,
          name: 'A',
          location: 'Samal',
          category: 'Test category',
          categoryId: null,
          latitude: 7.1,
          longitude: 125.1,
          visitDurationMinutes: 60,
          entrancePrice: PriceInfo.fromRaw(null),
          recordSource: DestinationRecordSource.database,
          isActive: true,
          isVerified: true,
          hasUsableCoordinates: true,
          hasUsableVisitDuration: true,
        );
        final stop = DraftStop(
          destinationId: destinationId,
          destination: snapshot,
          selectionOrder: 0,
          assignedDay: 1,
          provenance: {const StopProvenance.manual()},
        );
        final commitment = PreBookedReservation(
          type: PreBookedReservationType.other,
          nameSnapshot: 'Tourist-reported arrangement',
          otherDescription: 'Synthetic commitment fixture',
          createdAt: timestamp,
          updatedAt: timestamp,
        );
        final draft = ItineraryDraft(
          id: 'draft-102b',
          method: PlanningMethod.manualSelection,
          stage: DraftStage.readyForOptimization,
          createdAt: timestamp,
          updatedAt: timestamp,
          trip: trip,
          stops: [stop],
          preBookedReservations: [commitment],
        );
        final matrix = PreparedRouteMatrix(
          entries: const {},
          assessmentContextId: 'draft-assessment',
          assessedAt: timestamp,
        );
        final input = PreparedMogaOptimizationInput.fromDraft(
          draft: draft,
          routeMatrix: matrix,
          destinationEndpoints: {
            destinationId: OptimizerRouteEndpoint(
              identity: destinationId,
              kind: OptimizerEndpointKind.destination,
              coordinates: const TravelCoordinate(7.1, 125.1),
              destinationUuid: destinationId,
            ),
          },
        );
        expect(input.planningMethod, PlanningMethod.manualSelection);
        expect(input.selectedDestinationUuids, [destinationId]);
        expect(input.assignedDays.single.destinationIds, [destinationId]);
        expect(
          input.assignedDays.single.suppliedOrigin?.identity,
          'trip-origin:draft-102b',
        );
        expect(input.preBookedSnapshots.single.id, commitment.id);
        expect(input.tripConfiguration, same(trip));
        expect(input.diagnostics, isEmpty);
      },
    );

    test(
      'assessment session discards a late result superseded by a new context',
      () async {
        final slow = _DelayedProvider(expected, coords, assessedAt, date);
        final session = PreparedRouteMatrixSession();
        final builder = PreparedRouteMatrixBuilder(provider: slow);
        final leg = RequiredDirectedRouteLeg(
          from: endpoints['O']!,
          to: endpoints['A']!,
        );
        final first = session.prepareLatest(
          builder: builder,
          requiredLegs: [leg],
          context: _context(date, assessedAt),
          assessedAt: assessedAt,
        );
        final secondContext = _context(date, assessedAt, id: 'assessment-2');
        final second = session.prepareLatest(
          builder: builder,
          requiredLegs: [leg],
          context: secondContext,
          assessedAt: assessedAt,
        );
        slow.releaseAll();
        final results = await Future.wait([first, second]);
        expect(results.where((result) => result.isCurrent), hasLength(1));
        expect(session.current?.assessmentContextId, 'assessment-2');
      },
    );
  });
}

CarsRouteFreshnessQualificationPolicy _contextPolicy = _FreshnessPolicy();
PreparedRouteContext _context(
  DateTime date,
  DateTime assessedAt, {
  String id = 'assessment-1',
  CarsRouteFreshnessQualificationPolicy? policy,
}) => PreparedRouteContext(
  assessmentContextId: id,
  itineraryDate: date,
  mode: PreferredTravelMode.car,
  expectedProviderIdentifier: 'synthetic-router',
  expectedProviderEndpoint: Uri.parse('https://routes.example/api'),
  expectedRoutingProfile: 'car-profile',
  freshnessPolicy: policy ?? _contextPolicy,
);

CarsCandidateVisitDurationEvidence _visit(
  String id,
  double minutes,
  DateTime at,
) => CarsCandidateVisitDurationEvidence(
  candidateDestinationIdentifier: id,
  duration: minutes,
  durationUnit: CarsTimeDurationUnit.minutes,
  sourceReference: 'synthetic verified visit-duration fixture',
  availability: CarsTimeEvidenceAvailability.available,
  qualification: CarsTimeEvidenceQualification.verified,
  evidenceAt: at,
  retrievedAt: at,
  validUntil: at.add(const Duration(hours: 1)),
);

class _FreshnessPolicy implements CarsRouteFreshnessQualificationPolicy {
  final bool always;
  const _FreshnessPolicy({this.always = true});
  @override
  String get policyId => 'synthetic-test-freshness-policy';
  @override
  bool qualifies(TravelRouteEstimate estimate, DateTime assessedAt) =>
      always && (estimate.freshUntil?.isBefore(assessedAt) != true);
}

class _SyntheticProvider implements TravelRoutingProvider {
  final Map<String, (double, double)> values;
  final Map<String, TravelCoordinate> coordinates;
  final DateTime retrievedAt;
  final DateTime date;
  final bool mismatchTo;
  int calls = 0;

  _SyntheticProvider(
    this.values,
    this.coordinates,
    this.retrievedAt,
    this.date, {
    this.mismatchTo = false,
  });

  @override
  bool supports(PreferredTravelMode mode) => mode == PreferredTravelMode.car;

  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    calls++;
    final from = coordinates.entries
        .firstWhere((entry) => _same(entry.value, request.from))
        .key;
    final to = coordinates.entries
        .firstWhere((entry) => _same(entry.value, request.to))
        .key;
    final value = values['$from->$to']!;
    final endpoint = Uri.parse(
      'https://routes.example/api/route/v1/car/${request.from.longitude},${request.from.latitude};${request.to.longitude},${request.to.latitude}',
    );
    final resultRequest = mismatchTo
        ? TravelRouteRequest(
            from: request.from,
            to: coordinates['B']!,
            mode: request.mode,
            itineraryDate: request.itineraryDate,
            candidateDestinationIdentifier:
                request.candidateDestinationIdentifier,
          )
        : request;
    return TravelRouteResult(
      status: TravelRouteResultStatus.available,
      request: resultRequest,
      providerIdentifier: 'synthetic-router',
      endpoint: endpoint,
      routingProfile: 'car-profile',
      estimate: TravelRouteEstimate(
        mode: request.mode,
        routeDistanceKm: value.$1,
        durationMinutes: value.$2,
        source: 'synthetic directed response',
        retrievedAt: retrievedAt,
        freshUntil: retrievedAt.add(const Duration(days: 1)),
        providerIdentifier: 'synthetic-router',
        endpoint: endpoint,
        routingProfile: 'car-profile',
        candidateDestinationIdentifier: request.candidateDestinationIdentifier,
        itineraryDate: request.itineraryDate,
        requestedFrom: request.from,
        requestedTo: mismatchTo ? coordinates['B'] : request.to,
      ),
    );
  }
}

class _FailingProvider implements TravelRoutingProvider {
  final TravelRouteResultStatus status;
  const _FailingProvider(this.status);
  @override
  bool supports(PreferredTravelMode mode) => true;
  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async =>
      TravelRouteResult(
        status: status,
        request: request,
        providerIdentifier: 'synthetic-router',
      );
}

class _UnsupportedProvider implements TravelRoutingProvider {
  @override
  bool supports(PreferredTravelMode mode) => false;
  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async =>
      throw StateError('Unsupported provider must not be called.');
}

class _DelayedProvider extends _SyntheticProvider {
  final List<Completer<void>> _pending = [];
  _DelayedProvider(
    super.values,
    super.coordinates,
    super.retrievedAt,
    super.date,
  );
  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    final gate = Completer<void>();
    _pending.add(gate);
    await gate.future;
    return super.estimateRoute(request);
  }

  void releaseAll() {
    for (final gate in _pending) {
      if (!gate.isCompleted) gate.complete();
    }
  }
}

bool _same(TravelCoordinate a, TravelCoordinate b) =>
    a.latitude == b.latitude && a.longitude == b.longitude;
