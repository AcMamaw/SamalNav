import '../models/destination_record.dart';
import '../models/itinerary_draft.dart';
import '../services/cars_recommendation_provider.dart';
import '../services/open_weather_map_service.dart';
import 'cars_assessment_input_preparer.dart';
import 'cars_available_time_evidence.dart';
import 'cars_interest_activity_matcher.dart';
import 'cars_provisional_travel_distance_scorer.dart';
import 'cars_provisional_weather_suitability_scorer.dart';
import 'cars_rating_budget_time_recommendation_adapter.dart';
import 'cars_travel_assessment.dart';
import 'cars_destination_weather_evidence_adapter.dart';

/// An explicit Asia/Manila visit window. The values are instants, and callers
/// must supply the visit window rather than relying on a fabricated default.
class CarsWeatherVisitWindow {
  final DateTime start;
  final DateTime end;
  final DateTime intendedVisitAt;

  const CarsWeatherVisitWindow({
    required this.start,
    required this.end,
    required this.intendedVisitAt,
  });

  bool get isValid =>
      start.isUtc &&
      end.isUtc &&
      intendedVisitAt.isUtc &&
      end.isAfter(start) &&
      !intendedVisitAt.isBefore(start) &&
      intendedVisitAt.isBefore(end);
}

class CarsWeatherActivityRequirementRecord {
  final String activityIdentifier;
  final String destinationIdentifier;
  final Object? requirement;
  final bool? isActive;
  final bool? isPublished;
  final String? sourceReference;
  final String? version;
  final String? approvalStatus;
  final String? approvalReference;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;

  const CarsWeatherActivityRequirementRecord({
    required this.activityIdentifier,
    required this.destinationIdentifier,
    required this.requirement,
    required this.isActive,
    required this.isPublished,
    required this.sourceReference,
    required this.version,
    required this.approvalStatus,
    required this.approvalReference,
    required this.retrievedAt,
    required this.freshUntil,
  });
}

class CarsWeatherActivityCatalogSnapshot {
  final String destinationIdentifier;
  final String sourceReference;
  final DateTime retrievedAt;
  final DateTime? freshUntil;
  final bool retrievalComplete;
  final bool paginationComplete;
  final List<CarsWeatherActivityRequirementRecord> activities;

  CarsWeatherActivityCatalogSnapshot({
    required this.destinationIdentifier,
    required this.sourceReference,
    required this.retrievedAt,
    required this.freshUntil,
    required this.retrievalComplete,
    required this.paginationComplete,
    required List<CarsWeatherActivityRequirementRecord> activities,
  }) : activities = List.unmodifiable(activities);
}

abstract interface class CarsWeatherActivityCatalogSource {
  Future<CarsWeatherActivityCatalogSnapshot> loadForDestination(
    String destinationIdentifier,
  );
}

abstract interface class CarsWeatherVisitWindowSource {
  Future<CarsWeatherVisitWindow?> loadWindow({
    required DestinationRecord destination,
    required TripConfiguration trip,
  });
}

/// Qualification policy must be supplied by the owner of the weather source.
/// It defines no arbitrary spatial tolerance or forecast-window rule here.
abstract interface class CarsWeatherForecastQualificationPolicy {
  String get policyId;
  bool qualifiesLocation({
    required WeatherForecastResult forecast,
    required DestinationRecord destination,
  });
  bool coversWindow({
    required WeatherForecastResult forecast,
    required CarsWeatherVisitWindow window,
  });
}

class CarsWeatherEvidenceAssemblyResult {
  final CarsAssessmentInputStatus status;
  final CarsWeatherCandidateEvidence? evidence;
  final String reason;

  const CarsWeatherEvidenceAssemblyResult({
    required this.status,
    required this.evidence,
    required this.reason,
  });
}

/// Joins the existing destination forecast adapter to the existing 101B
/// activity evidence and an injected, approved activity-weather catalog.
/// Unknown requirements and incomplete activity evidence fail closed.
class CarsWeatherEvidenceAdapter {
  final CarsDestinationWeatherEvidenceAdapter forecastAdapter;
  final CarsWeatherActivityCatalogSource activityCatalog;
  final CarsWeatherVisitWindowSource visitWindowSource;
  final CarsWeatherForecastQualificationPolicy forecastQualification;

  const CarsWeatherEvidenceAdapter({
    required this.forecastAdapter,
    required this.activityCatalog,
    required this.visitWindowSource,
    required this.forecastQualification,
  });

  Future<CarsWeatherEvidenceAssemblyResult> load({
    required DestinationRecord destination,
    required TripConfiguration trip,
    required CarsInterestActivityMatchAssessment? interest,
    required DateTime assessedAt,
  }) async {
    final window = await visitWindowSource.loadWindow(
      destination: destination,
      trip: trip,
    );
    final instant = window?.intendedVisitAt;
    if (window == null ||
        !window.isValid ||
        instant == null ||
        window.start.isBefore(assessedAt.toUtc())) {
      return const CarsWeatherEvidenceAssemblyResult(
        status: CarsAssessmentInputStatus.insufficientData,
        evidence: null,
        reason: 'An explicit future Asia/Manila visit window is required.',
      );
    }

    final catalog = await activityCatalog.loadForDestination(destination.id);
    if (catalog.destinationIdentifier != destination.id ||
        catalog.sourceReference.trim().isEmpty ||
        catalog.retrievedAt.isAfter(assessedAt) ||
        catalog.freshUntil == null ||
        !catalog.freshUntil!.isAfter(assessedAt) ||
        !catalog.retrievalComplete ||
        !catalog.paginationComplete) {
      return const CarsWeatherEvidenceAssemblyResult(
        status: CarsAssessmentInputStatus.insufficientData,
        evidence: null,
        reason:
            'Activity catalog retrieval, identity, or freshness is incomplete.',
      );
    }

    final activePublished = <CarsWeatherActivityRequirementRecord>[];
    for (final activity in catalog.activities) {
      if (activity.destinationIdentifier != destination.id ||
          activity.activityIdentifier.trim().isEmpty ||
          activity.isActive == null ||
          activity.isPublished == null) {
        return const CarsWeatherEvidenceAssemblyResult(
          status: CarsAssessmentInputStatus.insufficientData,
          evidence: null,
          reason: 'Activity identity or publication state is incomplete.',
        );
      }
      if (activity.isActive! && activity.isPublished!) {
        activePublished.add(activity);
      }
    }

    final Set<String> relevantIds;
    if (interest?.status ==
        CarsInterestActivityMatchStatus.noPreferenceSelected) {
      relevantIds = activePublished
          .map((item) => item.activityIdentifier)
          .toSet();
    } else if (interest?.status == CarsInterestActivityMatchStatus.matched &&
        interest!.preferencesConfirmed == true) {
      relevantIds = interest.matchedActivityIdentifiers;
    } else {
      return const CarsWeatherEvidenceAssemblyResult(
        status: CarsAssessmentInputStatus.insufficientData,
        evidence: null,
        reason:
            'Preference state does not identify the applicable activity set.',
      );
    }
    if (relevantIds.isEmpty) {
      return const CarsWeatherEvidenceAssemblyResult(
        status: CarsAssessmentInputStatus.insufficientData,
        evidence: null,
        reason: 'No relevant published activities are available to score.',
      );
    }

    final byId = {
      for (final item in activePublished) item.activityIdentifier: item,
    };
    final requirements = <CarsWeatherActivityRequirementEvidence>[];
    for (final id in relevantIds) {
      final item = byId[id];
      if (item == null ||
          item.requirement == null ||
          item.requirement is String &&
              (item.requirement as String).trim().isEmpty ||
          item.sourceReference?.trim().isNotEmpty != true ||
          item.version?.trim().isNotEmpty != true ||
          item.approvalStatus != 'approved' ||
          item.approvalReference?.trim().isNotEmpty != true ||
          item.retrievedAt == null ||
          item.freshUntil == null) {
        return const CarsWeatherEvidenceAssemblyResult(
          status: CarsAssessmentInputStatus.insufficientData,
          evidence: null,
          reason:
              'A relevant activity lacks an approved, current weather requirement.',
        );
      }
      requirements.add(
        CarsWeatherActivityRequirementEvidence(
          activityIdentifier: id,
          requirement: item.requirement!,
          sourceReference: '${item.sourceReference}@${item.version}',
          version: item.version,
          approvalStatus: item.approvalStatus,
          approvalReference: item.approvalReference,
          isActive: item.isActive,
          isPublished: item.isPublished,
          retrievedAt: item.retrievedAt!,
          freshUntil: item.freshUntil,
        ),
      );
    }

    final forecastEvidence = await forecastAdapter.fetchForVisit(
      destination: destination,
      intendedVisitAt: instant,
    );
    if (!forecastEvidence.matches(destination)) {
      return const CarsWeatherEvidenceAssemblyResult(
        status: CarsAssessmentInputStatus.invalid,
        evidence: null,
        reason:
            'Forecast request location does not match the candidate destination.',
      );
    }
    if (forecastQualification.policyId.trim().isEmpty ||
        !forecastQualification.qualifiesLocation(
          forecast: forecastEvidence.forecast,
          destination: destination,
        ) ||
        !forecastQualification.coversWindow(
          forecast: forecastEvidence.forecast,
          window: window,
        )) {
      return const CarsWeatherEvidenceAssemblyResult(
        status: CarsAssessmentInputStatus.insufficientData,
        evidence: null,
        reason:
            'Configured forecast location/window policy did not qualify coverage.',
      );
    }
    return CarsWeatherEvidenceAssemblyResult(
      status: CarsAssessmentInputStatus.available,
      evidence: CarsWeatherCandidateEvidence(
        assessment: CarsWeatherSuitabilityEvidence(
          forecast: forecastEvidence.forecast,
          intendedVisitAt: instant,
          assessmentWindowStart: window.start,
          assessmentWindowEnd: window.end,
          activityRequirements: requirements,
        ),
        destinationLocation: forecastEvidence.forecast.requestedLocation,
      ),
      reason:
          'Forecast and approved activity-specific requirements are qualified.',
    );
  }
}

abstract interface class CarsRouteFreshnessQualificationPolicy {
  String get policyId;
  bool qualifies(TravelRouteEstimate estimate, DateTime assessedAt);
}

enum CarsOsrmCandidateRouteEvidenceStatus {
  qualified,
  invalidRequest,
  unsupportedMode,
  noRoute,
  timeout,
  providerFailure,
  invalidProviderResponse,
  stale,
  candidateMismatch,
  originMismatch,
  destinationMismatch,
  dateMismatch,
  travelModeMismatch,
  providerMismatch,
  routingProfileMismatch,
  invalidRouteValues,
}

class CarsOsrmCandidateRouteEvidence {
  final CarsOsrmCandidateRouteEvidenceStatus status;
  final TravelRouteResult result;
  final CarsTravelAssessment travelAssessment;
  final TravelLegAssessment routeLeg;
  final CarsAvailableTimeEvidence? availableTimeEvidence;
  final CarsDistanceThreshold? threshold;

  const CarsOsrmCandidateRouteEvidence({
    required this.status,
    required this.result,
    required this.travelAssessment,
    required this.routeLeg,
    required this.availableTimeEvidence,
    required this.threshold,
  });
}

/// Makes one candidate-specific route request and shares that exact qualified
/// result with the distance and available-time evidence contracts.
class CarsOsrmCandidateRouteEvidenceAdapter {
  final TravelRoutingProvider provider;
  final CarsRouteFreshnessQualificationPolicy freshnessPolicy;
  final String? Function(PreferredTravelMode mode) profileForMode;
  final CarsDistanceThreshold? Function(
    DestinationRecord destination,
    TripConfiguration trip,
  )?
  thresholdFor;

  const CarsOsrmCandidateRouteEvidenceAdapter({
    required this.provider,
    required this.freshnessPolicy,
    required this.profileForMode,
    required this.thresholdFor,
  });

  Future<CarsOsrmCandidateRouteEvidence> load({
    required DestinationRecord destination,
    required TripConfiguration trip,
    required CarsAvailableTimeEvidence? availableTime,
    required DateTime assessedAt,
  }) async {
    final origin = trip.origin;
    final mode = trip.travelMode;
    final date = availableTime?.intendedVisitDate ?? trip.startDate;
    final from = origin == null
        ? const TravelCoordinate(double.nan, double.nan)
        : TravelCoordinate(origin.latitude, origin.longitude);
    final to = TravelCoordinate(destination.lat, destination.lng);
    if (origin == null ||
        mode == null ||
        date == null ||
        availableTime?.intendedVisitDayNumber == null ||
        !from.isValid ||
        !to.isValid ||
        destination.id.trim().isEmpty) {
      return _failure(
        TravelRouteResult(
          status: TravelRouteResultStatus.invalidRequest,
          message:
              'Origin, mode, candidate UUID, coordinates, and explicit visit day/date are required.',
        ),
        destination,
        date,
        assessedAt,
        availableTime,
      );
    }
    if (!provider.supports(mode)) {
      return _failure(
        TravelRouteResult(
          status: TravelRouteResultStatus.unsupportedMode,
          message:
              'No explicitly supported routing profile is configured for this mode.',
          providerIdentifier: 'osrm',
        ),
        destination,
        date,
        assessedAt,
        availableTime,
      );
    }
    final expectedProfile = profileForMode(mode);
    if (expectedProfile == null || expectedProfile.trim().isEmpty) {
      return _failure(
        TravelRouteResult(
          status: TravelRouteResultStatus.unsupportedMode,
          message: 'An explicit routing profile is required for this mode.',
          providerIdentifier: 'osrm',
        ),
        destination,
        date,
        assessedAt,
        availableTime,
      );
    }
    final request = TravelRouteRequest(
      from: from,
      to: to,
      mode: mode,
      itineraryDate: date,
      candidateDestinationIdentifier: destination.id,
    );
    late final TravelRouteResult result;
    try {
      result = await provider.estimateRoute(request);
    } on Object catch (error) {
      return _failure(
        TravelRouteResult(
          status: TravelRouteResultStatus.networkUnavailable,
          request: request,
          providerIdentifier: 'osrm',
          message: 'Routing provider failed: $error',
        ),
        destination,
        date,
        assessedAt,
        availableTime,
      );
    }
    final estimate = result.estimate;
    final qualification = _identityStatus(
      result: result,
      estimate: estimate,
      destination: destination,
      mode: mode,
      expectedProfile: expectedProfile,
      from: from,
      to: to,
      date: date,
      assessedAt: assessedAt,
    );
    final identityValid = qualification == null;
    final fresh =
        identityValid &&
        freshnessPolicy.policyId.trim().isNotEmpty &&
        freshnessPolicy.qualifies(estimate!, assessedAt);
    final evidenceStatus =
        qualification ??
        (fresh
            ? CarsOsrmCandidateRouteEvidenceStatus.qualified
            : CarsOsrmCandidateRouteEvidenceStatus.stale);
    final routeLeg = TravelLegAssessment(
      fromDestinationId: null,
      toDestinationId: destination.id,
      kind: TravelLegKind.originToFirstStop,
      straightLineKm: null,
      routeDistanceKm: identityValid ? estimate!.routeDistanceKm : null,
      estimatedTravelMinutes: identityValid ? estimate!.durationMinutes : null,
      state: !identityValid
          ? TravelEstimateState.unavailable
          : fresh
          ? TravelEstimateState.available
          : TravelEstimateState.stale,
      explanation: !identityValid
          ? 'OSRM route response failed identity, units, or provenance validation.'
          : fresh
          ? 'Candidate-specific route qualified by ${freshnessPolicy.policyId}.'
          : 'Route freshness policy did not qualify the evidence.',
      source: identityValid ? estimate!.source : result.providerIdentifier,
      retrievedAt: identityValid ? estimate!.retrievedAt : null,
    );
    final day = TravelDayAssessment(
      dayNumber: availableTime?.intendedVisitDayNumber ?? 1,
      itineraryDate: date,
      availableMinutes: null,
      totalStraightLineKm: null,
      totalRouteDistanceKm: routeLeg.routeDistanceKm,
      totalEstimatedTravelMinutes: routeLeg.estimatedTravelMinutes,
      timeCompatibility: AvailableTimeCompatibility.unknown,
      legs: [routeLeg],
      limitations: fresh ? const [] : [routeLeg.explanation],
    );
    final travel = CarsTravelAssessment(
      days: [day],
      limitations: day.limitations,
    );
    final timeEvidence = _withRoute(availableTime, estimate, fresh, assessedAt);
    return CarsOsrmCandidateRouteEvidence(
      status: evidenceStatus,
      result: result,
      travelAssessment: travel,
      routeLeg: routeLeg,
      availableTimeEvidence: timeEvidence,
      threshold: _threshold(destination, trip),
    );
  }

  CarsDistanceThreshold? _threshold(
    DestinationRecord destination,
    TripConfiguration trip,
  ) {
    try {
      return thresholdFor?.call(destination, trip);
    } on Object {
      return null;
    }
  }

  CarsOsrmCandidateRouteEvidence _failure(
    TravelRouteResult result,
    DestinationRecord destination,
    DateTime? date,
    DateTime assessedAt,
    CarsAvailableTimeEvidence? availableTime,
  ) {
    final leg = TravelLegAssessment(
      fromDestinationId: null,
      toDestinationId: destination.id,
      kind: TravelLegKind.originToFirstStop,
      straightLineKm: null,
      routeDistanceKm: null,
      estimatedTravelMinutes: null,
      state: TravelEstimateState.unavailable,
      explanation: result.message ?? result.status.name,
      source: result.providerIdentifier,
      retrievedAt: null,
    );
    final day = TravelDayAssessment(
      dayNumber: availableTime?.intendedVisitDayNumber ?? 1,
      itineraryDate: date,
      availableMinutes: null,
      totalStraightLineKm: null,
      totalRouteDistanceKm: null,
      totalEstimatedTravelMinutes: null,
      timeCompatibility: AvailableTimeCompatibility.unknown,
      legs: [leg],
      limitations: [leg.explanation],
    );
    return CarsOsrmCandidateRouteEvidence(
      status: _failureStatus(result.status),
      result: result,
      travelAssessment: CarsTravelAssessment(
        days: [day],
        limitations: day.limitations,
      ),
      routeLeg: leg,
      availableTimeEvidence: _withRoute(availableTime, null, false, assessedAt),
      threshold: null,
    );
  }

  CarsOsrmCandidateRouteEvidenceStatus? _identityStatus({
    required TravelRouteResult result,
    required TravelRouteEstimate? estimate,
    required DestinationRecord destination,
    required PreferredTravelMode mode,
    required String expectedProfile,
    required TravelCoordinate from,
    required TravelCoordinate to,
    required DateTime date,
    required DateTime assessedAt,
  }) {
    if (!result.isAvailable || estimate == null) {
      return _failureStatus(result.status);
    }
    if (estimate.candidateDestinationIdentifier != destination.id) {
      return CarsOsrmCandidateRouteEvidenceStatus.candidateMismatch;
    }
    if (estimate.requestedFrom?.latitude != from.latitude ||
        estimate.requestedFrom?.longitude != from.longitude) {
      return CarsOsrmCandidateRouteEvidenceStatus.originMismatch;
    }
    if (estimate.requestedTo?.latitude != to.latitude ||
        estimate.requestedTo?.longitude != to.longitude) {
      return CarsOsrmCandidateRouteEvidenceStatus.destinationMismatch;
    }
    if (estimate.mode != mode) {
      return CarsOsrmCandidateRouteEvidenceStatus.travelModeMismatch;
    }
    if (estimate.itineraryDate == null ||
        !_sameDate(estimate.itineraryDate!, date)) {
      return CarsOsrmCandidateRouteEvidenceStatus.dateMismatch;
    }
    if (estimate.providerIdentifier != 'osrm') {
      return CarsOsrmCandidateRouteEvidenceStatus.providerMismatch;
    }
    if (estimate.routingProfile != expectedProfile) {
      return CarsOsrmCandidateRouteEvidenceStatus.routingProfileMismatch;
    }
    if (estimate.endpoint == null ||
        freshnessPolicy.policyId.trim().isEmpty ||
        estimate.freshUntil == null ||
        estimate.source.trim().isEmpty ||
        !estimate.retrievedAt.isUtc ||
        estimate.retrievedAt.isAfter(assessedAt.toUtc()) ||
        !estimate.routeDistanceKm.isFinite ||
        estimate.routeDistanceKm < 0 ||
        !estimate.durationMinutes.isFinite ||
        estimate.durationMinutes < 0) {
      return CarsOsrmCandidateRouteEvidenceStatus.invalidRouteValues;
    }
    return null;
  }

  CarsOsrmCandidateRouteEvidenceStatus _failureStatus(
    TravelRouteResultStatus resultStatus,
  ) => switch (resultStatus) {
    TravelRouteResultStatus.invalidRequest =>
      CarsOsrmCandidateRouteEvidenceStatus.invalidRequest,
    TravelRouteResultStatus.unsupportedMode =>
      CarsOsrmCandidateRouteEvidenceStatus.unsupportedMode,
    TravelRouteResultStatus.noRoute || TravelRouteResultStatus.noSegment =>
      CarsOsrmCandidateRouteEvidenceStatus.noRoute,
    TravelRouteResultStatus.timeout =>
      CarsOsrmCandidateRouteEvidenceStatus.timeout,
    TravelRouteResultStatus.malformedResponse ||
    TravelRouteResultStatus.invalidResponse =>
      CarsOsrmCandidateRouteEvidenceStatus.invalidProviderResponse,
    TravelRouteResultStatus.available =>
      CarsOsrmCandidateRouteEvidenceStatus.invalidProviderResponse,
    TravelRouteResultStatus.httpFailure ||
    TravelRouteResultStatus.networkUnavailable ||
    TravelRouteResultStatus.providerError =>
      CarsOsrmCandidateRouteEvidenceStatus.providerFailure,
  };

  CarsAvailableTimeEvidence? _withRoute(
    CarsAvailableTimeEvidence? original,
    TravelRouteEstimate? estimate,
    bool qualified,
    DateTime assessedAt,
  ) {
    if (original == null) return null;
    final route = estimate == null
        ? null
        : CarsCandidateRouteDurationEvidence.fromRouteEstimate(
            estimate,
            qualification: qualified
                ? CarsTimeEvidenceQualification.verified
                : CarsTimeEvidenceQualification.unverified,
          );
    return CarsAvailableTimeEvidence(
      candidateDestinationIdentifier: original.candidateDestinationIdentifier,
      selectedOrigin: original.selectedOrigin,
      candidateDestinationCoordinates: original.candidateDestinationCoordinates,
      selectedTravelMode: original.selectedTravelMode,
      tripStartDate: original.tripStartDate,
      tripEndDate: original.tripEndDate,
      tripDurationDays: original.tripDurationDays,
      intendedVisitDayNumber: original.intendedVisitDayNumber,
      intendedVisitDate: original.intendedVisitDate,
      dailyAllocations: original.dailyAllocations,
      routeEvidence: route,
      visitDurationEvidence: original.visitDurationEvidence,
      assessedAt: assessedAt,
    );
  }

  static bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Final assessment-source decorator. Existing 101A/101B/101C output and
/// eligibility are retained; weather and one shared route result are attached
/// candidate by candidate, with failures isolated to that candidate.
class CarsWeatherOsrmRecommendationAssessmentSource
    implements CarsRecommendationAssessmentSource {
  final CarsRecommendationAssessmentSource baseSource;
  final CarsWeatherEvidenceAdapter weatherAdapter;
  final CarsOsrmCandidateRouteEvidenceAdapter routeAdapter;
  final DateTime Function() clock;

  CarsWeatherOsrmRecommendationAssessmentSource({
    required this.baseSource,
    required this.weatherAdapter,
    required this.routeAdapter,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async {
    final records = await baseSource.loadAssessments(trip);
    final assessedAt = clock().toUtc();
    final output = <CarsRecommendationAssessmentRecord>[];
    for (final record in records) {
      final input = record.assessmentInput;
      CarsWeatherCandidateEvidence? weather;
      CarsOsrmCandidateRouteEvidence? route;
      try {
        weather = (await weatherAdapter.load(
          destination: input.destination,
          trip: trip,
          interest: input.interestActivityMatch,
          assessedAt: assessedAt,
        )).evidence;
      } catch (_) {
        weather = null;
      }
      try {
        route = await routeAdapter.load(
          destination: input.destination,
          trip: trip,
          availableTime: input.availableTimeEvidence,
          assessedAt: assessedAt,
        );
      } catch (_) {
        route = null;
      }
      output.add(
        CarsRecommendationAssessmentRecord(
          assessmentInput: CarsAssessmentPreparationInput(
            destination: input.destination,
            interestActivityMatch: input.interestActivityMatch,
            preferencesConfirmed: input.preferencesConfirmed,
            weather: input.weather,
            budget: input.budget,
            budgetVisitEvidence: input.budgetVisitEvidence,
            travel: route == null ? input.travel : route.travelAssessment,
            availableTimeEvidence: route == null
                ? input.availableTimeEvidence
                : route.availableTimeEvidence,
            weatherSuitabilityEvidence: weather,
            distanceThreshold: route == null
                ? input.distanceThreshold
                : route.threshold ?? input.distanceThreshold,
            distanceEvidence:
                route == null ||
                    (route.threshold ?? input.distanceThreshold) == null
                ? null
                : CarsTravelDistanceCandidateEvidence(
                    destinationIdentifier: input.destination.id,
                    travel: route.travelAssessment,
                    routeLeg: route.routeLeg,
                    threshold: route.threshold ?? input.distanceThreshold!,
                    routeEstimate: route.result.estimate,
                  ),
            assessedAt: assessedAt,
          ),
          eligibility: record.eligibility,
        ),
      );
    }
    return List.unmodifiable(output);
  }
}
