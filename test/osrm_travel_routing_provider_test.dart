import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_provisional_available_time_scorer.dart';
import 'package:samal_nav/algorithms/cars_provisional_travel_distance_scorer.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/osrm_travel_routing_provider.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/itinerary_draft.dart';

final retrievedAt = DateTime.utc(2026, 12, 3, 4);
final request = TravelRouteRequest(
  from: const TravelCoordinate(10.25, 125.75),
  to: const TravelCoordinate(10.5, 125.9),
  mode: PreferredTravelMode.car,
  itineraryDate: DateTime.utc(2026, 12, 10),
  candidateDestinationIdentifier: 'destination-17',
);

OsrmTravelRoutingProvider provider(
  Future<http.Response> Function(http.Request request) handler, {
  Duration timeout = const Duration(seconds: 15),
  Map<PreferredTravelMode, OsrmRoutingProfileCapability>? profiles,
}) => OsrmTravelRoutingProvider(
  baseUrl: Uri.parse('https://routing.example.test/prefix/'),
  profileCapabilities:
      profiles ??
      const {
        PreferredTravelMode.car: OsrmRoutingProfileCapability(
          profileName: 'driving',
          deploymentCapabilityVerified: true,
        ),
        PreferredTravelMode.walking: OsrmRoutingProfileCapability(
          profileName: 'foot',
          deploymentCapabilityVerified: false,
        ),
      },
  client: MockClient(handler),
  timeout: timeout,
  clock: () => retrievedAt,
  freshUntilResolver: (_, time) => time.add(const Duration(hours: 1)),
);

http.Response ok({
  Object? distance = 12345.0,
  Object? duration = 678.0,
}) => http.Response(
  '{"code":"Ok","routes":[{"distance":$distance,"duration":$duration}],'
  '"waypoints":[{"location":[125.751,10.251]},{"location":[125.901,10.501]}]}',
  200,
);

void main() {
  group('OSRM route adapter', () {
    test(
      'uses configurable endpoint and OSRM longitude,latitude order',
      () async {
        late Uri requestedUri;
        final adapter = provider((request) async {
          requestedUri = request.url;
          return ok();
        });

        final result = await adapter.estimateRoute(request);

        expect(result.isAvailable, isTrue);
        expect(
          requestedUri.path,
          '/prefix/route/v1/driving/125.75,10.25;125.9,10.5',
        );
        expect(requestedUri.queryParameters['overview'], 'false');
        expect(result.estimate!.endpoint, requestedUri);
      },
    );

    test(
      'only explicitly verified deployment mode capabilities are supported',
      () async {
        var called = false;
        final adapter = provider((_) async {
          called = true;
          return ok();
        });
        final unsupported = await adapter.estimateRoute(
          TravelRouteRequest(
            from: request.from,
            to: request.to,
            mode: PreferredTravelMode.walking,
            itineraryDate: request.itineraryDate,
            candidateDestinationIdentifier: 'destination-17',
          ),
        );

        expect(adapter.supports(PreferredTravelMode.car), isTrue);
        expect(adapter.supports(PreferredTravelMode.walking), isFalse);
        expect(unsupported.status, TravelRouteResultStatus.unsupportedMode);
        expect(called, isFalse);
      },
    );

    test(
      'parses route, converts units, and preserves request/provider provenance',
      () async {
        final result = await provider((_) async => ok()).estimateRoute(request);
        final estimate = result.estimate!;

        expect(estimate.routeDistanceKm, 12.345);
        expect(estimate.durationMinutes, 11.3);
        expect(estimate.providerDistanceMeters, 12345);
        expect(estimate.providerDurationSeconds, 678);
        expect(estimate.providerIdentifier, 'osrm');
        expect(estimate.routingProfile, 'driving');
        expect(estimate.candidateDestinationIdentifier, 'destination-17');
        expect(estimate.requestedFrom!.latitude, request.from.latitude);
        expect(estimate.requestedFrom!.longitude, request.from.longitude);
        expect(estimate.requestedTo!.latitude, request.to.latitude);
        expect(estimate.requestedTo!.longitude, request.to.longitude);
        expect(estimate.snappedFrom!.latitude, 10.251);
        expect(estimate.snappedFrom!.longitude, 125.751);
        expect(estimate.snappedTo!.latitude, 10.501);
        expect(estimate.snappedTo!.longitude, 125.901);
        expect(estimate.retrievedAt, retrievedAt);
      },
    );

    test(
      'provider-backed zero distance and duration remain valid values',
      () async {
        final result = await provider(
          (_) async => ok(distance: 0, duration: 0),
        ).estimateRoute(request);

        expect(result.isAvailable, isTrue);
        expect(result.estimate!.routeDistanceKm, 0);
        expect(result.estimate!.durationMinutes, 0);
      },
    );

    test(
      'rejects invalid coordinates and missing candidate identity without a request',
      () async {
        var called = false;
        final adapter = provider((_) async {
          called = true;
          return ok();
        });
        final invalid = await adapter.estimateRoute(
          TravelRouteRequest(
            from: const TravelCoordinate(double.nan, 0),
            to: request.to,
            mode: request.mode,
            itineraryDate: request.itineraryDate,
            candidateDestinationIdentifier:
                request.candidateDestinationIdentifier,
          ),
        );
        final missingId = await adapter.estimateRoute(
          TravelRouteRequest(
            from: request.from,
            to: request.to,
            mode: request.mode,
            itineraryDate: request.itineraryDate,
          ),
        );

        expect(invalid.status, TravelRouteResultStatus.invalidRequest);
        expect(missingId.status, TravelRouteResultStatus.invalidRequest);
        expect(called, isFalse);
      },
    );

    test('reports NoRoute and NoSegment distinctly', () async {
      final noRoute = await provider(
        (_) async => http.Response('{"code":"NoRoute"}', 200),
      ).estimateRoute(request);
      final noSegment = await provider(
        (_) async => http.Response('{"code":"NoSegment"}', 200),
      ).estimateRoute(request);

      expect(noRoute.status, TravelRouteResultStatus.noRoute);
      expect(noSegment.status, TravelRouteResultStatus.noSegment);
      expect(noRoute.request!.candidateDestinationIdentifier, 'destination-17');
      expect(noRoute.providerIdentifier, 'osrm');
      expect(noRoute.routingProfile, 'driving');
      expect(noRoute.endpoint, isNotNull);
    });

    test(
      'handles empty routes, missing values, malformed JSON and invalid numbers',
      () async {
        final empty = await provider(
          (_) async => http.Response('{"code":"Ok","routes":[]}', 200),
        ).estimateRoute(request);
        final missing = await provider(
          (_) async => http.Response('{"code":"Ok","routes":[{}]}', 200),
        ).estimateRoute(request);
        final malformed = await provider(
          (_) async => http.Response('not json', 200),
        ).estimateRoute(request);
        final negative = await provider(
          (_) async => ok(distance: -1),
        ).estimateRoute(request);
        final nonNumeric = await provider(
          (_) async => ok(duration: '"unknown"'),
        ).estimateRoute(request);
        final nonFinite = await provider(
          (_) async => ok(distance: '1e999'),
        ).estimateRoute(request);

        expect(empty.status, TravelRouteResultStatus.noRoute);
        expect(missing.status, TravelRouteResultStatus.invalidResponse);
        expect(malformed.status, TravelRouteResultStatus.malformedResponse);
        expect(negative.status, TravelRouteResultStatus.invalidResponse);
        expect(nonNumeric.status, TravelRouteResultStatus.invalidResponse);
        expect(nonFinite.status, TravelRouteResultStatus.invalidResponse);
        expect(negative.estimate, isNull);
      },
    );

    test('reports HTTP and provider errors with structured codes', () async {
      final httpFailure = await provider(
        (_) async => http.Response('{"code":"InvalidUrl"}', 503),
      ).estimateRoute(request);
      final providerError = await provider(
        (_) async => http.Response('{"code":"InvalidValue"}', 200),
      ).estimateRoute(request);

      expect(httpFailure.status, TravelRouteResultStatus.httpFailure);
      expect(httpFailure.httpStatusCode, 503);
      expect(httpFailure.providerCode, 'InvalidUrl');
      expect(providerError.status, TravelRouteResultStatus.providerError);
      expect(providerError.providerCode, 'InvalidValue');
    });

    test(
      'reports timeout and network failures without route substitution',
      () async {
        final timeout = await provider(
          (_) => Completer<http.Response>().future,
          timeout: const Duration(milliseconds: 1),
        ).estimateRoute(request);
        final network = await provider(
          (_) async => throw const SocketException('offline'),
        ).estimateRoute(request);

        expect(timeout.status, TravelRouteResultStatus.timeout);
        expect(network.status, TravelRouteResultStatus.networkUnavailable);
        expect(timeout.estimate, isNull);
        expect(network.estimate, isNull);
      },
    );

    test(
      'copies OSRM route provenance into time evidence without approving it',
      () async {
        final estimate = (await provider(
          (_) async => ok(),
        ).estimateRoute(request)).estimate!;
        final evidence = CarsCandidateRouteDurationEvidence.fromRouteEstimate(
          estimate,
          qualification: CarsTimeEvidenceQualification.unverified,
        );

        expect(evidence.candidateDestinationIdentifier, 'destination-17');
        expect(evidence.originCoordinates.latitude, request.from.latitude);
        expect(evidence.originCoordinates.longitude, request.from.longitude);
        expect(evidence.destinationCoordinates.latitude, request.to.latitude);
        expect(evidence.destinationCoordinates.longitude, request.to.longitude);
        expect(evidence.travelMode, PreferredTravelMode.car);
        expect(evidence.duration, estimate.durationMinutes);
        expect(evidence.durationUnit, CarsTimeDurationUnit.minutes);
        expect(evidence.providerIdentifier, 'osrm');
        expect(evidence.sourceReference, estimate.endpoint.toString());
        expect(
          evidence.qualification,
          CarsTimeEvidenceQualification.unverified,
        );
        expect(evidence.retrievedAt, retrievedAt);
        expect(evidence.validUntil, estimate.freshUntil);
      },
    );

    test(
      'successful OSRM data can feed both isolated distance and time scorers',
      () async {
        final estimate = (await provider(
          (_) async => ok(),
        ).estimateRoute(request)).estimate!;
        final leg = TravelLegAssessment(
          fromDestinationId: null,
          toDestinationId: 'destination-17',
          kind: TravelLegKind.originToFirstStop,
          straightLineKm: null,
          routeDistanceKm: estimate.routeDistanceKm,
          estimatedTravelMinutes: estimate.durationMinutes,
          state: TravelEstimateState.available,
          explanation: 'OSRM mocked route evidence',
          source: estimate.source,
          retrievedAt: estimate.retrievedAt,
        );
        final travel = CarsTravelAssessment(
          days: [
            TravelDayAssessment(
              dayNumber: 1,
              itineraryDate: request.itineraryDate,
              availableMinutes: 60,
              totalStraightLineKm: null,
              totalRouteDistanceKm: estimate.routeDistanceKm,
              totalEstimatedTravelMinutes: estimate.durationMinutes,
              timeCompatibility: AvailableTimeCompatibility.withinAvailableTime,
              legs: [leg],
              limitations: const [],
            ),
          ],
          limitations: const [],
        );
        final distancePrepared = CarsPreparedCriterionInput(
          criterion: CarsCriterion.travelDistanceSuitability,
          inputStatus: CarsAssessmentInputStatus.available,
          evidence: travel,
          explanation: 'mock OSRM route',
          approvedRuleReference: null,
          scoreStatus: CarsScorePreparationStatus.noApprovedRule,
          criterionScore: null,
        );
        final distanceScore = const CarsProvisionalTravelDistanceScorer().score(
          prepared: distancePrepared,
          routeLeg: leg,
          dMax: const CarsDistanceThreshold(
            value: 20,
            unit: CarsDistanceUnit.kilometers,
          ),
          assessedAt: retrievedAt.add(const Duration(minutes: 1)),
        );

        final timeRoute = CarsCandidateRouteDurationEvidence.fromRouteEstimate(
          estimate,
          qualification: CarsTimeEvidenceQualification.verified,
        );
        final timeEvidence = CarsAvailableTimeEvidence(
          candidateDestinationIdentifier: 'destination-17',
          selectedOrigin: const TripOrigin(latitude: 10.25, longitude: 125.75),
          candidateDestinationCoordinates: request.to,
          selectedTravelMode: request.mode,
          tripStartDate: request.itineraryDate,
          tripEndDate: request.itineraryDate,
          tripDurationDays: 1,
          intendedVisitDayNumber: 1,
          intendedVisitDate: request.itineraryDate,
          dailyAllocations: [
            CarsDailyAvailableTimeEvidence(
              dayNumber: 1,
              date: request.itineraryDate,
              availableDuration: 60,
              durationUnit: CarsTimeDurationUnit.minutes,
              sourceReference: 'fixture:explicit-day-allocation',
              recordedAt: retrievedAt,
            ),
          ],
          routeEvidence: timeRoute,
          visitDurationEvidence: CarsCandidateVisitDurationEvidence(
            candidateDestinationIdentifier: 'destination-17',
            duration: 20,
            durationUnit: CarsTimeDurationUnit.minutes,
            sourceReference: 'fixture:visit-duration',
            availability: CarsTimeEvidenceAvailability.available,
            qualification: CarsTimeEvidenceQualification.verified,
            evidenceAt: retrievedAt,
            retrievedAt: retrievedAt,
            validUntil: null,
          ),
          assessedAt: retrievedAt,
        );
        final timePrepared = CarsPreparedCriterionInput(
          criterion: CarsCriterion.availableTravelTimeCompatibility,
          inputStatus: CarsAssessmentInputStatus.available,
          evidence: timeEvidence,
          explanation: 'OSRM route plus explicit visit and day evidence',
          approvedRuleReference: null,
          scoreStatus: CarsScorePreparationStatus.noApprovedRule,
          criterionScore: null,
        );
        final timeScore = const CarsProvisionalAvailableTimeScorer().score(
          prepared: timePrepared,
          assessedAt: retrievedAt.add(const Duration(minutes: 1)),
        );

        expect(distanceScore.status, CarsTravelDistanceScoreStatus.scored);
        expect(distanceScore.score, closeTo(1 - 12.345 / 20, 1e-12));
        expect(timeScore.status, CarsAvailableTimeScoreStatus.scored);
        expect(timeScore.score, 1.0);
        expect(timeRoute.qualification, CarsTimeEvidenceQualification.verified);
      },
    );

    test(
      'configuration rejects invalid URL, timeout, and profile path injection',
      () {
        expect(
          () => OsrmTravelRoutingProvider(
            baseUrl: Uri.parse('file:///tmp/osrm'),
            profileCapabilities: const {},
          ),
          throwsArgumentError,
        );
        expect(
          () => OsrmTravelRoutingProvider(
            baseUrl: Uri.parse('https://token@routing.example.test'),
            profileCapabilities: const {},
          ),
          throwsArgumentError,
        );
        expect(
          () => OsrmTravelRoutingProvider(
            baseUrl: Uri.parse('https://routing.example.test'),
            profileCapabilities: const {},
            timeout: Duration.zero,
          ),
          throwsArgumentError,
        );
        expect(
          () => OsrmTravelRoutingProvider(
            baseUrl: Uri.parse('https://routing.example.test'),
            profileCapabilities: const {
              PreferredTravelMode.car: OsrmRoutingProfileCapability(
                profileName: '../driving',
                deploymentCapabilityVerified: true,
              ),
            },
          ),
          throwsArgumentError,
        );
      },
    );
  });
}
