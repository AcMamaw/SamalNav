import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import 'cars_available_time_evidence.dart';
import 'cars_rating_budget_time_recommendation_adapter.dart';
import 'cars_travel_assessment.dart';
import 'cars_weather_osrm_evidence_adapter.dart';

/// Identity kind for a route endpoint. Off-directory and commitment locations
/// use caller-supplied stable identities; this type never invents UUIDs.
enum OptimizerEndpointKind {
  tripOrigin,
  suppliedDailyOrigin,
  destination,
  offDirectory,
  commitment,
}

class OptimizerRouteEndpoint {
  final String identity;
  final OptimizerEndpointKind kind;
  final TravelCoordinate coordinates;
  final String? destinationUuid;

  const OptimizerRouteEndpoint({
    required this.identity,
    required this.kind,
    required this.coordinates,
    this.destinationUuid,
  });

  bool get isValid =>
      identity.trim().isNotEmpty &&
      coordinates.isValid &&
      (destinationUuid == null || destinationUuid!.trim().isNotEmpty);
}

/// The key is ordered. A->B and B->A are distinct even when coordinates match.
class DirectedRouteKey {
  final String fromIdentity;
  final String toIdentity;
  final DateTime itineraryDate;
  final PreferredTravelMode mode;

  const DirectedRouteKey(
    this.fromIdentity,
    this.toIdentity, {
    required this.itineraryDate,
    required this.mode,
  });

  @override
  bool operator ==(Object other) =>
      other is DirectedRouteKey &&
      other.fromIdentity == fromIdentity &&
      other.toIdentity == toIdentity &&
      other.itineraryDate.year == itineraryDate.year &&
      other.itineraryDate.month == itineraryDate.month &&
      other.itineraryDate.day == itineraryDate.day &&
      other.mode == mode;

  @override
  int get hashCode => Object.hash(
    fromIdentity,
    toIdentity,
    itineraryDate.year,
    itineraryDate.month,
    itineraryDate.day,
    mode,
  );

  @override
  String toString() =>
      '$fromIdentity->$toIdentity@${itineraryDate.year}-${itineraryDate.month}-${itineraryDate.day}/${mode.name}';
}

enum PreparedRouteStatus {
  qualified,
  missing,
  providerFailure,
  unsupportedMode,
  unavailable,
  stale,
  identityMismatch,
  invalidProviderResponse,
  unsupportedTransfer,
}

class PreparedRouteEvidence {
  final DirectedRouteKey key;
  final OptimizerRouteEndpoint from;
  final OptimizerRouteEndpoint to;
  final PreparedRouteStatus status;
  final double? distanceKm;
  final double? durationMinutes;
  final String? providerIdentifier;
  final Uri? providerEndpoint;
  final String? routingProfile;
  final PreferredTravelMode mode;
  final DateTime itineraryDate;
  final DateTime assessedAt;
  final DateTime? retrievedAt;
  final String? qualificationPolicyId;
  final String? source;
  final String reason;

  /// Original provider fact retained so an injected freshness policy can
  /// requalify the exact route on a later extension assessment.
  final TravelRouteEstimate? sourceEstimate;

  const PreparedRouteEvidence({
    required this.key,
    required this.from,
    required this.to,
    required this.status,
    required this.distanceKm,
    required this.durationMinutes,
    required this.providerIdentifier,
    required this.providerEndpoint,
    required this.routingProfile,
    required this.mode,
    required this.itineraryDate,
    required this.assessedAt,
    required this.retrievedAt,
    required this.qualificationPolicyId,
    required this.source,
    required this.reason,
    this.sourceEstimate,
  });

  bool get isQualified => status == PreparedRouteStatus.qualified;
}

class RequiredDirectedRouteLeg {
  final OptimizerRouteEndpoint from;
  final OptimizerRouteEndpoint to;
  final DateTime? itineraryDate;

  const RequiredDirectedRouteLeg({
    required this.from,
    required this.to,
    this.itineraryDate,
  });
}

class PreparedRouteMatrix {
  final Map<DirectedRouteKey, PreparedRouteEvidence> entries;
  final String assessmentContextId;
  final DateTime assessedAt;

  PreparedRouteMatrix({
    required Map<DirectedRouteKey, PreparedRouteEvidence> entries,
    required this.assessmentContextId,
    required this.assessedAt,
  }) : entries = Map.unmodifiable(entries);

  PreparedRouteEvidence? operator [](DirectedRouteKey key) => entries[key];
}

/// Explicit route/provider configuration for one assessment. Profile support,
/// provider identity, endpoint identity, and freshness are caller-controlled.
class PreparedRouteContext {
  final String assessmentContextId;
  final DateTime itineraryDate;
  final PreferredTravelMode mode;
  final String expectedProviderIdentifier;
  final Uri expectedProviderEndpoint;
  final String expectedRoutingProfile;
  final CarsRouteFreshnessQualificationPolicy freshnessPolicy;

  const PreparedRouteContext({
    required this.assessmentContextId,
    required this.itineraryDate,
    required this.mode,
    required this.expectedProviderIdentifier,
    required this.expectedProviderEndpoint,
    required this.expectedRoutingProfile,
    required this.freshnessPolicy,
  });

  bool get isValid =>
      assessmentContextId.trim().isNotEmpty &&
      expectedProviderIdentifier.trim().isNotEmpty &&
      expectedProviderEndpoint.hasAuthority &&
      expectedRoutingProfile.trim().isNotEmpty &&
      freshnessPolicy.policyId.trim().isNotEmpty;
}

/// Injectable concurrency control. Sequential preparation is the safe default;
/// this is local work control, not a provider rate-limit claim.
class RoutePreparationConfiguration {
  final int maxConcurrentRequests;

  const RoutePreparationConfiguration({this.maxConcurrentRequests = 1});
}

class PreparedRouteMatrixBuilder {
  final TravelRoutingProvider provider;
  final RoutePreparationConfiguration configuration;

  const PreparedRouteMatrixBuilder({
    required this.provider,
    this.configuration = const RoutePreparationConfiguration(),
  });

  Future<PreparedRouteMatrix> prepare({
    required Iterable<RequiredDirectedRouteLeg> requiredLegs,
    required PreparedRouteContext context,
    required DateTime assessedAt,
    List<RequiredTransfer> requiredTransfers = const [],
    PreparedRouteMatrix? previousMatrix,
  }) async {
    if (!context.isValid) {
      throw ArgumentError(
        'Route context must identify provider, endpoint, profile, assessment, and freshness policy.',
      );
    }
    if (configuration.maxConcurrentRequests < 1) {
      throw ArgumentError.value(
        configuration.maxConcurrentRequests,
        'maxConcurrentRequests',
      );
    }
    final now = assessedAt.toUtc();
    final deduplicated = <DirectedRouteKey, RequiredDirectedRouteLeg>{};
    for (final leg in requiredLegs) {
      if (leg.from.identity.trim().isEmpty || leg.to.identity.trim().isEmpty) {
        throw ArgumentError('Route endpoints require stable identities.');
      }
      if (leg.from.identity == leg.to.identity) continue;
      final key = DirectedRouteKey(
        leg.from.identity,
        leg.to.identity,
        itineraryDate: leg.itineraryDate ?? context.itineraryDate,
        mode: context.mode,
      );
      deduplicated.putIfAbsent(key, () => leg);
    }

    final entries = <DirectedRouteKey, PreparedRouteEvidence>{};
    final endpointByUuid = <String, OptimizerRouteEndpoint>{};
    for (final leg in deduplicated.values) {
      final fromUuid = leg.from.destinationUuid;
      final toUuid = leg.to.destinationUuid;
      if (fromUuid != null) endpointByUuid[fromUuid] = leg.from;
      if (toUuid != null) endpointByUuid[toUuid] = leg.to;
    }
    final transferPairs = <DirectedRouteKey>{};
    for (final transfer in requiredTransfers) {
      final from = endpointByUuid[transfer.fromDestinationId];
      final to = endpointByUuid[transfer.toDestinationId];
      if (from != null && to != null) {
        transferPairs.addAll(
          deduplicated.keys.where(
            (key) =>
                key.fromIdentity == from.identity &&
                key.toIdentity == to.identity,
          ),
        );
      }
    }
    // Keep a strict bound without unbounded Future.wait fan-out.
    final pending = deduplicated.entries.toList(growable: false);
    for (
      var offset = 0;
      offset < pending.length;
      offset += configuration.maxConcurrentRequests
    ) {
      final batch = pending
          .skip(offset)
          .take(configuration.maxConcurrentRequests)
          .where((entry) => !transferPairs.contains(entry.key))
          .toList(growable: false);
      final prepared = await Future.wait(
        batch.map(
          (entry) async =>
              _reuseQualified(
                previousMatrix?[entry.key],
                entry.value,
                entry.key,
                context: context,
                assessedAt: now,
              ) ??
              await _prepareOne(
                entry.value,
                entry.key,
                context: context,
                assessedAt: now,
              ),
        ),
      );
      for (var index = 0; index < prepared.length; index++) {
        entries[batch[index].key] = prepared[index];
      }
    }
    for (final key in transferPairs) {
      final leg = deduplicated[key];
      if (leg == null) continue;
      entries[key] = PreparedRouteEvidence(
        key: key,
        from: leg.from,
        to: leg.to,
        status: PreparedRouteStatus.unsupportedTransfer,
        distanceKm: null,
        durationMinutes: null,
        providerIdentifier: null,
        providerEndpoint: null,
        routingProfile: null,
        mode: key.mode,
        itineraryDate: key.itineraryDate,
        assessedAt: now,
        retrievedAt: null,
        qualificationPolicyId: context.freshnessPolicy.policyId,
        source: null,
        reason:
            'A required transfer is recorded; no land route was substituted and no qualified transfer evidence was supplied.',
      );
    }
    return PreparedRouteMatrix(
      entries: entries,
      assessmentContextId: context.assessmentContextId,
      assessedAt: now,
    );
  }

  PreparedRouteEvidence? _reuseQualified(
    PreparedRouteEvidence? previous,
    RequiredDirectedRouteLeg leg,
    DirectedRouteKey key, {
    required PreparedRouteContext context,
    required DateTime assessedAt,
  }) {
    if (previous == null ||
        !previous.isQualified ||
        previous.sourceEstimate == null ||
        previous.key.fromIdentity != key.fromIdentity ||
        previous.key.toIdentity != key.toIdentity ||
        previous.mode != context.mode ||
        !_sameDate(previous.itineraryDate, key.itineraryDate) ||
        previous.providerIdentifier != context.expectedProviderIdentifier ||
        !_endpointMatches(
          context.expectedProviderEndpoint,
          previous.providerEndpoint,
        ) ||
        previous.routingProfile != context.expectedRoutingProfile ||
        previous.qualificationPolicyId != context.freshnessPolicy.policyId ||
        previous.from.identity != leg.from.identity ||
        previous.to.identity != leg.to.identity ||
        !_sameCoordinate(previous.from.coordinates, leg.from.coordinates) ||
        !_sameCoordinate(previous.to.coordinates, leg.to.coordinates)) {
      return null;
    }
    final estimate = previous.sourceEstimate!;
    final coordinatesMatch =
        estimate.requestedFrom != null &&
        estimate.requestedTo != null &&
        _sameCoordinate(estimate.requestedFrom!, leg.from.coordinates) &&
        _sameCoordinate(estimate.requestedTo!, leg.to.coordinates);
    bool remainsFresh;
    try {
      remainsFresh =
          coordinatesMatch &&
          estimate.freshUntil != null &&
          !estimate.freshUntil!.isBefore(assessedAt) &&
          context.freshnessPolicy.qualifies(estimate, assessedAt);
    } on Object {
      remainsFresh = false;
    }
    if (!remainsFresh) return null;
    return PreparedRouteEvidence(
      key: key,
      from: leg.from,
      to: leg.to,
      status: PreparedRouteStatus.qualified,
      distanceKm: estimate.routeDistanceKm,
      durationMinutes: estimate.durationMinutes,
      providerIdentifier: previous.providerIdentifier,
      providerEndpoint: previous.providerEndpoint,
      routingProfile: previous.routingProfile,
      mode: context.mode,
      itineraryDate: key.itineraryDate,
      assessedAt: assessedAt,
      retrievedAt: estimate.retrievedAt,
      qualificationPolicyId: context.freshnessPolicy.policyId,
      source: estimate.source,
      reason:
          'Reused route evidence requalified by the injected freshness policy.',
      sourceEstimate: estimate,
    );
  }

  Future<PreparedRouteEvidence> _prepareOne(
    RequiredDirectedRouteLeg leg,
    DirectedRouteKey key, {
    required PreparedRouteContext context,
    required DateTime assessedAt,
  }) async {
    final itineraryDate = key.itineraryDate;
    PreparedRouteEvidence failure(
      PreparedRouteStatus status,
      String reason, {
      String? provider,
    }) => PreparedRouteEvidence(
      key: key,
      from: leg.from,
      to: leg.to,
      status: status,
      distanceKm: null,
      durationMinutes: null,
      providerIdentifier: provider,
      providerEndpoint: null,
      routingProfile: null,
      mode: context.mode,
      itineraryDate: itineraryDate,
      assessedAt: assessedAt,
      retrievedAt: null,
      qualificationPolicyId: context.freshnessPolicy.policyId,
      source: null,
      reason: reason,
    );

    if (!leg.from.isValid || !leg.to.isValid) {
      return failure(
        PreparedRouteStatus.invalidProviderResponse,
        'Endpoint coordinates or identity are invalid.',
      );
    }
    if (!provider.supports(context.mode)) {
      return failure(
        PreparedRouteStatus.unsupportedMode,
        'Provider does not explicitly support the selected travel mode.',
      );
    }
    final request = TravelRouteRequest(
      from: leg.from.coordinates,
      to: leg.to.coordinates,
      mode: context.mode,
      itineraryDate: itineraryDate,
      candidateDestinationIdentifier: leg.to.identity,
    );
    late final TravelRouteResult result;
    try {
      result = await provider.estimateRoute(request);
    } on Object catch (error) {
      return failure(
        PreparedRouteStatus.providerFailure,
        'Routing provider failed: $error',
      );
    }
    final estimate = result.estimate;
    if (!result.isAvailable || estimate == null) {
      final status = switch (result.status) {
        TravelRouteResultStatus.unsupportedMode =>
          PreparedRouteStatus.unsupportedMode,
        TravelRouteResultStatus.noRoute ||
        TravelRouteResultStatus.noSegment => PreparedRouteStatus.unavailable,
        TravelRouteResultStatus.invalidRequest ||
        TravelRouteResultStatus.invalidResponse ||
        TravelRouteResultStatus.malformedResponse ||
        TravelRouteResultStatus.available =>
          PreparedRouteStatus.invalidProviderResponse,
        _ => PreparedRouteStatus.providerFailure,
      };
      return failure(
        status,
        result.message ??
            'Route is unavailable (${result.status.name}); physical impossibility is not inferred.',
        provider: result.providerIdentifier,
      );
    }
    final identityMatches =
        estimate.mode == context.mode &&
        estimate.candidateDestinationIdentifier == leg.to.identity &&
        estimate.itineraryDate != null &&
        _sameDate(estimate.itineraryDate!, itineraryDate) &&
        estimate.requestedFrom != null &&
        _sameCoordinate(estimate.requestedFrom!, leg.from.coordinates) &&
        estimate.requestedTo != null &&
        _sameCoordinate(estimate.requestedTo!, leg.to.coordinates) &&
        result.request != null &&
        _sameCoordinate(result.request!.from, leg.from.coordinates) &&
        _sameCoordinate(result.request!.to, leg.to.coordinates) &&
        result.request!.mode == context.mode &&
        _sameDate(result.request!.itineraryDate, itineraryDate) &&
        result.request!.candidateDestinationIdentifier == leg.to.identity &&
        result.providerIdentifier == context.expectedProviderIdentifier &&
        estimate.providerIdentifier == context.expectedProviderIdentifier &&
        _endpointMatches(context.expectedProviderEndpoint, result.endpoint) &&
        _endpointMatches(context.expectedProviderEndpoint, estimate.endpoint) &&
        estimate.routingProfile == context.expectedRoutingProfile &&
        estimate.source.trim().isNotEmpty;
    if (!identityMatches) {
      return failure(
        PreparedRouteStatus.identityMismatch,
        'Route endpoints, date, mode, provider, endpoint, profile, or source did not exactly match the requested context.',
        provider: result.providerIdentifier,
      );
    }
    if (!estimate.routeDistanceKm.isFinite ||
        estimate.routeDistanceKm < 0 ||
        !estimate.durationMinutes.isFinite ||
        estimate.durationMinutes < 0 ||
        !estimate.retrievedAt.isUtc ||
        estimate.retrievedAt.isAfter(assessedAt)) {
      return failure(
        PreparedRouteStatus.invalidProviderResponse,
        'Route values or retrieval timestamp are invalid.',
        provider: result.providerIdentifier,
      );
    }
    bool fresh;
    try {
      fresh =
          estimate.freshUntil != null &&
          !estimate.freshUntil!.isBefore(assessedAt) &&
          context.freshnessPolicy.qualifies(estimate, assessedAt);
    } on Object {
      fresh = false;
    }
    // All nonqualified outcomes retain provenance but never numeric route values.
    return PreparedRouteEvidence(
      key: key,
      from: leg.from,
      to: leg.to,
      status: fresh ? PreparedRouteStatus.qualified : PreparedRouteStatus.stale,
      distanceKm: fresh ? estimate.routeDistanceKm : null,
      durationMinutes: fresh ? estimate.durationMinutes : null,
      providerIdentifier: result.providerIdentifier,
      providerEndpoint: result.endpoint,
      routingProfile: estimate.routingProfile,
      mode: context.mode,
      itineraryDate: context.itineraryDate,
      assessedAt: assessedAt,
      retrievedAt: estimate.retrievedAt,
      qualificationPolicyId: context.freshnessPolicy.policyId,
      source: estimate.source,
      reason: fresh
          ? 'Qualified directed route evidence.'
          : 'Freshness policy did not qualify this route.',
      sourceEstimate: estimate,
    );
  }

  static bool _sameCoordinate(TravelCoordinate a, TravelCoordinate b) =>
      a.latitude == b.latitude && a.longitude == b.longitude;
  static bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  static bool _endpointMatches(Uri expectedBase, Uri? actual) {
    if (actual == null ||
        expectedBase.scheme != actual.scheme ||
        expectedBase.host != actual.host ||
        expectedBase.port != actual.port ||
        expectedBase.userInfo.isNotEmpty ||
        actual.userInfo.isNotEmpty) {
      return false;
    }
    final basePath = expectedBase.path.replaceFirst(RegExp(r'/+$'), '');
    return actual.path == basePath || actual.path.startsWith('$basePath/');
  }
}

class PreparedRouteMatrixPreparationResult {
  final PreparedRouteMatrix? matrix;
  final bool isCurrent;

  const PreparedRouteMatrixPreparationResult({
    required this.matrix,
    required this.isCurrent,
  });
}

/// Optional assessment-local holder that discards results superseded while
/// asynchronous route requests were in flight. It performs no persistence.
class PreparedRouteMatrixSession {
  int _generation = 0;
  String? _latestContextId;
  PreparedRouteMatrix? _current;

  PreparedRouteMatrix? get current => _current;

  Future<PreparedRouteMatrixPreparationResult> prepareLatest({
    required PreparedRouteMatrixBuilder builder,
    required Iterable<RequiredDirectedRouteLeg> requiredLegs,
    required PreparedRouteContext context,
    required DateTime assessedAt,
  }) async {
    final generation = ++_generation;
    _latestContextId = context.assessmentContextId;
    final matrix = await builder.prepare(
      requiredLegs: requiredLegs,
      context: context,
      assessedAt: assessedAt,
    );
    if (generation != _generation ||
        _latestContextId != context.assessmentContextId) {
      return const PreparedRouteMatrixPreparationResult(
        matrix: null,
        isCurrent: false,
      );
    }
    _current = matrix;
    return PreparedRouteMatrixPreparationResult(
      matrix: matrix,
      isCurrent: true,
    );
  }
}

/// Produces only the directed legs needed to evaluate arbitrary permutations
/// within supplied day assignments. No implicit return or self-leg is added.
List<RequiredDirectedRouteLeg> requiredRouteLegsForAssignedDays({
  required List<PreparedOptimizerDay> days,
  required Map<int, OptimizerRouteEndpoint> originsByDay,
  required Map<String, OptimizerRouteEndpoint> destinationEndpoints,
  Map<int, List<OptimizerRouteEndpoint>> protectedEndpointsByDay = const {},
}) {
  final legs = <RequiredDirectedRouteLeg>[];
  for (final day in days) {
    final endpoints = <String, OptimizerRouteEndpoint>{
      for (final id in day.destinationIds)
        if (destinationEndpoints[id] != null) id: destinationEndpoints[id]!,
      for (final endpoint in protectedEndpointsByDay[day.dayNumber] ?? const [])
        endpoint.identity: endpoint,
    };
    if (endpoints.isEmpty) continue;
    final origin = day.suppliedOrigin ?? originsByDay[day.dayNumber];
    if (origin != null) {
      for (final endpoint in endpoints.values) {
        if (origin.identity == endpoint.identity) continue;
        legs.add(
          RequiredDirectedRouteLeg(
            from: origin,
            to: endpoint,
            itineraryDate: day.itineraryDate,
          ),
        );
      }
    }
    for (final from in endpoints.values) {
      for (final to in endpoints.values) {
        if (from.identity == to.identity) continue;
        legs.add(
          RequiredDirectedRouteLeg(
            from: from,
            to: to,
            itineraryDate: day.itineraryDate,
          ),
        );
      }
    }
  }
  return List.unmodifiable(legs);
}

class PreparedOptimizerDay {
  final int dayNumber;
  final DateTime? itineraryDate;
  final List<String> destinationIds;
  final OptimizerRouteEndpoint? suppliedOrigin;

  PreparedOptimizerDay({
    required this.dayNumber,
    this.itineraryDate,
    required List<String> destinationIds,
    required this.suppliedOrigin,
  }) : destinationIds = List.unmodifiable(destinationIds);
}

/// Prepared evidence is immutable and separate from chromosome order. It is
/// safe to share among candidate evaluations; this type does not run MO-GA.
class PreparedMogaOptimizationInput {
  final String itineraryDraftId;
  final PlanningMethod planningMethod;
  final List<String> selectedDestinationUuids;
  final Map<String, OptimizerRouteEndpoint> destinationEndpoints;
  final TripConfiguration tripConfiguration;
  final List<PreparedOptimizerDay> assignedDays;
  final List<OptimizerRouteEndpoint> suppliedOrigins;
  final List<OptimizerRouteEndpoint> commitmentEndpoints;
  final PreferredTravelMode? travelMode;
  final PreparedRouteMatrix routeMatrix;
  final Map<String, CarsCandidateVisitDurationEvidence> visitDurationEvidence;
  final Map<String, CarsBudgetVisitEvidenceInput> mandatoryCostEvidence;

  /// Qualified mandatory costs for external arrangements, keyed by the
  /// stable Pre-Booked arrangement id. This remains separate from destination
  /// visit evidence so equal locations never imply shared charges.
  final Map<String, CarsBudgetVisitEvidenceInput>
  mandatoryArrangementCostEvidence;

  /// Cost item ids explicitly linked across a destination visit and an
  /// arrangement. Only an explicit link permits the optimizer to count a
  /// repeated stable component identity once.
  final Set<String> explicitlyLinkedCostItemIds;
  final List<PreBookedReservation> preBookedSnapshots;
  final List<RequiredTransfer> requiredTransfers;
  final String assessmentContextId;
  final List<String> diagnostics;

  factory PreparedMogaOptimizationInput.fromDraft({
    required ItineraryDraft draft,
    required PreparedRouteMatrix routeMatrix,
    required Map<String, OptimizerRouteEndpoint> destinationEndpoints,
    Map<int, OptimizerRouteEndpoint> suppliedDailyOrigins = const {},
    List<OptimizerRouteEndpoint> commitmentEndpoints = const [],
    Map<String, CarsCandidateVisitDurationEvidence> visitDurationEvidence =
        const {},
    Map<String, CarsBudgetVisitEvidenceInput> mandatoryCostEvidence = const {},
    Map<String, CarsBudgetVisitEvidenceInput> mandatoryArrangementCostEvidence =
        const {},
    Set<String> explicitlyLinkedCostItemIds = const {},
    List<String> diagnostics = const [],
  }) {
    final selected = draft.stops.where((stop) => stop.isIncluded).toList()
      ..sort((a, b) => a.selectionOrder.compareTo(b.selectionOrder));
    final selectedIds = selected.map((stop) => stop.destinationId).toList();
    final preparedDiagnostics = <String>[...diagnostics];
    for (final stop in selected) {
      final day = stop.assignedDay;
      if (draft.trip.durationDays == 1 && (day == null || day == 1)) continue;
      if (day == null || day < 1 || day > draft.trip.durationDays) {
        preparedDiagnostics.add(
          'Selected destination ${stop.destinationId} has no valid explicit day assignment; it was preserved as unassigned.',
        );
      }
    }
    final days = <PreparedOptimizerDay>[];
    for (var day = 1; day <= draft.trip.durationDays; day++) {
      final ids = selected
          .where(
            (stop) =>
                stop.assignedDay == day ||
                draft.trip.durationDays == 1 && stop.assignedDay == null,
          )
          .map((stop) => stop.destinationId)
          .toList();
      OptimizerRouteEndpoint? origin = suppliedDailyOrigins[day];
      if (day == 1 && origin == null && draft.trip.origin != null) {
        final supplied = draft.trip.origin!;
        origin = OptimizerRouteEndpoint(
          identity: 'trip-origin:${draft.id}',
          kind: OptimizerEndpointKind.tripOrigin,
          coordinates: TravelCoordinate(supplied.latitude, supplied.longitude),
        );
      }
      days.add(
        PreparedOptimizerDay(
          dayNumber: day,
          itineraryDate: draft.trip.startDate?.add(Duration(days: day - 1)),
          destinationIds: ids,
          suppliedOrigin: origin,
        ),
      );
    }
    final origins = <OptimizerRouteEndpoint>[
      if (draft.trip.origin != null)
        OptimizerRouteEndpoint(
          identity: 'trip-origin:${draft.id}',
          kind: OptimizerEndpointKind.tripOrigin,
          coordinates: TravelCoordinate(
            draft.trip.origin!.latitude,
            draft.trip.origin!.longitude,
          ),
        ),
      ...suppliedDailyOrigins.values,
    ];
    for (final id in selectedIds) {
      final endpoint = destinationEndpoints[id];
      if (endpoint == null || endpoint.destinationUuid != id) {
        preparedDiagnostics.add(
          'Selected destination UUID $id has no matching optimizer endpoint identity.',
        );
      }
    }
    return PreparedMogaOptimizationInput(
      itineraryDraftId: draft.id,
      planningMethod: draft.method,
      selectedDestinationUuids: selectedIds,
      destinationEndpoints: destinationEndpoints,
      tripConfiguration: draft.trip,
      assignedDays: days,
      suppliedOrigins: origins,
      commitmentEndpoints: commitmentEndpoints,
      travelMode: draft.trip.travelMode,
      routeMatrix: routeMatrix,
      visitDurationEvidence: visitDurationEvidence,
      mandatoryCostEvidence: mandatoryCostEvidence,
      mandatoryArrangementCostEvidence: mandatoryArrangementCostEvidence,
      explicitlyLinkedCostItemIds: explicitlyLinkedCostItemIds,
      preBookedSnapshots: draft.preBookedReservations,
      requiredTransfers: draft.trip.requiredTransfers,
      assessmentContextId: routeMatrix.assessmentContextId,
      diagnostics: preparedDiagnostics,
    );
  }

  PreparedMogaOptimizationInput({
    required this.itineraryDraftId,
    required this.planningMethod,
    required List<String> selectedDestinationUuids,
    required Map<String, OptimizerRouteEndpoint> destinationEndpoints,
    required this.tripConfiguration,
    required List<PreparedOptimizerDay> assignedDays,
    required List<OptimizerRouteEndpoint> suppliedOrigins,
    List<OptimizerRouteEndpoint> commitmentEndpoints = const [],
    required this.travelMode,
    required this.routeMatrix,
    required Map<String, CarsCandidateVisitDurationEvidence>
    visitDurationEvidence,
    required Map<String, CarsBudgetVisitEvidenceInput> mandatoryCostEvidence,
    Map<String, CarsBudgetVisitEvidenceInput> mandatoryArrangementCostEvidence =
        const {},
    Set<String> explicitlyLinkedCostItemIds = const {},
    required List<PreBookedReservation> preBookedSnapshots,
    required List<RequiredTransfer> requiredTransfers,
    required this.assessmentContextId,
    required List<String> diagnostics,
  }) : selectedDestinationUuids = List.unmodifiable(selectedDestinationUuids),
       destinationEndpoints = Map.unmodifiable(destinationEndpoints),
       assignedDays = List.unmodifiable(assignedDays),
       suppliedOrigins = List.unmodifiable(suppliedOrigins),
       commitmentEndpoints = List.unmodifiable(commitmentEndpoints),
       visitDurationEvidence = Map.unmodifiable(visitDurationEvidence),
       mandatoryCostEvidence = Map.unmodifiable(mandatoryCostEvidence),
       mandatoryArrangementCostEvidence = Map.unmodifiable(
         mandatoryArrangementCostEvidence,
       ),
       explicitlyLinkedCostItemIds = Set.unmodifiable(
         explicitlyLinkedCostItemIds,
       ),
       preBookedSnapshots = List.unmodifiable(preBookedSnapshots),
       requiredTransfers = List.unmodifiable(requiredTransfers),
       diagnostics = List.unmodifiable(diagnostics) {
    if (routeMatrix.assessmentContextId != assessmentContextId) {
      throw ArgumentError(
        'Prepared matrix belongs to a different assessment context.',
      );
    }
  }
}

/// Pure synchronous route evaluator. It requires every directed leg and never
/// asks a provider or supplies a geometry/average-speed fallback.
class PreparedRouteEvaluation {
  final List<String> destinationIdsInOrder;
  final double? totalDistanceKm;
  final double? totalTravelMinutes;
  final double? totalStayMinutes;
  final double? totalTravelPlusStayMinutes;
  final List<PreparedRouteEvidence> legs;
  final List<String> diagnostics;

  PreparedRouteEvaluation({
    required List<String> destinationIdsInOrder,
    required this.totalDistanceKm,
    required this.totalTravelMinutes,
    required this.totalStayMinutes,
    required this.totalTravelPlusStayMinutes,
    required List<PreparedRouteEvidence> legs,
    required List<String> diagnostics,
  }) : destinationIdsInOrder = List.unmodifiable(destinationIdsInOrder),
       legs = List.unmodifiable(legs),
       diagnostics = List.unmodifiable(diagnostics);
}

class PreparedRouteEvaluator {
  const PreparedRouteEvaluator();

  PreparedRouteEvaluation evaluate({
    required PreparedRouteMatrix matrix,
    required String assessmentContextId,
    required DateTime itineraryDate,
    required PreferredTravelMode mode,
    required OptimizerRouteEndpoint? origin,
    required List<String> destinationIdsInOrder,
    required Map<String, OptimizerRouteEndpoint> destinationEndpoints,
    required Map<String, CarsCandidateVisitDurationEvidence>
    visitDurationEvidence,
  }) {
    final diagnostics = <String>[];
    if (matrix.assessmentContextId != assessmentContextId) {
      return PreparedRouteEvaluation(
        destinationIdsInOrder: destinationIdsInOrder,
        totalDistanceKm: null,
        totalTravelMinutes: null,
        totalStayMinutes: null,
        totalTravelPlusStayMinutes: null,
        legs: const [],
        diagnostics: const ['Prepared route matrix context mismatch.'],
      );
    }
    final legs = <PreparedRouteEvidence>[];
    var distance = 0.0;
    var duration = 0.0;
    var stayDuration = 0.0;
    String? previous = origin?.identity;
    OptimizerRouteEndpoint? previousEndpoint = origin;
    if (destinationIdsInOrder.isNotEmpty && origin == null) {
      diagnostics.add(
        'No supplied origin is available for the first stop; its required route is unknown.',
      );
    }
    for (final id in destinationIdsInOrder) {
      final endpoint = destinationEndpoints[id];
      if (endpoint == null || endpoint.destinationUuid != id) {
        diagnostics.add('Destination $id has no identity-matched endpoint.');
        previous = id;
        continue;
      }
      if (previous != null) {
        final evidence =
            matrix[DirectedRouteKey(
              previous,
              id,
              itineraryDate: itineraryDate,
              mode: mode,
            )];
        if (evidence == null || !evidence.isQualified) {
          diagnostics.add(
            evidence?.reason ??
                'Required directed route $previous->$id is missing.',
          );
        } else if (previousEndpoint == null ||
            evidence.mode != mode ||
            !_sameDate(evidence.itineraryDate, itineraryDate) ||
            evidence.from.identity != previousEndpoint.identity ||
            !_sameCoordinate(
              evidence.from.coordinates,
              previousEndpoint.coordinates,
            ) ||
            evidence.to.identity != endpoint.identity ||
            !_sameCoordinate(evidence.to.coordinates, endpoint.coordinates) ||
            evidence.to.destinationUuid != id) {
          diagnostics.add(
            'Prepared route $previous->$id does not match the current endpoint identities and coordinates.',
          );
        } else {
          legs.add(evidence);
          distance += evidence.distanceKm!;
          duration += evidence.durationMinutes!;
        }
      }
      final visitEvidence = visitDurationEvidence[id];
      if (visitEvidence == null ||
          visitEvidence.candidateDestinationIdentifier != id ||
          visitEvidence.availability !=
              CarsTimeEvidenceAvailability.available ||
          visitEvidence.qualification !=
              CarsTimeEvidenceQualification.verified ||
          visitEvidence.sourceReference.trim().isEmpty ||
          visitEvidence.evidenceAt.isAfter(matrix.assessedAt) ||
          visitEvidence.retrievedAt == null ||
          visitEvidence.retrievedAt!.isAfter(matrix.assessedAt) ||
          visitEvidence.validUntil == null ||
          visitEvidence.validUntil!.isBefore(matrix.assessedAt) ||
          !visitEvidence.duration.isFinite ||
          visitEvidence.duration < 0) {
        diagnostics.add(
          'Qualified visit-duration evidence for $id is unavailable, stale, or identity-mismatched.',
        );
      } else {
        final visitMinutes = visitEvidence.durationUnit.toMinutes(
          visitEvidence.duration,
        );
        if (!visitMinutes.isFinite || visitMinutes < 0) {
          diagnostics.add(
            'Qualified visit-duration evidence for $id has invalid units or value.',
          );
        } else {
          stayDuration += visitMinutes;
        }
      }
      previous = id;
      previousEndpoint = endpoint;
    }
    if (diagnostics.isNotEmpty) {
      return PreparedRouteEvaluation(
        destinationIdsInOrder: destinationIdsInOrder,
        totalDistanceKm: null,
        totalTravelMinutes: null,
        totalStayMinutes: null,
        totalTravelPlusStayMinutes: null,
        legs: legs,
        diagnostics: diagnostics,
      );
    }
    return PreparedRouteEvaluation(
      destinationIdsInOrder: destinationIdsInOrder,
      totalDistanceKm: distance,
      totalTravelMinutes: duration,
      totalStayMinutes: stayDuration,
      totalTravelPlusStayMinutes: duration + stayDuration,
      legs: legs,
      diagnostics: const [],
    );
  }

  static bool _sameCoordinate(TravelCoordinate a, TravelCoordinate b) =>
      a.latitude == b.latitude && a.longitude == b.longitude;
  static bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
