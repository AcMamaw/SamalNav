import 'dart:math';

import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import 'cars_available_time_evidence.dart';
import 'cars_budget_assessment.dart';
import 'cars_rating_budget_time_recommendation_adapter.dart';
import 'prepared_moga_route_input.dart';
import 'reservation_aware_moga_scheduler.dart';

/// Feasibility states used by the qualified, local MO-GA path.
enum MogaFeasibility { feasible, infeasible, indeterminate }

enum MogaConstraintStatus { satisfied, violated, unknown, notApplicable }

class MogaConstraintDiagnostic {
  final String identity;
  final MogaConstraintStatus status;
  final String? destinationId;
  final int? dayNumber;
  final String? routeIdentity;
  final String explanation;
  final double? observedValue;
  final double? limit;

  const MogaConstraintDiagnostic({
    required this.identity,
    required this.status,
    required this.explanation,
    this.destinationId,
    this.dayNumber,
    this.routeIdentity,
    this.observedValue,
    this.limit,
  });
}

class MogaObjectiveVector {
  final double? totalDistanceKm;
  final double? totalTravelMinutes;
  final double? dailyWorkloadUtilizationVariance;
  final bool workloadVarianceApplicable;

  const MogaObjectiveVector({
    required this.totalDistanceKm,
    required this.totalTravelMinutes,
    required this.dailyWorkloadUtilizationVariance,
    required this.workloadVarianceApplicable,
  });

  bool get isComplete =>
      totalDistanceKm != null &&
      totalTravelMinutes != null &&
      (!workloadVarianceApplicable || dailyWorkloadUtilizationVariance != null);

  List<double>? get values {
    if (!isComplete) return null;
    return [
      totalDistanceKm!,
      totalTravelMinutes!,
      if (workloadVarianceApplicable) dailyWorkloadUtilizationVariance!,
    ];
  }
}

class QualifiedOperatingInterval {
  /// Minutes after local Asia/Manila midnight. Intervals are half-open.
  final double opensAtMinute;
  final double closesAtMinute;

  const QualifiedOperatingInterval({
    required this.opensAtMinute,
    required this.closesAtMinute,
  });

  bool get isValid =>
      opensAtMinute.isFinite &&
      closesAtMinute.isFinite &&
      opensAtMinute >= 0 &&
      closesAtMinute <= 1440 &&
      closesAtMinute > opensAtMinute;
}

enum OperatingHoursEvidenceStatus {
  qualified,
  notApplicable,
  missing,
  unverified,
  stale,
  invalid,
}

/// Explicit day-and-destination operating-hours evidence. An empty qualified
/// interval list means the source established no visit interval; it does not
/// mean 24-hour access.
class QualifiedOperatingHoursEvidence {
  final String destinationId;
  final int dayNumber;
  final DateTime itineraryDate;
  final OperatingHoursEvidenceStatus status;
  final List<QualifiedOperatingInterval> intervals;
  final String? source;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;

  QualifiedOperatingHoursEvidence({
    required this.destinationId,
    required this.dayNumber,
    required this.itineraryDate,
    required this.status,
    required List<QualifiedOperatingInterval> intervals,
    required this.source,
    required this.retrievedAt,
    required this.freshUntil,
  }) : intervals = List.unmodifiable(intervals);
}

class QualifiedMogaScheduleInputs {
  /// Must match the assessment time at which the prepared route matrix qualified.
  final DateTime assessedAt;

  /// Capacity in minutes for every applicable day. No time-of-day is implied.
  final Map<int, double> dailyCapacityMinutes;

  /// Optional minute after Asia/Manila midnight. Null means no clock time was
  /// supplied; relative travel and visit totals can still be calculated.
  final Map<int, double> dailyStartMinute;
  final Map<int, Map<String, QualifiedOperatingHoursEvidence>> operatingHours;

  /// true means eligibility is established, false means an established
  /// disqualification, and null/missing means eligibility is unknown.
  final Map<String, bool?> destinationEligibility;

  QualifiedMogaScheduleInputs({
    required this.assessedAt,
    required Map<int, double> dailyCapacityMinutes,
    Map<int, double> dailyStartMinute = const {},
    Map<int, Map<String, QualifiedOperatingHoursEvidence>> operatingHours =
        const {},
    required Map<String, bool?> destinationEligibility,
  }) : dailyCapacityMinutes = Map.unmodifiable(dailyCapacityMinutes),
       dailyStartMinute = Map.unmodifiable(dailyStartMinute),
       operatingHours = Map.unmodifiable({
         for (final entry in operatingHours.entries)
           entry.key: Map<String, QualifiedOperatingHoursEvidence>.unmodifiable(
             entry.value,
           ),
       }),
       destinationEligibility = Map.unmodifiable(destinationEligibility);
}

class QualifiedMogaStopSchedule {
  final String destinationId;
  final int dayNumber;
  final double? arrivalMinute;
  final double? visitStartMinute;
  final double? visitEndMinute;
  final double? travelMinutes;
  final double? visitMinutes;
  final double requiredWaitingMinutes;

  const QualifiedMogaStopSchedule({
    required this.destinationId,
    required this.dayNumber,
    required this.arrivalMinute,
    required this.visitStartMinute,
    required this.visitEndMinute,
    required this.travelMinutes,
    required this.visitMinutes,
    required this.requiredWaitingMinutes,
  });
}

class QualifiedMogaDaySchedule {
  final int dayNumber;
  final DateTime? itineraryDate;
  final List<String> destinationIds;
  final double? travelDistanceKm;
  final double? travelMinutes;
  final double? visitMinutes;
  final double? flexibleVisitMinutes;
  final double? protectedServiceMinutes;
  final double? requiredWaitingMinutes;
  final double? scheduledWorkloadMinutes;
  final double? availableCapacityMinutes;
  final double? remainingCapacityMinutes;
  final double? utilization;
  final List<QualifiedMogaStopSchedule> stops;
  final List<PreparedRouteEvidence> routeLegs;
  final List<ProtectedCommitmentSchedule> protectedCommitments;
  final List<ProtectedAccommodationEventSchedule> accommodationEvents;
  final List<OvernightMovementSchedule> overnightMovements;
  final Map<String, QualifiedOperatingHoursEvidence> operatingHoursEvidence;
  final List<MogaConstraintDiagnostic> diagnostics;

  QualifiedMogaDaySchedule({
    required this.dayNumber,
    required this.itineraryDate,
    required List<String> destinationIds,
    required this.travelDistanceKm,
    required this.travelMinutes,
    required this.visitMinutes,
    this.flexibleVisitMinutes,
    this.protectedServiceMinutes,
    required this.requiredWaitingMinutes,
    required this.scheduledWorkloadMinutes,
    required this.availableCapacityMinutes,
    required this.remainingCapacityMinutes,
    required this.utilization,
    required List<QualifiedMogaStopSchedule> stops,
    required List<PreparedRouteEvidence> routeLegs,
    List<ProtectedCommitmentSchedule> protectedCommitments = const [],
    List<ProtectedAccommodationEventSchedule> accommodationEvents = const [],
    List<OvernightMovementSchedule> overnightMovements = const [],
    required Map<String, QualifiedOperatingHoursEvidence>
    operatingHoursEvidence,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) : destinationIds = List.unmodifiable(destinationIds),
       stops = List.unmodifiable(stops),
       routeLegs = List.unmodifiable(routeLegs),
       protectedCommitments = List.unmodifiable(protectedCommitments),
       accommodationEvents = List.unmodifiable(accommodationEvents),
       overnightMovements = List.unmodifiable(overnightMovements),
       operatingHoursEvidence = Map.unmodifiable(operatingHoursEvidence),
       diagnostics = List.unmodifiable(diagnostics);
}

class QualifiedMogaCandidate {
  final Map<int, List<String>> destinationIdsByDay;

  /// Full schedule chromosome, including protected appointment-anchor genes.
  final Map<int, List<String>> protectedScheduleGenesByDay;
  final MogaObjectiveVector objectives;
  final MogaFeasibility feasibility;
  final List<QualifiedMogaDaySchedule> days;
  final List<MogaConstraintDiagnostic> constraints;
  final int? paretoFront;
  final double? qualifiedMandatoryCostTotal;
  final String? mandatoryCostCurrency;
  final BudgetBasis? mandatoryCostBudgetBasis;
  final double? effectiveMaximumBudget;
  final List<BudgetCostItem> qualifiedMandatoryCostItems;
  final List<CompletedStopExecutionSnapshot> preservedCompletedStops;

  QualifiedMogaCandidate({
    required Map<int, List<String>> destinationIdsByDay,
    Map<int, List<String>> protectedScheduleGenesByDay = const {},
    required this.objectives,
    required this.feasibility,
    required List<QualifiedMogaDaySchedule> days,
    required List<MogaConstraintDiagnostic> constraints,
    required this.paretoFront,
    this.qualifiedMandatoryCostTotal,
    this.mandatoryCostCurrency,
    this.mandatoryCostBudgetBasis,
    this.effectiveMaximumBudget,
    List<BudgetCostItem> qualifiedMandatoryCostItems = const [],
    List<CompletedStopExecutionSnapshot> preservedCompletedStops = const [],
  }) : destinationIdsByDay = Map.unmodifiable({
         for (final entry in destinationIdsByDay.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       }),
       protectedScheduleGenesByDay = Map.unmodifiable({
         for (final entry in protectedScheduleGenesByDay.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       }),
       days = List.unmodifiable(days),
       constraints = List.unmodifiable(constraints),
       qualifiedMandatoryCostItems = List.unmodifiable(
         qualifiedMandatoryCostItems,
       ),
       preservedCompletedStops = List.unmodifiable(preservedCompletedStops);

  String get stableIdentity => destinationIdsByDay.entries
      .map(
        (entry) =>
            '${entry.key}:${(protectedScheduleGenesByDay[entry.key] ?? entry.value).join(',')}',
      )
      .join('|');
}

class QualifiedMogaOptimizationResult implements DraftOptimizationResult {
  final String itineraryDraftId;
  final PlanningMethod planningMethod;
  final List<String> selectedDestinationIds;
  final List<PreBookedReservation> preservedPreBookedSnapshots;
  final List<CompletedStopExecutionSnapshot> preservedCompletedStops;
  final MogaFeasibility feasibility;
  final QualifiedMogaCandidate? selectedFeasibleCandidate;
  final QualifiedMogaCandidate? reviewableIndeterminateCandidate;
  final List<QualifiedMogaCandidate> evaluatedCandidates;
  final List<QualifiedMogaCandidate> feasibleParetoFront;
  final String selectionPolicy;
  final String searchLimitation;
  final int populationSize;
  final int generations;
  final int? randomSeed;
  final String? routeProviderIdentifier;
  final int? preparedRouteCount;

  QualifiedMogaOptimizationResult({
    required this.itineraryDraftId,
    required this.planningMethod,
    required List<String> selectedDestinationIds,
    required List<PreBookedReservation> preservedPreBookedSnapshots,
    List<CompletedStopExecutionSnapshot> preservedCompletedStops = const [],
    required this.feasibility,
    required this.selectedFeasibleCandidate,
    required this.reviewableIndeterminateCandidate,
    required List<QualifiedMogaCandidate> evaluatedCandidates,
    required List<QualifiedMogaCandidate> feasibleParetoFront,
    required this.selectionPolicy,
    required this.searchLimitation,
    required this.populationSize,
    required this.generations,
    required this.randomSeed,
    required this.routeProviderIdentifier,
    required this.preparedRouteCount,
  }) : selectedDestinationIds = List.unmodifiable(selectedDestinationIds),
       preservedPreBookedSnapshots = List.unmodifiable(
         preservedPreBookedSnapshots,
       ),
       preservedCompletedStops = List.unmodifiable(preservedCompletedStops),
       evaluatedCandidates = List.unmodifiable(evaluatedCandidates),
       feasibleParetoFront = List.unmodifiable(feasibleParetoFront);
}

/// Local qualified MO-GA path. It consumes only an already prepared directed
/// route matrix and makes no provider, database, weather, or network calls.
/// The legacy MogaEngine remains unchanged for backward compatibility.
class QualifiedMogaOptimizer {
  final int populationSize;
  final int generations;
  final double crossoverRate;
  final double mutationRate;
  final int? randomSeed;
  final Random _random;
  final CarsBudgetAssessmentService _budgetAssessment;

  QualifiedMogaOptimizer({
    this.populationSize = 50,
    this.generations = 100,
    this.crossoverRate = 0.8,
    this.mutationRate = 0.2,
    this.randomSeed,
    CarsBudgetAssessmentService budgetAssessment =
        const CarsBudgetAssessmentService(),
  }) : _random = randomSeed == null ? Random() : Random(randomSeed),
       _budgetAssessment = budgetAssessment {
    if (populationSize <= 0 || generations < 0) {
      throw ArgumentError(
        'Population must be positive and generations nonnegative.',
      );
    }
    if (!crossoverRate.isFinite ||
        crossoverRate < 0 ||
        crossoverRate > 1 ||
        !mutationRate.isFinite ||
        mutationRate < 0 ||
        mutationRate > 1) {
      throw ArgumentError('Crossover and mutation rates must be in [0,1].');
    }
  }

  /// Pure single-candidate assessment for review and independent fixtures.
  /// It performs no routing/provider calls.
  QualifiedMogaCandidate evaluateCandidate({
    required PreparedMogaOptimizationInput input,
    required QualifiedMogaScheduleInputs scheduleInputs,
    required Map<int, List<String>> destinationIdsByDay,
    Map<int, List<String>>? protectedScheduleGenesByDay,
    ReservationAwareMogaContext? reservationContext,
  }) {
    final schedule = protectedScheduleGenesByDay ?? destinationIdsByDay;
    final applicable = _workloadVarianceApplicable(input, reservationContext);
    return _evaluateCandidate(
      schedule,
      input,
      scheduleInputs,
      applicable,
      reservationContext,
    );
  }

  /// Exact Pareto first front for a set of fully feasible, comparable
  /// objective vectors. Incomplete or non-feasible candidates are rejected.
  static List<QualifiedMogaCandidate> firstNonDominatedFront(
    Iterable<QualifiedMogaCandidate> candidates,
  ) {
    final values = candidates.toList();
    if (values.isEmpty) return const [];
    final dimensions = values.first.objectives.values?.length;
    if (dimensions == null ||
        values.any(
          (candidate) =>
              candidate.feasibility != MogaFeasibility.feasible ||
              candidate.objectives.values?.length != dimensions,
        )) {
      throw ArgumentError(
        'Pareto candidates must be feasible with complete comparable objective vectors.',
      );
    }
    return List.unmodifiable(
      values.where(
        (candidate) => !values.any(
          (other) =>
              !identical(candidate, other) &&
              _dominatesValues(
                other.objectives.values!,
                candidate.objectives.values!,
              ),
        ),
      ),
    );
  }

  /// Deterministic approved time-first selection from the feasible first front.
  static QualifiedMogaCandidate? selectFinalFeasible(
    Iterable<QualifiedMogaCandidate> candidates,
  ) {
    final front = firstNonDominatedFront(candidates).toList()
      ..sort(_compareFinalSelection);
    return front.isEmpty ? null : front.first;
  }

  QualifiedMogaOptimizationResult optimize({
    required PreparedMogaOptimizationInput input,
    required QualifiedMogaScheduleInputs scheduleInputs,
    ReservationAwareMogaContext? reservationContext,
  }) {
    final guardReasons = _validateInput(input, scheduleInputs);
    if (input.preBookedSnapshots.isNotEmpty && reservationContext == null) {
      guardReasons.add(
        'Reservation-bearing optimization requires the explicit qualified protected-schedule path.',
      );
    }
    if (reservationContext != null) {
      guardReasons.addAll(
        _validateReservationContext(input, reservationContext),
      );
    }
    if (input.requiredTransfers.isNotEmpty) {
      guardReasons.add(
        'Required transfer evidence has no qualified optimizer contract; transfer segments remain unknown.',
      );
    }
    if (guardReasons.isNotEmpty) {
      return _guardedResult(
        input,
        guardReasons,
        completedStops: reservationContext?.completedStops ?? const [],
      );
    }

    final assignedDays = {
      for (final day in input.assignedDays)
        day.dayNumber: List<String>.from(day.destinationIds),
    };
    // Keep objective dimensions fixed for the whole run. Workload variance is
    // useful only when an eligible within-day order or protected-anchor gap can
    // vary; tourist-assigned days are never reassigned by this optimizer.
    final workloadVarianceApplicable = _workloadVarianceApplicable(
      input,
      reservationContext,
    );
    var population = List.generate(
      populationSize,
      (_) => _randomCandidate(assignedDays, input, reservationContext),
    );
    _evaluatePopulation(
      population,
      input,
      scheduleInputs,
      workloadVarianceApplicable,
      reservationContext,
    );
    for (var generation = 0; generation < generations; generation++) {
      _rankAndCrowd(population, workloadVarianceApplicable);
      final offspring = <_QualifiedChromosome>[];
      while (offspring.length < populationSize) {
        final parentA = _tournament(population);
        final parentB = _tournament(population);
        final child = _random.nextDouble() < crossoverRate
            ? _crossover(parentA, parentB)
            : parentA.copy();
        if (_random.nextDouble() < mutationRate) _mutate(child);
        offspring.add(child);
      }
      _evaluatePopulation(
        offspring,
        input,
        scheduleInputs,
        workloadVarianceApplicable,
        reservationContext,
      );
      population = _survivors([
        ...population,
        ...offspring,
      ], workloadVarianceApplicable);
    }
    _rankAndCrowd(population, workloadVarianceApplicable);
    final evaluated = population
        .map((chromosome) => chromosome.result!)
        .toList();
    final feasible = evaluated
        .where((candidate) => candidate.feasibility == MogaFeasibility.feasible)
        .toList();
    final front =
        feasible.where((candidate) => candidate.paretoFront == 0).toList()
          ..sort(_compareFinalSelection);
    final selected = front.isEmpty ? null : front.first;
    final reviewable = selected == null
        ? (evaluated
              .where(
                (candidate) =>
                    candidate.feasibility == MogaFeasibility.indeterminate,
              )
              .toList()
            ..sort((a, b) => a.stableIdentity.compareTo(b.stableIdentity)))
        : <QualifiedMogaCandidate>[];
    final routeCount = input.routeMatrix.entries.values
        .where((evidence) => evidence.isQualified)
        .length;
    final provider = input.routeMatrix.entries.values
        .map((evidence) => evidence.providerIdentifier)
        .whereType<String>()
        .toSet();
    return QualifiedMogaOptimizationResult(
      itineraryDraftId: input.itineraryDraftId,
      planningMethod: input.planningMethod,
      selectedDestinationIds: input.selectedDestinationUuids,
      preservedPreBookedSnapshots: input.preBookedSnapshots,
      preservedCompletedStops: reservationContext?.completedStops ?? const [],
      feasibility: selected != null
          ? MogaFeasibility.feasible
          : reviewable.isNotEmpty
          ? MogaFeasibility.indeterminate
          : MogaFeasibility.infeasible,
      selectedFeasibleCandidate: selected,
      reviewableIndeterminateCandidate: reviewable.isEmpty
          ? null
          : reviewable.first,
      evaluatedCandidates: evaluated,
      feasibleParetoFront: front,
      selectionPolicy:
          'Feasible candidates take priority. Within the first feasible non-dominated front, choose lexicographic minimum travel minutes, then distance km, then applicable workload-utilization variance, then stable itinerary identity. Non-feasible survivors use stable identity ordering, not numeric fitness. Exact double comparison; no tolerance.',
      searchLimitation:
          'A finite genetic search is not proof that no feasible itinerary exists and does not establish global optimality.',
      populationSize: populationSize,
      generations: generations,
      randomSeed: randomSeed,
      routeProviderIdentifier: provider.length == 1 ? provider.single : null,
      preparedRouteCount: routeCount,
    );
  }

  List<String> _validateInput(
    PreparedMogaOptimizationInput input,
    QualifiedMogaScheduleInputs scheduleInputs,
  ) {
    final errors = <String>[];
    if (input.selectedDestinationUuids.isEmpty) {
      errors.add('No selected destinations are available to optimize.');
    }
    if (input.selectedDestinationUuids.toSet().length !=
        input.selectedDestinationUuids.length) {
      errors.add('Selected destination identities are not unique.');
    }
    if (input.assessmentContextId.isEmpty ||
        input.routeMatrix.assessmentContextId != input.assessmentContextId) {
      errors.add(
        'Prepared route evidence belongs to another assessment context.',
      );
    }
    if (scheduleInputs.assessedAt != input.routeMatrix.assessedAt) {
      errors.add(
        'Schedule and route evidence belong to different assessment times; reprepare evidence for a new assessment.',
      );
    }
    if (input.travelMode != input.tripConfiguration.travelMode) {
      errors.add('Prepared route mode does not match the selected trip mode.');
    }
    final assigned = <String>[];
    for (final day in input.assignedDays) {
      if (day.dayNumber < 1 ||
          day.dayNumber > input.tripConfiguration.durationDays) {
        errors.add('Invalid assigned day ${day.dayNumber}.');
      }
      assigned.addAll(day.destinationIds);
      final capacity = scheduleInputs.dailyCapacityMinutes[day.dayNumber];
      if (capacity == null ||
          !capacity.isFinite ||
          capacity < 0 ||
          capacity > 1440) {
        errors.add(
          'Day ${day.dayNumber} lacks a valid explicit daily capacity in [0,1440] minutes.',
        );
      }
      final expectedDate = input.tripConfiguration.startDate?.add(
        Duration(days: day.dayNumber - 1),
      );
      if (expectedDate == null ||
          day.itineraryDate == null ||
          !_sameCalendarDate(expectedDate, day.itineraryDate!)) {
        errors.add(
          'Day ${day.dayNumber} has missing or inconsistent trip-date evidence.',
        );
      }
    }
    if (assigned.toSet().length != assigned.length ||
        assigned.toSet().length != input.selectedDestinationUuids.length ||
        !assigned.toSet().containsAll(input.selectedDestinationUuids)) {
      errors.add(
        'Explicit day assignment does not preserve every selected destination exactly once.',
      );
    }
    final expectedDays = List<int>.generate(
      input.tripConfiguration.durationDays,
      (index) => index + 1,
    ).toSet();
    final actualDays = input.assignedDays.map((day) => day.dayNumber).toSet();
    if (actualDays.length != input.assignedDays.length ||
        actualDays.difference(expectedDays).isNotEmpty ||
        !actualDays.containsAll(expectedDays)) {
      errors.add(
        'The applicable planning-day set is incomplete or duplicated.',
      );
    }
    if (input.tripConfiguration.travelMode == null) {
      errors.add('Selected route travel mode is unavailable.');
    }
    if (input.tripConfiguration.validate().isNotEmpty) {
      errors.addAll(input.tripConfiguration.validate());
    }
    return errors;
  }

  QualifiedMogaOptimizationResult _guardedResult(
    PreparedMogaOptimizationInput input,
    List<String> reasons, {
    List<CompletedStopExecutionSnapshot> completedStops = const [],
  }) {
    final candidate = QualifiedMogaCandidate(
      destinationIdsByDay: {
        for (final day in input.assignedDays) day.dayNumber: day.destinationIds,
      },
      objectives: const MogaObjectiveVector(
        totalDistanceKm: null,
        totalTravelMinutes: null,
        dailyWorkloadUtilizationVariance: null,
        workloadVarianceApplicable: false,
      ),
      feasibility: MogaFeasibility.indeterminate,
      days: const [],
      constraints: reasons
          .map(
            (reason) => MogaConstraintDiagnostic(
              identity: 'input-or-guard',
              status: MogaConstraintStatus.unknown,
              explanation: reason,
            ),
          )
          .toList(),
      paretoFront: null,
      preservedCompletedStops: completedStops,
    );
    return QualifiedMogaOptimizationResult(
      itineraryDraftId: input.itineraryDraftId,
      planningMethod: input.planningMethod,
      selectedDestinationIds: input.selectedDestinationUuids,
      preservedPreBookedSnapshots: input.preBookedSnapshots,
      preservedCompletedStops: completedStops,
      feasibility: MogaFeasibility.indeterminate,
      selectedFeasibleCandidate: null,
      reviewableIndeterminateCandidate: candidate,
      evaluatedCandidates: [candidate],
      feasibleParetoFront: const [],
      selectionPolicy:
          'No selection: required input or reservation guard failed.',
      searchLimitation: reasons.join(' '),
      populationSize: populationSize,
      generations: generations,
      randomSeed: randomSeed,
      routeProviderIdentifier: null,
      preparedRouteCount: null,
    );
  }

  _QualifiedChromosome _randomCandidate(
    Map<int, List<String>> source,
    PreparedMogaOptimizationInput input,
    ReservationAwareMogaContext? context,
  ) {
    final days = <int, List<String>>{};
    for (final entry in source.entries) {
      final flexible = List<String>.from(entry.value)..shuffle(_random);
      if (context == null) {
        days[entry.key] = flexible;
        continue;
      }
      final anchors = _protectedAnchorsForDay(input, context, entry.key);
      final counts = <int>[];
      var lastCount = 0;
      for (var index = 0; index < anchors.length; index++) {
        lastCount += _random.nextInt(flexible.length - lastCount + 1);
        counts.add(lastCount);
      }
      final genes = <String>[];
      var flexibleIndex = 0;
      for (var index = 0; index < anchors.length; index++) {
        while (flexibleIndex < counts[index]) {
          genes.add(flexible[flexibleIndex++]);
        }
        genes.add(anchors[index]);
      }
      genes.addAll(flexible.skip(flexibleIndex));
      days[entry.key] = genes;
    }
    return _QualifiedChromosome(days);
  }

  List<String> _protectedAnchorsForDay(
    PreparedMogaOptimizationInput input,
    ReservationAwareMogaContext context,
    int dayNumber,
  ) {
    final start = input.tripConfiguration.startDate;
    if (start == null) return const [];
    final startDate = DateTime.utc(start.year, start.month, start.day);
    final rows = <({String gene, double at})>[];
    for (final placement in context.commitments) {
      final appointment =
          placement.reservation.effectiveReportedTiming.appointmentTime;
      if (appointment == null) continue;
      final local = appointment.startsAt.toUtc().add(const Duration(hours: 8));
      final date = DateTime.utc(local.year, local.month, local.day);
      final derived = date.difference(startDate).inDays + 1;
      if ((placement.dayNumber ?? derived) == dayNumber) {
        final localMinute =
            local.hour * 60 +
            local.minute +
            (local.second + local.millisecond / 1000) / 60;
        rows.add((
          gene: protectedCommitmentGene(placement.reservation.id),
          at: localMinute,
        ));
      }
    }
    for (final event in context.accommodationEvents.where(
      (item) => item.dayNumber == dayNumber,
    )) {
      rows.add((
        gene: protectedAccommodationEventGene(event.eventId),
        at: event.boundaryMinute,
      ));
    }
    rows.sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : a.gene.compareTo(b.gene);
    });
    return rows.map((row) => row.gene).toList();
  }

  bool _workloadVarianceApplicable(
    PreparedMogaOptimizationInput input,
    ReservationAwareMogaContext? context,
  ) {
    if (input.tripConfiguration.durationDays <= 1) return false;

    for (final day in input.assignedDays) {
      final flexibleStopCount = day.destinationIds
          .where((id) => !isProtectedCommitmentGene(id))
          .length;
      if (flexibleStopCount > 1) return true;

      if (flexibleStopCount == 1 &&
          context != null &&
          _protectedAnchorsForDay(input, context, day.dayNumber).isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  void _evaluatePopulation(
    List<_QualifiedChromosome> population,
    PreparedMogaOptimizationInput input,
    QualifiedMogaScheduleInputs scheduleInputs,
    bool workloadVarianceApplicable,
    ReservationAwareMogaContext? reservationContext,
  ) {
    for (final chromosome in population) {
      chromosome.result = _evaluateCandidate(
        chromosome.days,
        input,
        scheduleInputs,
        workloadVarianceApplicable,
        reservationContext,
      );
    }
  }

  QualifiedMogaCandidate _evaluateCandidate(
    Map<int, List<String>> orders,
    PreparedMogaOptimizationInput input,
    QualifiedMogaScheduleInputs scheduleInputs,
    bool workloadVarianceApplicable,
    ReservationAwareMogaContext? reservationContext,
  ) {
    if (reservationContext != null) {
      return _evaluateProtectedCandidate(
        orders,
        input,
        scheduleInputs,
        workloadVarianceApplicable,
        reservationContext,
      );
    }
    final constraints = <MogaConstraintDiagnostic>[];
    constraints.addAll(
      input.diagnostics.map(
        (message) => MogaConstraintDiagnostic(
          identity: 'prepared-input-diagnostic',
          status: MogaConstraintStatus.unknown,
          explanation: message,
        ),
      ),
    );
    final dayResults = <QualifiedMogaDaySchedule>[];
    var totalDistance = 0.0;
    var totalTravel = 0.0;
    var totalDistanceComplete = true;
    var totalTravelComplete = true;
    var allWorkloadsComplete = true;
    final utilizations = <double>[];
    for (final day in input.assignedDays) {
      final order = orders[day.dayNumber] ?? const <String>[];
      final capacity = scheduleInputs.dailyCapacityMinutes[day.dayNumber];
      final date = day.itineraryDate;
      final mode = input.travelMode;
      final dayResult = _evaluateDay(
        input: input,
        order: order,
        dayNumber: day.dayNumber,
        date: date,
        mode: mode,
        capacityMinutes: capacity,
        startMinute: scheduleInputs.dailyStartMinute[day.dayNumber],
        scheduleInputs: scheduleInputs,
      );
      dayResults.add(dayResult);
      constraints.addAll(dayResult.diagnostics);
      if (dayResult.travelDistanceKm == null) {
        totalDistanceComplete = false;
      } else {
        totalDistance += dayResult.travelDistanceKm!;
      }
      if (dayResult.travelMinutes == null) {
        totalTravelComplete = false;
      } else {
        totalTravel += dayResult.travelMinutes!;
      }
      if (dayResult.utilization == null) {
        allWorkloadsComplete = false;
      } else {
        utilizations.add(dayResult.utilization!);
      }
    }
    if (!totalDistance.isFinite || totalDistance < 0) {
      totalDistanceComplete = false;
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'total-travel-distance',
          status: MogaConstraintStatus.unknown,
          explanation: 'Summed route distance is non-finite or invalid.',
        ),
      );
    }
    if (!totalTravel.isFinite || totalTravel < 0) {
      totalTravelComplete = false;
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'total-travel-time',
          status: MogaConstraintStatus.unknown,
          explanation: 'Summed route duration is non-finite or invalid.',
        ),
      );
    }
    _evaluateBudget(
      input,
      orders.values.expand((value) => value).toSet(),
      constraints,
    );
    final budgetDiagnostic = constraints.reversed.firstWhereOrNull(
      (diagnostic) => diagnostic.identity == 'maximum-budget',
    );
    final budgetTotalIsComplete =
        budgetDiagnostic != null &&
        (budgetDiagnostic.status == MogaConstraintStatus.satisfied ||
            (budgetDiagnostic.status == MogaConstraintStatus.violated &&
                budgetDiagnostic.explanation.startsWith(
                  'Qualified mandatory itinerary cost',
                )));
    final qualifiedCostTotal = budgetTotalIsComplete
        ? budgetDiagnostic.observedValue
        : null;
    final selectedIds = orders.values.expand((value) => value).toSet();
    final qualifiedCostItems = qualifiedCostTotal == null
        ? const <BudgetCostItem>[]
        : [
            ...selectedIds.expand(
              (id) =>
                  input.mandatoryCostEvidence[id]?.costs.where(
                    (item) => item.mandatory == true,
                  ) ??
                  const <BudgetCostItem>[],
            ),
            ...input.preBookedSnapshots.expand(
              (reservation) =>
                  input.mandatoryArrangementCostEvidence[reservation.id]?.costs
                      .where((item) => item.mandatory == true) ??
                  const <BudgetCostItem>[],
            ),
          ].fold<List<BudgetCostItem>>([], (unique, item) {
            if (unique.any((existing) => existing.id == item.id)) return unique;
            return [...unique, item];
          });
    for (final transfer in input.requiredTransfers) {
      constraints.add(
        MogaConstraintDiagnostic(
          identity: 'required-transfer',
          status: MogaConstraintStatus.unknown,
          routeIdentity:
              '${transfer.fromDestinationId}->${transfer.toDestinationId}',
          explanation:
              'Qualified ${transfer.kind.name} evidence is not present; no road or ferry route is inferred.',
        ),
      );
    }
    final calculatedVariance =
        workloadVarianceApplicable && allWorkloadsComplete
        ? _populationVariance(utilizations)
        : null;
    final variance =
        calculatedVariance != null &&
            calculatedVariance.isFinite &&
            calculatedVariance >= 0
        ? calculatedVariance
        : null;
    if (calculatedVariance != null && variance == null) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'daily-workload-variance',
          status: MogaConstraintStatus.unknown,
          explanation: 'Calculated workload variance is non-finite or invalid.',
        ),
      );
    }
    if (workloadVarianceApplicable && !allWorkloadsComplete) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'daily-workload-variance',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Daily workload utilization is incomplete for one or more applicable days.',
        ),
      );
    }
    final objectives = MogaObjectiveVector(
      totalDistanceKm: totalDistanceComplete ? totalDistance : null,
      totalTravelMinutes: totalTravelComplete ? totalTravel : null,
      dailyWorkloadUtilizationVariance: variance,
      workloadVarianceApplicable: workloadVarianceApplicable,
    );
    if (!objectives.isComplete) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'objective-completeness',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Required qualified objective evidence is incomplete; no numeric substitute is used.',
        ),
      );
    }
    final status = _aggregateFeasibility(constraints);
    return QualifiedMogaCandidate(
      destinationIdsByDay: orders,
      objectives: objectives,
      feasibility: status,
      days: dayResults,
      constraints: constraints,
      paretoFront: null,
      qualifiedMandatoryCostTotal: qualifiedCostTotal,
      mandatoryCostCurrency: qualifiedCostTotal == null
          ? null
          : input.tripConfiguration.currency?.trim().toUpperCase(),
      mandatoryCostBudgetBasis: qualifiedCostTotal == null
          ? null
          : input.tripConfiguration.budgetBasis,
      effectiveMaximumBudget: qualifiedCostTotal == null
          ? null
          : budgetDiagnostic?.limit,
      qualifiedMandatoryCostItems: qualifiedCostItems,
    );
  }

  List<String> _validateReservationContext(
    PreparedMogaOptimizationInput input,
    ReservationAwareMogaContext context,
  ) {
    final errors = <String>[];
    final hasExecutionOrigin =
        context.executionOriginEndpointIdentity?.trim().isNotEmpty ?? false;
    if (hasExecutionOrigin != (context.executionAssessmentAt != null) ||
        hasExecutionOrigin != (context.executionDayNumber != null) ||
        context.executionAssessmentAt != null &&
            !context.executionAssessmentAt!.isUtc ||
        context.executionDayNumber != null &&
            (context.executionDayNumber! < 1 ||
                context.executionDayNumber! >
                    input.tripConfiguration.durationDays)) {
      errors.add(
        'Execution origin, UTC assessment time, and applicable trip day must be supplied together and valid.',
      );
    }
    if (hasExecutionOrigin) {
      final knownEndpoints = <String>{
        ...input.destinationEndpoints.keys,
        ...input.suppliedOrigins.map((item) => item.identity),
        ...input.commitmentEndpoints.map((item) => item.identity),
      };
      if (!knownEndpoints.contains(context.executionOriginEndpointIdentity)) {
        errors.add(
          'Current execution origin must use an identity present in prepared route endpoints.',
        );
      }
    }
    final snapshotIds = input.preBookedSnapshots.map((item) => item.id).toSet();
    final placementIds = context.commitments
        .map((placement) => placement.reservation.id)
        .toList();
    if (placementIds.toSet().length != placementIds.length ||
        placementIds.toSet().length != snapshotIds.length ||
        !placementIds.toSet().containsAll(snapshotIds)) {
      errors.add(
        'Protected scheduling context must preserve every arrangement identity exactly once.',
      );
    }
    final commitmentEndpointIdentities = input.commitmentEndpoints
        .where((endpoint) => endpoint.kind == OptimizerEndpointKind.commitment)
        .map((endpoint) => endpoint.identity)
        .toSet();
    for (final placement in context.commitments) {
      if (placement.endpointIdentity.trim().isEmpty) {
        errors.add(
          'Arrangement ${placement.reservation.id} lacks a stable supplied endpoint identity.',
        );
      } else if (!commitmentEndpointIdentities.contains(
        placement.endpointIdentity,
      )) {
        // Keep the path available for Indeterminate output, but record that
        // endpoint qualification is unavailable in the result.
      }
      final snapshot = input.preBookedSnapshots
          .where((item) => item.id == placement.reservation.id)
          .firstOrNull;
      if (snapshot == null ||
          !_sameReservationSnapshot(snapshot, placement.reservation)) {
        errors.add(
          'Protected arrangement ${placement.reservation.id} differs from its prepared tourist-reported snapshot.',
        );
      }
    }
    for (final entry in context.appointmentToDestinationId.entries) {
      if (!snapshotIds.contains(entry.key) ||
          !input.selectedDestinationUuids.contains(entry.value)) {
        errors.add(
          'Visit-to-arrangement associations must reference an existing arrangement and selected destination.',
        );
      }
    }
    final accommodationEventIds = <String>{};
    for (final event in context.accommodationEvents) {
      final placement = context.commitments
          .where((item) => item.reservation.id == event.reservationId)
          .firstOrNull;
      if (event.eventId.trim().isEmpty ||
          !accommodationEventIds.add(event.eventId) ||
          event.dayNumber < 1 ||
          event.dayNumber > input.tripConfiguration.durationDays ||
          placement == null ||
          placement.reservation.type !=
              PreBookedReservationType.accommodation ||
          placement.endpointIdentity != event.endpointIdentity ||
          !input.commitmentEndpoints.any(
            (endpoint) =>
                endpoint.identity == event.endpointIdentity && endpoint.isValid,
          )) {
        errors.add(
          'Protected accommodation events must uniquely reference an applicable accommodation arrangement and prepared endpoint.',
        );
      }
    }
    final movementIds = <String>{};
    for (final movement in context.overnightMovements) {
      final endpoints = <String>{
        ...input.destinationEndpoints.keys,
        ...input.suppliedOrigins.map((item) => item.identity),
        ...input.commitmentEndpoints.map((item) => item.identity),
      };
      if (movement.movementId.trim().isEmpty ||
          !movementIds.add(movement.movementId) ||
          movement.dayNumber < 1 ||
          movement.dayNumber >= input.tripConfiguration.durationDays ||
          movement.fromEndpointIdentity.trim().isEmpty ||
          movement.toEndpointIdentity.trim().isEmpty ||
          !endpoints.contains(movement.fromEndpointIdentity) ||
          !endpoints.contains(movement.toEndpointIdentity)) {
        errors.add(
          'Overnight movements require unique identities, consecutive trip days, and prepared directed-route endpoints.',
        );
      }
    }
    final continuityIds = <String>{};
    for (final continuity in context.unresolvedOvernightContinuities) {
      if (continuity.relationshipId.trim().isEmpty ||
          !continuityIds.add(continuity.relationshipId) ||
          continuity.dayNumber < 1 ||
          continuity.dayNumber >= input.tripConfiguration.durationDays) {
        errors.add(
          'Unresolved overnight continuity markers require unique identities and a following trip day.',
        );
      }
    }
    for (final continuity in context.sameLocationOvernightContinuities) {
      if (continuity.relationshipId.trim().isEmpty ||
          !continuityIds.add(continuity.relationshipId) ||
          continuity.dayNumber < 1 ||
          continuity.dayNumber >= input.tripConfiguration.durationDays ||
          continuity.endpointIdentity.trim().isEmpty) {
        errors.add(
          'Same-location overnight relationships require unique identities, a following trip day, and an explicit endpoint.',
        );
      }
    }
    final completedIds = <String>{};
    for (final completed in context.completedStops) {
      if (completed.destinationId.trim().isEmpty ||
          !completedIds.add(completed.destinationId)) {
        errors.add(
          'Completed-stop snapshot identities must be unique and nonempty.',
        );
      }
      if (input.selectedDestinationUuids.contains(completed.destinationId)) {
        errors.add(
          'Completed stops cannot be reinserted into the mutable destination chromosome.',
        );
      }
      if (completed.actualStartedAt != null &&
              !completed.actualStartedAt!.isUtc ||
          completed.actualCompletedAt != null &&
              !completed.actualCompletedAt!.isUtc ||
          completed.actualStartedAt != null &&
              completed.actualCompletedAt != null &&
              completed.actualCompletedAt!.isBefore(
                completed.actualStartedAt!,
              )) {
        errors.add('Completed-stop execution timestamps are invalid.');
      }
    }
    return errors;
  }

  bool _sameReservationSnapshot(
    PreBookedReservation prepared,
    PreBookedReservation placed,
  ) {
    final baseMatches =
        prepared.id == placed.id &&
        prepared.type == placed.type &&
        prepared.nameSnapshot == placed.nameSnapshot &&
        prepared.otherDescription == placed.otherDescription &&
        prepared.establishmentId == placed.establishmentId &&
        prepared.destinationId == placed.destinationId &&
        prepared.locationSnapshot == placed.locationSnapshot &&
        prepared.latitude == placed.latitude &&
        prepared.longitude == placed.longitude &&
        prepared.locationSource == placed.locationSource &&
        prepared.notes == placed.notes &&
        prepared.createdAt == placed.createdAt &&
        prepared.updatedAt == placed.updatedAt &&
        ReservationTimingSnapshot(
          appointmentTime: prepared.appointmentTime,
          accommodationStay: prepared.accommodationStay,
        ).sameAs(
          ReservationTimingSnapshot(
            appointmentTime: placed.appointmentTime,
            accommodationStay: placed.accommodationStay,
          ),
        );
    if (!baseMatches ||
        prepared.extensionHistory.length != placed.extensionHistory.length ||
        !prepared.effectiveReportedTiming.sameAs(
          placed.effectiveReportedTiming,
        )) {
      return false;
    }
    for (var index = 0; index < prepared.extensionHistory.length; index++) {
      final a = prepared.extensionHistory[index];
      final b = placed.extensionHistory[index];
      if (a.revisionId != b.revisionId ||
          a.sequence != b.sequence ||
          a.kind != b.kind ||
          a.reportedAt != b.reportedAt ||
          a.itineraryDraftId != b.itineraryDraftId ||
          a.reason != b.reason ||
          !a.originalTiming.sameAs(b.originalTiming) ||
          !a.previousEffectiveTiming.sameAs(b.previousEffectiveTiming) ||
          !a.reportedTiming.sameAs(b.reportedTiming)) {
        return false;
      }
    }
    return true;
  }

  QualifiedMogaCandidate _evaluateProtectedCandidate(
    Map<int, List<String>> orders,
    PreparedMogaOptimizationInput input,
    QualifiedMogaScheduleInputs scheduleInputs,
    bool workloadVarianceApplicable,
    ReservationAwareMogaContext reservationContext,
  ) {
    final constraints = <MogaConstraintDiagnostic>[
      ...input.diagnostics.map(
        (message) => MogaConstraintDiagnostic(
          identity: 'prepared-input-diagnostic',
          status: MogaConstraintStatus.unknown,
          explanation: message,
        ),
      ),
    ];
    final days = <QualifiedMogaDaySchedule>[];
    final protectedCommitments = <ProtectedCommitmentSchedule>[];
    final genesByDay = <int, List<String>>{};
    final flexibleByDay = <int, List<String>>{};
    var distance = 0.0;
    var travel = 0.0;
    var distanceComplete = true;
    var travelComplete = true;
    var varianceComplete = true;
    final utilizations = <double>[];
    const scheduler = ReservationAwareMogaScheduler();
    for (final day in input.assignedDays) {
      final genes = List<String>.from(orders[day.dayNumber] ?? const []);
      final existing = genes.where(isProtectedCommitmentGene).toSet();
      for (final anchor in _protectedAnchorsForDay(
        input,
        reservationContext,
        day.dayNumber,
      )) {
        if (!existing.contains(anchor)) genes.add(anchor);
      }
      genesByDay[day.dayNumber] = genes;
      flexibleByDay[day.dayNumber] = genes
          .where((gene) => !isProtectedCommitmentGene(gene))
          .toList();
    }
    for (final day in input.assignedDays) {
      final evaluation = scheduler.evaluateDay(
        input: input,
        scheduleInputs: scheduleInputs,
        context: reservationContext,
        day: day,
        scheduleGenes: genesByDay[day.dayNumber] ?? const [],
      );
      constraints.addAll(evaluation.diagnostics);
      protectedCommitments.addAll(evaluation.commitments);
      if (evaluation.travelDistanceKm == null) {
        distanceComplete = false;
      } else {
        distance += evaluation.travelDistanceKm!;
      }
      if (evaluation.travelMinutes == null) {
        travelComplete = false;
      } else {
        travel += evaluation.travelMinutes!;
      }
      if (evaluation.utilization == null) {
        varianceComplete = false;
      } else {
        utilizations.add(evaluation.utilization!);
      }
      days.add(
        QualifiedMogaDaySchedule(
          dayNumber: day.dayNumber,
          itineraryDate: day.itineraryDate,
          destinationIds: flexibleByDay[day.dayNumber] ?? const [],
          travelDistanceKm: evaluation.travelDistanceKm,
          travelMinutes: evaluation.travelMinutes,
          visitMinutes:
              evaluation.flexibleVisitMinutes == null ||
                  evaluation.commitmentMinutes == null
              ? null
              : evaluation.flexibleVisitMinutes! +
                    evaluation.commitmentMinutes!,
          flexibleVisitMinutes: evaluation.flexibleVisitMinutes,
          protectedServiceMinutes: evaluation.commitmentMinutes,
          requiredWaitingMinutes: evaluation.requiredWaitingMinutes,
          scheduledWorkloadMinutes: evaluation.workloadMinutes,
          availableCapacityMinutes:
              scheduleInputs.dailyCapacityMinutes[day.dayNumber],
          remainingCapacityMinutes: evaluation.remainingCapacityMinutes,
          utilization: evaluation.utilization,
          stops: evaluation.stops,
          routeLegs: evaluation.routeLegs,
          protectedCommitments: evaluation.commitments,
          accommodationEvents: evaluation.accommodationEvents,
          overnightMovements: evaluation.overnightMovements,
          operatingHoursEvidence:
              scheduleInputs.operatingHours[day.dayNumber] ?? const {},
          diagnostics: evaluation.diagnostics,
        ),
      );
    }
    final selectedIds = orders.values
        .expand((items) => items)
        .where((gene) => !isProtectedCommitmentGene(gene))
        .toSet();
    _evaluateBudget(input, selectedIds, constraints);
    if (reservationContext.completedStops.any(
      (stop) =>
          stop.actualStartedAt == null ||
          stop.actualCompletedAt == null ||
          stop.sourceReference == null ||
          stop.sourceReference!.trim().isEmpty,
    )) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'completed-stop-history',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Completed-stop identity is preserved, but actual execution timing or provenance is incomplete.',
        ),
      );
    } else if (reservationContext.completedStops.isNotEmpty) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'completed-stop-history',
          status: MogaConstraintStatus.satisfied,
          explanation:
              'Completed stops remain in protected history and outside the flexible chromosome.',
        ),
      );
    }
    final variance = workloadVarianceApplicable && varianceComplete
        ? _populationVariance(utilizations)
        : null;
    if (workloadVarianceApplicable && !varianceComplete) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'daily-workload-variance',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Daily utilization is unavailable for one or more applicable days.',
        ),
      );
    }
    final objectives = MogaObjectiveVector(
      totalDistanceKm: distanceComplete ? distance : null,
      totalTravelMinutes: travelComplete ? travel : null,
      dailyWorkloadUtilizationVariance: variance,
      workloadVarianceApplicable: workloadVarianceApplicable,
    );
    if (!objectives.isComplete) {
      constraints.add(
        const MogaConstraintDiagnostic(
          identity: 'objective-completeness',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Reservation-aware required route or workload objective evidence is incomplete.',
        ),
      );
    }
    final budgetDiagnostic = constraints.reversed.firstWhereOrNull(
      (diagnostic) => diagnostic.identity == 'maximum-budget',
    );
    final qualifiedCostTotal =
        budgetDiagnostic != null &&
            (budgetDiagnostic.status == MogaConstraintStatus.satisfied ||
                (budgetDiagnostic.status == MogaConstraintStatus.violated &&
                    budgetDiagnostic.explanation.startsWith(
                      'Qualified mandatory itinerary cost',
                    )))
        ? budgetDiagnostic.observedValue
        : null;
    final qualifiedCostItems = qualifiedCostTotal == null
        ? const <BudgetCostItem>[]
        : [
            ...selectedIds.expand(
              (id) =>
                  input.mandatoryCostEvidence[id]?.costs.where(
                    (item) => item.mandatory == true,
                  ) ??
                  const <BudgetCostItem>[],
            ),
            ...input.preBookedSnapshots.expand(
              (reservation) =>
                  input.mandatoryArrangementCostEvidence[reservation.id]?.costs
                      .where((item) => item.mandatory == true) ??
                  const <BudgetCostItem>[],
            ),
          ].fold<List<BudgetCostItem>>([], (unique, item) {
            if (unique.any((existing) => existing.id == item.id)) return unique;
            return [...unique, item];
          });
    final status = _aggregateFeasibility(constraints);
    return QualifiedMogaCandidate(
      destinationIdsByDay: flexibleByDay,
      protectedScheduleGenesByDay: genesByDay,
      objectives: objectives,
      feasibility: status,
      days: days,
      constraints: constraints,
      paretoFront: null,
      qualifiedMandatoryCostTotal: qualifiedCostTotal,
      mandatoryCostCurrency: qualifiedCostTotal == null
          ? null
          : input.tripConfiguration.currency?.trim().toUpperCase(),
      mandatoryCostBudgetBasis: qualifiedCostTotal == null
          ? null
          : input.tripConfiguration.budgetBasis,
      effectiveMaximumBudget: budgetDiagnostic?.limit,
      qualifiedMandatoryCostItems: qualifiedCostItems,
      preservedCompletedStops: reservationContext.completedStops,
    );
  }

  QualifiedMogaDaySchedule _evaluateDay({
    required PreparedMogaOptimizationInput input,
    required List<String> order,
    required int dayNumber,
    required DateTime? date,
    required PreferredTravelMode? mode,
    required double? capacityMinutes,
    required double? startMinute,
    required QualifiedMogaScheduleInputs scheduleInputs,
  }) {
    final diagnostics = <MogaConstraintDiagnostic>[];
    for (final id in order) {
      final eligibility = scheduleInputs.destinationEligibility[id];
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'destination-eligibility',
          status: eligibility == true
              ? MogaConstraintStatus.satisfied
              : eligibility == false
              ? MogaConstraintStatus.violated
              : MogaConstraintStatus.unknown,
          destinationId: id,
          dayNumber: dayNumber,
          explanation: eligibility == true
              ? 'Destination eligibility is established.'
              : eligibility == false
              ? 'Destination is ineligible under the supplied eligibility evidence.'
              : 'Destination eligibility evidence is missing.',
        ),
      );
    }
    double? routeKm;
    double? routeMinutes;
    final stopSchedules = <QualifiedMogaStopSchedule>[];
    final routeLegs = <PreparedRouteEvidence>[];
    final visitDurations = <String, double>{};
    final day = input.assignedDays.firstWhere(
      (item) => item.dayNumber == dayNumber,
    );
    if (date == null || mode == null) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'qualified-route',
          status: MogaConstraintStatus.unknown,
          dayNumber: dayNumber,
          explanation: 'Route date or travel mode is unavailable.',
        ),
      );
    } else {
      final evaluation = const PreparedRouteEvaluator().evaluate(
        matrix: input.routeMatrix,
        assessmentContextId: input.assessmentContextId,
        itineraryDate: date,
        mode: mode,
        origin: day.suppliedOrigin,
        destinationIdsInOrder: order,
        destinationEndpoints: input.destinationEndpoints,
        visitDurationEvidence: input.visitDurationEvidence,
      );
      routeLegs.addAll(evaluation.legs);
      for (final message in evaluation.diagnostics) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'qualified-route-or-visit-duration',
            status: MogaConstraintStatus.unknown,
            dayNumber: dayNumber,
            explanation: message,
          ),
        );
      }
      for (final leg in evaluation.legs) {
        if (!leg.isQualified ||
            leg.distanceKm == null ||
            leg.durationMinutes == null) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'required-route-leg',
              status: MogaConstraintStatus.unknown,
              dayNumber: dayNumber,
              routeIdentity: '${leg.from.identity}->${leg.to.identity}',
              explanation: leg.reason,
            ),
          );
        }
      }
      final validTotals =
          evaluation.totalDistanceKm != null &&
          evaluation.totalDistanceKm!.isFinite &&
          evaluation.totalDistanceKm! >= 0 &&
          evaluation.totalTravelMinutes != null &&
          evaluation.totalTravelMinutes!.isFinite &&
          evaluation.totalTravelMinutes! >= 0;
      if (evaluation.diagnostics.isEmpty && validTotals) {
        routeKm = evaluation.totalDistanceKm;
        routeMinutes = evaluation.totalTravelMinutes;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'required-route-legs',
            status: MogaConstraintStatus.satisfied,
            dayNumber: dayNumber,
            explanation: 'All required directed route legs are qualified.',
          ),
        );
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'visit-duration-evidence',
            status: MogaConstraintStatus.satisfied,
            dayNumber: dayNumber,
            explanation: 'All planned visit durations are qualified.',
          ),
        );
      } else if (evaluation.diagnostics.isEmpty) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'qualified-route-totals',
            status: MogaConstraintStatus.unknown,
            dayNumber: dayNumber,
            explanation: 'Route totals are non-finite or invalid.',
          ),
        );
      }
      for (final id in order) {
        final evidence = input.visitDurationEvidence[id];
        if (evidence == null ||
            evidence.candidateDestinationIdentifier != id ||
            evidence.availability != CarsTimeEvidenceAvailability.available ||
            evidence.qualification != CarsTimeEvidenceQualification.verified ||
            evidence.sourceReference.trim().isEmpty ||
            evidence.evidenceAt.isAfter(input.routeMatrix.assessedAt) ||
            evidence.retrievedAt == null ||
            evidence.retrievedAt!.isAfter(input.routeMatrix.assessedAt) ||
            evidence.validUntil == null ||
            evidence.validUntil!.isBefore(input.routeMatrix.assessedAt) ||
            !evidence.duration.isFinite ||
            evidence.duration < 0) {
          continue;
        }
        final minutes = evidence.durationUnit.toMinutes(evidence.duration);
        if (minutes.isFinite && minutes >= 0) visitDurations[id] = minutes;
      }
    }

    final completeVisitMinutes = order.every(visitDurations.containsKey)
        ? order.fold<double>(0, (sum, id) => sum + visitDurations[id]!)
        : null;
    if (startMinute != null &&
        (!startMinute.isFinite || startMinute < 0 || startMinute >= 1440)) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-start-time',
          status: MogaConstraintStatus.unknown,
          dayNumber: dayNumber,
          explanation: 'Daily start minute is invalid.',
        ),
      );
      startMinute = null;
    }
    var waiting = 0.0;
    var arrival = startMinute;
    var openingUnknown = false;
    var openingViolated = false;
    for (var index = 0; index < order.length; index++) {
      final id = order[index];
      final visitMinutes = visitDurations[id];
      final leg = date == null || mode == null
          ? null
          : input.routeMatrix[DirectedRouteKey(
              index == 0
                  ? day.suppliedOrigin?.identity ?? ''
                  : order[index - 1],
              id,
              itineraryDate: date,
              mode: mode,
            )];
      final travel = leg?.isQualified == true ? leg!.durationMinutes : null;
      if (arrival != null && travel != null) {
        arrival += travel;
      } else {
        arrival = null;
      }
      var visitStart = arrival;
      var visitEnd = visitStart == null || visitMinutes == null
          ? null
          : visitStart + visitMinutes;
      var wait = 0.0;
      final hours = date == null
          ? null
          : scheduleInputs.operatingHours[dayNumber]?[id];
      if (hours == null ||
          hours.destinationId != id ||
          hours.dayNumber != dayNumber ||
          date == null ||
          !_sameCalendarDate(hours.itineraryDate, date)) {
        openingUnknown = true;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'operating-hours',
            status: MogaConstraintStatus.unknown,
            destinationId: id,
            dayNumber: dayNumber,
            explanation:
                'Applicable operating-hours evidence is missing or context-mismatched; unrestricted access is not assumed.',
          ),
        );
      } else if (hours.status == OperatingHoursEvidenceStatus.notApplicable) {
        if (_qualifiedNotApplicable(hours, input.routeMatrix.assessedAt)) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'operating-hours',
              status: MogaConstraintStatus.notApplicable,
              destinationId: id,
              dayNumber: dayNumber,
              explanation:
                  'The qualified source established that operating-hour intervals do not apply.',
            ),
          );
        } else {
          openingUnknown = true;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'operating-hours',
              status: MogaConstraintStatus.unknown,
              destinationId: id,
              dayNumber: dayNumber,
              explanation:
                  'The not-applicable operating-hours declaration lacks current source provenance.',
            ),
          );
        }
      } else if (!_qualifiedHours(hours, input.routeMatrix.assessedAt)) {
        openingUnknown = true;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'operating-hours',
            status: MogaConstraintStatus.unknown,
            destinationId: id,
            dayNumber: dayNumber,
            explanation:
                'Operating-hour evidence is missing, stale, invalid, incomplete, or lacks provenance.',
          ),
        );
      } else if (hours.status == OperatingHoursEvidenceStatus.qualified) {
        if (arrival == null || visitMinutes == null) {
          openingUnknown = true;
        } else if (startMinute == null) {
          openingUnknown = true;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'operating-hours-schedule',
              status: MogaConstraintStatus.unknown,
              destinationId: id,
              dayNumber: dayNumber,
              explanation:
                  'Clock time is needed to evaluate qualified operating intervals.',
            ),
          );
        } else {
          final windows = [...hours.intervals]
            ..sort((a, b) => a.opensAtMinute.compareTo(b.opensAtMinute));
          final matching = windows
              .where((window) => window.isValid)
              .firstWhereOrNull(
                (window) =>
                    max(arrival!, window.opensAtMinute) + visitMinutes <=
                    window.closesAtMinute,
              );
          if (matching == null) {
            openingViolated = true;
            diagnostics.add(
              MogaConstraintDiagnostic(
                identity: 'operating-hours-fit',
                status: MogaConstraintStatus.violated,
                destinationId: id,
                dayNumber: dayNumber,
                explanation:
                    'The qualified visit duration cannot fit in any supplied operating interval.',
              ),
            );
          } else {
            visitStart = max(arrival, matching.opensAtMinute);
            wait = visitStart - arrival;
            visitEnd = visitStart + visitMinutes;
            diagnostics.add(
              MogaConstraintDiagnostic(
                identity: 'operating-hours-fit',
                status: MogaConstraintStatus.satisfied,
                destinationId: id,
                dayNumber: dayNumber,
                explanation:
                    'Visit fits in a supplied qualified operating interval.',
              ),
            );
          }
        }
      }
      if (visitEnd != null && visitEnd > 1440) {
        openingUnknown = true;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'unsupported-cross-day-schedule',
            status: MogaConstraintStatus.unknown,
            destinationId: id,
            dayNumber: dayNumber,
            explanation:
                'The supplied day clock runs past Asia/Manila midnight; no cross-day continuation or overnight origin is inferred.',
          ),
        );
        arrival = null;
        visitStart = null;
        visitEnd = null;
      }
      waiting += wait;
      stopSchedules.add(
        QualifiedMogaStopSchedule(
          destinationId: id,
          dayNumber: dayNumber,
          arrivalMinute: arrival,
          visitStartMinute: visitStart,
          visitEndMinute: visitEnd,
          travelMinutes: travel,
          visitMinutes: visitMinutes,
          requiredWaitingMinutes: wait,
        ),
      );
      arrival = visitEnd;
    }
    final timeComplete = routeMinutes != null && completeVisitMinutes != null;
    final workload = timeComplete && !openingUnknown && !openingViolated
        ? routeMinutes + completeVisitMinutes + waiting
        : null;
    final partialLowerBound = _knownWorkloadLowerBound(
      input: input,
      order: order,
      day: day,
      dayNumber: dayNumber,
      capacity: capacityMinutes,
    );
    if (capacityMinutes == null ||
        !capacityMinutes.isFinite ||
        capacityMinutes < 0) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-time-capacity',
          status: MogaConstraintStatus.unknown,
          dayNumber: dayNumber,
          explanation: 'Positive daily capacity is unavailable.',
        ),
      );
    } else if (workload != null) {
      final over = workload > capacityMinutes;
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-time-capacity',
          status: over
              ? MogaConstraintStatus.violated
              : MogaConstraintStatus.satisfied,
          dayNumber: dayNumber,
          explanation: over
              ? 'Scheduled workload exceeds daily capacity.'
              : 'Scheduled workload is within daily capacity.',
          observedValue: workload,
          limit: capacityMinutes,
        ),
      );
    } else if (partialLowerBound != null &&
        partialLowerBound > capacityMinutes) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-time-capacity',
          status: MogaConstraintStatus.violated,
          dayNumber: dayNumber,
          explanation:
              'Known nonnegative partial workload already exceeds daily capacity.',
          observedValue: partialLowerBound,
          limit: capacityMinutes,
        ),
      );
    } else {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-time-capacity',
          status: MogaConstraintStatus.unknown,
          dayNumber: dayNumber,
          explanation: 'Required workload evidence is incomplete.',
        ),
      );
    }
    if (workload != null && capacityMinutes != null && capacityMinutes >= 0) {
      final remaining = capacityMinutes - workload;
      return QualifiedMogaDaySchedule(
        dayNumber: dayNumber,
        itineraryDate: date,
        destinationIds: order,
        travelDistanceKm: routeKm,
        travelMinutes: routeMinutes,
        visitMinutes: completeVisitMinutes,
        requiredWaitingMinutes: waiting,
        scheduledWorkloadMinutes: workload,
        availableCapacityMinutes: capacityMinutes,
        remainingCapacityMinutes: remaining,
        utilization: capacityMinutes > 0 ? workload / capacityMinutes : null,
        stops: stopSchedules,
        routeLegs: routeLegs,
        operatingHoursEvidence:
            scheduleInputs.operatingHours[dayNumber] ?? const {},
        diagnostics: diagnostics,
      );
    }
    return QualifiedMogaDaySchedule(
      dayNumber: dayNumber,
      itineraryDate: date,
      destinationIds: order,
      travelDistanceKm: routeKm,
      travelMinutes: routeMinutes,
      visitMinutes: completeVisitMinutes,
      requiredWaitingMinutes: waiting,
      scheduledWorkloadMinutes: null,
      availableCapacityMinutes: capacityMinutes,
      remainingCapacityMinutes: null,
      utilization: null,
      stops: stopSchedules,
      routeLegs: routeLegs,
      operatingHoursEvidence:
          scheduleInputs.operatingHours[dayNumber] ?? const {},
      diagnostics: diagnostics,
    );
  }

  double? _knownWorkloadLowerBound({
    required PreparedMogaOptimizationInput input,
    required List<String> order,
    required PreparedOptimizerDay day,
    required int dayNumber,
    required double? capacity,
  }) {
    if (order.isEmpty) return 0;
    var total = 0.0;
    var previous = day.suppliedOrigin?.identity;
    for (final id in order) {
      if (previous != null &&
          day.itineraryDate != null &&
          input.travelMode != null) {
        final route =
            input.routeMatrix[DirectedRouteKey(
              previous,
              id,
              itineraryDate: day.itineraryDate!,
              mode: input.travelMode!,
            )];
        if (route?.isQualified == true && route!.durationMinutes != null) {
          total += route.durationMinutes!;
        }
      }
      final evidence = input.visitDurationEvidence[id];
      if (evidence != null &&
          evidence.candidateDestinationIdentifier == id &&
          evidence.availability == CarsTimeEvidenceAvailability.available &&
          evidence.qualification == CarsTimeEvidenceQualification.verified &&
          evidence.sourceReference.trim().isNotEmpty &&
          evidence.retrievedAt != null &&
          !evidence.retrievedAt!.isAfter(input.routeMatrix.assessedAt) &&
          evidence.validUntil != null &&
          !evidence.validUntil!.isBefore(input.routeMatrix.assessedAt) &&
          evidence.duration.isFinite &&
          evidence.duration >= 0) {
        final minutes = evidence.durationUnit.toMinutes(evidence.duration);
        if (minutes.isFinite && minutes >= 0) total += minutes;
      }
      previous = id;
    }
    return total;
  }

  void _evaluateBudget(
    PreparedMogaOptimizationInput input,
    Set<String> selectedIds,
    List<MogaConstraintDiagnostic> diagnostics,
  ) {
    final trip = input.tripConfiguration;
    if (trip.budgetMaximum == null) {
      diagnostics.add(
        const MogaConstraintDiagnostic(
          identity: 'maximum-budget',
          status: MogaConstraintStatus.notApplicable,
          explanation: 'No maximum budget constraint was supplied.',
        ),
      );
      return;
    }
    if (!trip.budgetMaximum!.isFinite ||
        trip.budgetMaximum! < 0 ||
        trip.currency == null ||
        trip.currency!.trim().isEmpty ||
        trip.budgetBasis == null) {
      diagnostics.add(
        const MogaConstraintDiagnostic(
          identity: 'maximum-budget',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Supplied maximum budget, currency, or basis is invalid or incomplete.',
        ),
      );
      return;
    }
    final assessedAt = input.routeMatrix.assessedAt;
    final evidenceByIdentity = <String, CarsBudgetVisitEvidenceInput>{};
    final missingEvidence = <String>[];
    for (final id in selectedIds) {
      final evidence = input.mandatoryCostEvidence[id];
      if (evidence == null ||
          evidence.destinationIdentifier != id ||
          !_sameBudgetContext(trip, evidence.trip)) {
        missingEvidence.add('destination:$id');
      } else {
        evidenceByIdentity['destination:$id'] = evidence;
      }
    }
    for (final reservation in input.preBookedSnapshots) {
      final evidence = input.mandatoryArrangementCostEvidence[reservation.id];
      if (evidence == null ||
          evidence.destinationIdentifier != reservation.id ||
          !_sameBudgetContext(trip, evidence.trip)) {
        missingEvidence.add('arrangement:${reservation.id}');
      } else {
        evidenceByIdentity['arrangement:${reservation.id}'] = evidence;
      }
    }
    if (evidenceByIdentity.isEmpty && missingEvidence.isEmpty) {
      diagnostics.add(
        const MogaConstraintDiagnostic(
          identity: 'maximum-budget',
          status: MogaConstraintStatus.unknown,
          explanation:
              'No qualified cost evidence was supplied; missing prices are not zero.',
        ),
      );
      return;
    }

    var complete = missingEvidence.isEmpty;
    for (final identity in missingEvidence) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: identity.startsWith('arrangement:')
              ? 'mandatory-arrangement-cost-evidence'
              : 'mandatory-cost-evidence',
          status: MogaConstraintStatus.unknown,
          routeIdentity: identity.substring(identity.indexOf(':') + 1),
          explanation:
              'Qualified mandatory cost evidence is missing or does not match the trip budget context.',
        ),
      );
    }

    // Merge cost facts at itinerary scope. Stable cost-item identity is the
    // only key used for explicit linked-visit/arrangement deduplication; shared
    // destination, establishment, or coordinates never merge charges.
    final costsById = <String, BudgetCostItem>{};
    final duplicateDiagnostics = <String>[];
    for (final entry in evidenceByIdentity.entries) {
      final evidence = entry.value;
      if (evidence.costs.any((item) => item.mandatory == null)) {
        complete = false;
        duplicateDiagnostics.add(
          '${entry.key} has a cost whose mandatory classification is unknown.',
        );
      }
      for (final item in evidence.costs.where(
        (item) => item.mandatory == true,
      )) {
        final prior = costsById[item.id];
        if (prior == null) {
          costsById[item.id] = item;
        } else if (input.explicitlyLinkedCostItemIds.contains(item.id) &&
            _sameCostFact(prior, item)) {
          // Both records refer to one explicitly linked charge component.
        } else {
          complete = false;
          duplicateDiagnostics.add(
            'Cost identity ${item.id} is repeated without a consistent explicit link.',
          );
        }
      }
    }

    final coverage = <BudgetCostComponent, BudgetComponentCoverage>{};
    for (final component in BudgetCostComponent.values) {
      final declarations = evidenceByIdentity.values
          .map((evidence) => evidence.coverage[component])
          .whereType<BudgetComponentCoverage>()
          .toList();
      if (declarations.isEmpty) continue;
      final current = declarations.every(
        (item) => item.isCurrentAt(assessedAt),
      );
      final disposition =
          declarations.any(
            (item) => item.disposition == BudgetComponentDisposition.incomplete,
          )
          ? BudgetComponentDisposition.incomplete
          : declarations.any(
              (item) => item.disposition == BudgetComponentDisposition.unknown,
            )
          ? BudgetComponentDisposition.unknown
          : declarations.any(
              (item) => item.disposition == BudgetComponentDisposition.complete,
            )
          ? BudgetComponentDisposition.complete
          : BudgetComponentDisposition.notRequired;
      final sources = declarations
          .map((item) => item.source?.trim())
          .whereType<String>()
          .where((source) => source.isNotEmpty)
          .toSet();
      final retrieved = declarations
          .map((item) => item.retrievedAt)
          .whereType<DateTime>()
          .toList();
      final fresh = declarations
          .map((item) => item.freshUntil)
          .whereType<DateTime>()
          .toList();
      coverage[component] = BudgetComponentCoverage(
        disposition: disposition,
        verified: current && declarations.every((item) => item.verified),
        source: sources.isEmpty ? null : sources.join('; '),
        retrievedAt: retrieved.isEmpty
            ? null
            : retrieved.reduce((a, b) => a.isAfter(b) ? a : b),
        freshUntil: fresh.isEmpty
            ? null
            : fresh.reduce((a, b) => a.isBefore(b) ? a : b),
      );
      if (declarations.length != evidenceByIdentity.length) complete = false;
    }

    final assessment = _budgetAssessment.assess(
      trip: trip,
      costs: costsById.values.toList(),
      coverage: coverage,
      now: assessedAt,
    );
    final effectiveMaximum =
        assessment.effectiveBudgetMaximum ?? _effectiveBudgetMaximum(trip);
    final knownLowerBound = assessment.knownSubtotal;
    if (duplicateDiagnostics.isNotEmpty) {
      complete = false;
      diagnostics.addAll(
        duplicateDiagnostics.map(
          (reason) => MogaConstraintDiagnostic(
            identity: 'mandatory-cost-identities',
            status: MogaConstraintStatus.unknown,
            explanation: reason,
          ),
        ),
      );
    }
    if (assessment.missingInformation.isNotEmpty) {
      complete = false;
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'mandatory-itinerary-cost-evidence',
          status: MogaConstraintStatus.unknown,
          explanation: assessment.missingInformation.join(' '),
        ),
      );
    }
    if (effectiveMaximum != null &&
        knownLowerBound != null &&
        knownLowerBound > effectiveMaximum) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'maximum-budget',
          status: MogaConstraintStatus.violated,
          explanation:
              'Qualified known mandatory costs already exceed the maximum; remaining nonnegative costs cannot reduce this lower bound.',
          observedValue: knownLowerBound,
          limit: effectiveMaximum,
        ),
      );
      return;
    }
    if (!complete || effectiveMaximum == null || assessment.totalCost == null) {
      diagnostics.add(
        const MogaConstraintDiagnostic(
          identity: 'maximum-budget',
          status: MogaConstraintStatus.unknown,
          explanation:
              'Itinerary mandatory costs cannot yet be completely and consistently totalled.',
        ),
      );
      return;
    }
    final total = assessment.totalCost!;
    diagnostics.add(
      MogaConstraintDiagnostic(
        identity: 'maximum-budget',
        status: total <= effectiveMaximum
            ? MogaConstraintStatus.satisfied
            : MogaConstraintStatus.violated,
        explanation: total <= effectiveMaximum
            ? 'Qualified mandatory itinerary cost is within the maximum budget.'
            : 'Qualified mandatory itinerary cost exceeds the maximum budget.',
        observedValue: total,
        limit: effectiveMaximum,
      ),
    );
  }

  bool _sameCostFact(BudgetCostItem a, BudgetCostItem b) =>
      a.id == b.id &&
      a.component == b.component &&
      a.amount == b.amount &&
      a.currency?.trim().toUpperCase() == b.currency?.trim().toUpperCase() &&
      a.pricingUnit == b.pricingUnit &&
      a.verification == b.verification &&
      a.source == b.source &&
      a.retrievedAt == b.retrievedAt &&
      a.freshUntil == b.freshUntil &&
      a.quantity == b.quantity &&
      a.mandatory == b.mandatory &&
      a.paymentStatus == b.paymentStatus &&
      a.coveredByPackageId == b.coveredByPackageId &&
      a.includedComponents.length == b.includedComponents.length &&
      a.includedComponents.containsAll(b.includedComponents);

  bool _sameBudgetContext(TripConfiguration a, TripConfiguration b) =>
      a.budgetMaximum == b.budgetMaximum &&
      a.budgetBasis == b.budgetBasis &&
      a.currency?.trim().toUpperCase() == b.currency?.trim().toUpperCase() &&
      a.totalGroupSize == b.totalGroupSize &&
      a.childrenCount == b.childrenCount &&
      a.eldersCount == b.eldersCount;

  double? _effectiveBudgetMaximum(TripConfiguration trip) {
    final maximum = trip.budgetMaximum;
    if (maximum == null || !maximum.isFinite || maximum < 0) return null;
    switch (trip.budgetBasis) {
      case BudgetBasis.totalGroup:
        return maximum;
      case BudgetBasis.perPerson:
        final group = trip.totalGroupSize;
        if (group == null || group <= 0 || trip.adultsCount == null) {
          return null;
        }
        final converted = maximum * group;
        return converted.isFinite ? converted : null;
      case null:
        return null;
    }
  }

  MogaFeasibility _aggregateFeasibility(
    List<MogaConstraintDiagnostic> constraints,
  ) {
    if (constraints.any(
      (item) => item.status == MogaConstraintStatus.violated,
    )) {
      return MogaFeasibility.infeasible;
    }
    if (constraints.any(
      (item) => item.status == MogaConstraintStatus.unknown,
    )) {
      return MogaFeasibility.indeterminate;
    }
    return MogaFeasibility.feasible;
  }

  void _rankAndCrowd(List<_QualifiedChromosome> population, bool withVariance) {
    final feasible = population
        .where(
          (candidate) =>
              candidate.result!.feasibility == MogaFeasibility.feasible &&
              candidate.result!.objectives.values != null,
        )
        .toList();
    final fronts = _sortFronts(feasible, withVariance);
    for (var rank = 0; rank < fronts.length; rank++) {
      for (final candidate in fronts[rank]) {
        candidate.rank = rank;
      }
      _crowding(fronts[rank], withVariance);
    }
    final nonFeasibleRank = fronts.length;
    for (final candidate in population.where((c) => !feasible.contains(c))) {
      candidate.rank = nonFeasibleRank;
      candidate.crowding = 0;
      candidate.result = _copyWithFront(candidate.result!, null);
    }
    for (var rank = 0; rank < fronts.length; rank++) {
      for (final candidate in fronts[rank]) {
        candidate.result = _copyWithFront(candidate.result!, rank);
      }
    }
  }

  List<List<_QualifiedChromosome>> _sortFronts(
    List<_QualifiedChromosome> candidates,
    bool withVariance,
  ) {
    if (candidates.isEmpty) return const [];
    final dominatedBy = <_QualifiedChromosome, int>{
      for (final c in candidates) c: 0,
    };
    final dominates = <_QualifiedChromosome, List<_QualifiedChromosome>>{
      for (final c in candidates) c: <_QualifiedChromosome>[],
    };
    final first = <_QualifiedChromosome>[];
    for (var i = 0; i < candidates.length; i++) {
      for (var j = i + 1; j < candidates.length; j++) {
        final a = candidates[i], b = candidates[j];
        if (_dominates(
          a.result!.objectives.values!,
          b.result!.objectives.values!,
        )) {
          dominates[a]!.add(b);
          dominatedBy[b] = dominatedBy[b]! + 1;
        } else if (_dominates(
          b.result!.objectives.values!,
          a.result!.objectives.values!,
        )) {
          dominates[b]!.add(a);
          dominatedBy[a] = dominatedBy[a]! + 1;
        }
      }
      if (dominatedBy[candidates[i]] == 0) first.add(candidates[i]);
    }
    final fronts = <List<_QualifiedChromosome>>[];
    var current = first;
    while (current.isNotEmpty) {
      fronts.add(current);
      final next = <_QualifiedChromosome>[];
      for (final candidate in current) {
        for (final other in dominates[candidate]!) {
          dominatedBy[other] = dominatedBy[other]! - 1;
          if (dominatedBy[other] == 0) next.add(other);
        }
      }
      current = next;
    }
    return fronts;
  }

  bool _dominates(List<double> a, List<double> b) {
    var strict = false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] > b[i]) return false;
      if (a[i] < b[i]) {
        strict = true;
      }
    }
    return strict;
  }

  void _crowding(List<_QualifiedChromosome> front, bool withVariance) {
    for (final candidate in front) {
      candidate.crowding = 0;
    }
    if (front.length <= 2) {
      for (final candidate in front) {
        candidate.crowding = double.infinity;
      }
      return;
    }
    final dims = withVariance ? 3 : 2;
    for (var dimension = 0; dimension < dims; dimension++) {
      final sorted = [...front]
        ..sort(
          (a, b) => a.result!.objectives.values![dimension].compareTo(
            b.result!.objectives.values![dimension],
          ),
        );
      final minimum = sorted.first.result!.objectives.values![dimension];
      final maximum = sorted.last.result!.objectives.values![dimension];
      if (maximum == minimum) continue;
      sorted.first.crowding = double.infinity;
      sorted.last.crowding = double.infinity;
      for (var i = 1; i < sorted.length - 1; i++) {
        if (!sorted[i].crowding.isInfinite) {
          sorted[i].crowding +=
              (sorted[i + 1].result!.objectives.values![dimension] -
                  sorted[i - 1].result!.objectives.values![dimension]) /
              (maximum - minimum);
        }
      }
    }
  }

  _QualifiedChromosome _tournament(List<_QualifiedChromosome> population) {
    final a = population[_random.nextInt(population.length)];
    final b = population[_random.nextInt(population.length)];
    if (a.rank != b.rank) return a.rank < b.rank ? a : b;
    if (a.crowding != b.crowding) return a.crowding > b.crowding ? a : b;
    return a;
  }

  _QualifiedChromosome _crossover(
    _QualifiedChromosome parentA,
    _QualifiedChromosome parentB,
  ) {
    final child = <int, List<String>>{};
    for (final day in parentA.days.keys) {
      final a = parentA.days[day]!;
      final b = parentB.days[day]!;
      final parentFlexible = a
          .where((gene) => !isProtectedCommitmentGene(gene))
          .toList();
      final otherFlexible = b
          .where((gene) => !isProtectedCommitmentGene(gene))
          .toList();
      final crossed = _orderCrossover(parentFlexible, otherFlexible);
      final result = <String>[];
      var flexibleIndex = 0;
      for (final gene in a) {
        if (isProtectedCommitmentGene(gene)) {
          final flexibleBefore = a
              .takeWhile((item) => item != gene)
              .where((item) => !isProtectedCommitmentGene(item))
              .length;
          while (flexibleIndex < flexibleBefore) {
            result.add(crossed[flexibleIndex++]);
          }
          result.add(gene);
        }
      }
      result.addAll(crossed.skip(flexibleIndex));
      child[day] = result;
    }
    return _QualifiedChromosome(child);
  }

  List<String> _orderCrossover(List<String> a, List<String> b) {
    final n = a.length;
    if (n <= 2) return List<String>.from(a);
    final start = _random.nextInt(n);
    final end = start + _random.nextInt(n - start);
    final child = List<String?>.filled(n, null);
    for (var i = start; i <= end; i++) {
      child[i] = a[i];
    }
    var position = (end + 1) % n;
    for (var i = 0; i < n; i++) {
      final gene = b[(end + 1 + i) % n];
      if (!child.contains(gene)) {
        child[position] = gene;
        position = (position + 1) % n;
      }
    }
    return child.cast<String>();
  }

  void _mutate(_QualifiedChromosome chromosome) {
    final mutableDays = chromosome.days.entries
        .where(
          (entry) =>
              entry.value
                  .where((gene) => !isProtectedCommitmentGene(gene))
                  .length >
              1,
        )
        .toList();
    if (mutableDays.isEmpty) return;
    final selected = mutableDays[_random.nextInt(mutableDays.length)].value;
    final flexibleIndices = <int>[
      for (var index = 0; index < selected.length; index++)
        if (!isProtectedCommitmentGene(selected[index])) index,
    ];
    final selectedIndex =
        flexibleIndices[_random.nextInt(flexibleIndices.length)];
    final gene = selected.removeAt(selectedIndex);
    selected.insert(_random.nextInt(selected.length + 1), gene);
  }

  List<_QualifiedChromosome> _survivors(
    List<_QualifiedChromosome> combined,
    bool withVariance,
  ) {
    _rankAndCrowd(combined, withVariance);
    final result = <_QualifiedChromosome>[];
    final feasible = combined
        .where(
          (candidate) =>
              candidate.result!.feasibility == MogaFeasibility.feasible &&
              candidate.result!.objectives.values != null,
        )
        .toList();
    final fronts = _sortFronts(feasible, withVariance);
    for (final front in fronts) {
      _crowding(front, withVariance);
      if (result.length + front.length <= populationSize) {
        result.addAll(front);
      } else {
        final ordered = [...front]
          ..sort((a, b) => b.crowding.compareTo(a.crowding));
        result.addAll(ordered.take(populationSize - result.length));
        break;
      }
    }
    if (result.length < populationSize) {
      final rest =
          combined.where((candidate) => !result.contains(candidate)).toList()
            ..sort((a, b) {
              return a.result!.stableIdentity.compareTo(
                b.result!.stableIdentity,
              );
            });
      result.addAll(rest.take(populationSize - result.length));
    }
    return result;
  }

  static int _compareFinalSelection(
    QualifiedMogaCandidate a,
    QualifiedMogaCandidate b,
  ) {
    final av = a.objectives.values!, bv = b.objectives.values!;
    for (final index in [
      1,
      0,
      if (a.objectives.workloadVarianceApplicable) 2,
    ]) {
      final comparison = av[index].compareTo(bv[index]);
      if (comparison != 0) return comparison;
    }
    return a.stableIdentity.compareTo(b.stableIdentity);
  }

  static QualifiedMogaCandidate _copyWithFront(
    QualifiedMogaCandidate candidate,
    int? front,
  ) => QualifiedMogaCandidate(
    destinationIdsByDay: candidate.destinationIdsByDay,
    protectedScheduleGenesByDay: candidate.protectedScheduleGenesByDay,
    objectives: candidate.objectives,
    feasibility: candidate.feasibility,
    days: candidate.days,
    constraints: candidate.constraints,
    paretoFront: front,
    qualifiedMandatoryCostTotal: candidate.qualifiedMandatoryCostTotal,
    mandatoryCostCurrency: candidate.mandatoryCostCurrency,
    mandatoryCostBudgetBasis: candidate.mandatoryCostBudgetBasis,
    effectiveMaximumBudget: candidate.effectiveMaximumBudget,
    qualifiedMandatoryCostItems: candidate.qualifiedMandatoryCostItems,
  );

  static double _populationVariance(List<double> values) {
    if (values.isEmpty || values.any((value) => !value.isFinite)) {
      throw ArgumentError('Workload utilizations must be nonempty and finite.');
    }
    final mean =
        values.fold<double>(0, (sum, value) => sum + value) / values.length;
    return values.fold<double>(
          0,
          (sum, value) => sum + pow(value - mean, 2).toDouble(),
        ) /
        values.length;
  }

  static bool _qualifiedHours(
    QualifiedOperatingHoursEvidence evidence,
    DateTime assessedAt,
  ) =>
      evidence.status == OperatingHoursEvidenceStatus.qualified &&
      evidence.source != null &&
      evidence.source!.trim().isNotEmpty &&
      evidence.retrievedAt != null &&
      !evidence.retrievedAt!.isAfter(assessedAt) &&
      evidence.freshUntil != null &&
      !evidence.freshUntil!.isBefore(assessedAt) &&
      evidence.intervals.isNotEmpty &&
      evidence.intervals.every((interval) => interval.isValid);

  static bool _qualifiedNotApplicable(
    QualifiedOperatingHoursEvidence evidence,
    DateTime assessedAt,
  ) =>
      evidence.status == OperatingHoursEvidenceStatus.notApplicable &&
      evidence.source != null &&
      evidence.source!.trim().isNotEmpty &&
      evidence.retrievedAt != null &&
      !evidence.retrievedAt!.isAfter(assessedAt) &&
      evidence.freshUntil != null &&
      !evidence.freshUntil!.isBefore(assessedAt) &&
      evidence.intervals.isEmpty;

  static bool _sameCalendarDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _dominatesValues(List<double> a, List<double> b) {
    var strict = false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] > b[i]) return false;
      if (a[i] < b[i]) strict = true;
    }
    return strict;
  }
}

class _QualifiedChromosome {
  final Map<int, List<String>> days;
  QualifiedMogaCandidate? result;
  int rank = 0;
  double crowding = 0;

  _QualifiedChromosome(Map<int, List<String>> days)
    : days = {
        for (final entry in days.entries)
          entry.key: List<String>.from(entry.value),
      };

  _QualifiedChromosome copy() => _QualifiedChromosome(days);
}

extension _FirstWhereOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final value in this) {
      if (test(value)) return value;
    }
    return null;
  }
}
