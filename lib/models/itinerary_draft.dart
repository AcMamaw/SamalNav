import 'dart:math';

import 'destination_record.dart';
import 'pre_booked_reservation.dart';
import 'price_info.dart';

enum PlanningMethod { manualSelection, circuitBased, systemGenerated }

enum DraftStage {
  configuring,
  selecting,
  recommendationReview,
  draftReview,
  readyForOptimization,
  optimizing,
  optimizationResults,
  itineraryReview,
  saved,
}

enum BudgetBasis { totalGroup, perPerson }

enum PreferredTravelMode {
  walking,
  bicycle,
  motorcycle,
  car,
  publicTransportation,
}

extension PreferredTravelModeValue on PreferredTravelMode {
  String get value => switch (this) {
    PreferredTravelMode.walking => 'walking',
    PreferredTravelMode.bicycle => 'bicycle',
    PreferredTravelMode.motorcycle => 'motorcycle',
    PreferredTravelMode.car => 'car',
    PreferredTravelMode.publicTransportation => 'public transportation',
  };
}

/// An origin selected for this trip; live GPS is deliberately not modeled here.
class TripOrigin {
  final double latitude;
  final double longitude;
  final String? label;

  const TripOrigin({
    required this.latitude,
    required this.longitude,
    this.label,
  });

  bool get hasValidCoordinates =>
      latitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude.isFinite &&
      longitude >= -180 &&
      longitude <= 180;
}

/// Captures a required transfer request without claiming to route or price it.
enum RequiredTransferKind { ferry, boat }

class RequiredTransfer {
  final String fromDestinationId;
  final String toDestinationId;
  final RequiredTransferKind kind;

  const RequiredTransfer({
    required this.fromDestinationId,
    required this.toDestinationId,
    required this.kind,
  });
}

class TripConfiguration {
  final DateTime? startDate;
  final int durationDays;
  final int availableHoursPerDay;

  /// Optional explicit daily clock start, minutes after local midnight.
  /// Null means the clock start is unknown; it is never inferred from capacity.
  final int? dailyStartMinute;
  final double? budgetMinimum;
  final double? budgetMaximum;
  final BudgetBasis? budgetBasis;
  final String? currency;
  final int? totalGroupSize;
  final int? childrenCount;
  final int? eldersCount;
  final TripOrigin? origin;
  final PreferredTravelMode? travelMode;
  final List<RequiredTransfer> requiredTransfers;

  TripConfiguration({
    this.startDate,
    required this.durationDays,
    required this.availableHoursPerDay,
    this.dailyStartMinute,
    this.budgetMinimum,
    this.budgetMaximum,
    this.budgetBasis,
    this.currency,
    this.totalGroupSize,
    this.childrenCount,
    this.eldersCount,
    this.origin,
    this.travelMode,
    List<RequiredTransfer> requiredTransfers = const [],
  }) : requiredTransfers = List.unmodifiable(requiredTransfers);

  int? get adultsCount {
    final total = totalGroupSize;
    final children = childrenCount;
    final elders = eldersCount;
    if (total == null || children == null || elders == null) return null;
    if (total < 0 || children < 0 || elders < 0 || children + elders > total) {
      return null;
    }
    return total - children - elders;
  }

  List<String> validate() {
    final errors = <String>[];
    if (durationDays < 1 || durationDays > 30) {
      errors.add('Trip duration must be between 1 and 30 days.');
    }
    if (availableHoursPerDay < 1 || availableHoursPerDay > 24) {
      errors.add('Available hours must be between 1 and 24 per day.');
    }
    if (dailyStartMinute != null &&
        (dailyStartMinute! < 0 || dailyStartMinute! >= 1440)) {
      errors.add('Daily start time must be within the local calendar day.');
    }
    if (budgetMinimum != null &&
        (!budgetMinimum!.isFinite || budgetMinimum! < 0)) {
      errors.add('Budget minimum must be finite and nonnegative.');
    }
    if (budgetMaximum != null &&
        (!budgetMaximum!.isFinite || budgetMaximum! < 0)) {
      errors.add('Budget maximum must be finite and nonnegative.');
    }
    if (budgetMinimum != null &&
        budgetMaximum != null &&
        budgetMaximum! < budgetMinimum!) {
      errors.add('Budget maximum cannot be less than budget minimum.');
    }
    if (totalGroupSize != null && totalGroupSize! < 0) {
      errors.add('Total group size must be nonnegative.');
    }
    if (childrenCount != null && childrenCount! < 0) {
      errors.add('Children count must be nonnegative.');
    }
    if (eldersCount != null && eldersCount! < 0) {
      errors.add('Elders count must be nonnegative.');
    }
    if ((childrenCount != null || eldersCount != null) &&
        totalGroupSize == null) {
      errors.add(
        'Total group size is required when subgroup counts are supplied.',
      );
    }
    if (totalGroupSize != null &&
        ((childrenCount ?? 0) + (eldersCount ?? 0) > totalGroupSize!)) {
      errors.add('Children and elders cannot exceed total group size.');
    }
    if (origin != null && !origin!.hasValidCoordinates) {
      errors.add('Trip origin coordinates are invalid.');
    }
    return List.unmodifiable(errors);
  }
}

enum StopProvenanceKind { manualSelection, circuit, carsRecommendation }

/// Value object so one stop can retain multiple future source references.
class StopProvenance {
  final StopProvenanceKind kind;
  final String? sourceId;
  final String? sourceName;

  const StopProvenance({required this.kind, this.sourceId, this.sourceName});

  const StopProvenance.manual()
    : kind = StopProvenanceKind.manualSelection,
      sourceId = null,
      sourceName = null;

  @override
  bool operator ==(Object other) =>
      other is StopProvenance &&
      other.kind == kind &&
      other.sourceId == sourceId &&
      other.sourceName == sourceName;

  @override
  int get hashCode => Object.hash(kind, sourceId, sourceName);
}

class DestinationDisplaySnapshot {
  final String id;
  final String name;
  final String location;
  final String category;
  final String? categoryId;
  final double latitude;
  final double longitude;
  final int visitDurationMinutes;
  final PriceInfo entrancePrice;
  final DestinationRecordSource recordSource;
  final bool isActive;
  final bool isVerified;
  final bool hasUsableCoordinates;
  final bool hasUsableVisitDuration;

  const DestinationDisplaySnapshot({
    required this.id,
    required this.name,
    required this.location,
    required this.category,
    required this.categoryId,
    required this.latitude,
    required this.longitude,
    required this.visitDurationMinutes,
    required this.entrancePrice,
    required this.recordSource,
    required this.isActive,
    required this.isVerified,
    required this.hasUsableCoordinates,
    required this.hasUsableVisitDuration,
  });

  factory DestinationDisplaySnapshot.fromRecord(DestinationRecord record) =>
      DestinationDisplaySnapshot(
        id: record.id,
        name: record.name,
        location: record.location,
        category: record.category,
        categoryId: record.categoryId,
        latitude: record.lat,
        longitude: record.lng,
        visitDurationMinutes: record.averageStayMinutes,
        entrancePrice: record.entrancePrice,
        recordSource: record.source,
        isActive: record.isActive,
        isVerified: record.isVerified,
        hasUsableCoordinates: record.hasUsableCoordinates,
        hasUsableVisitDuration: record.hasUsableVisitDuration,
      );
}

class DraftStop {
  final String destinationId;
  final DestinationDisplaySnapshot destination;
  final int selectionOrder;
  final int? assignedDay;
  final Set<StopProvenance> provenance;
  final List<String> selectedActivityIds;
  final bool isIncluded;

  DraftStop({
    required this.destinationId,
    required this.destination,
    required this.selectionOrder,
    this.assignedDay,
    required Set<StopProvenance> provenance,
    List<String> selectedActivityIds = const [],
    this.isIncluded = true,
  }) : provenance = Set.unmodifiable(provenance),
       selectedActivityIds = List.unmodifiable(selectedActivityIds);
}

/// A completion explicitly reported by the tourist for an accepted visit.
/// Times are actual values entered or confirmed by the tourist; planned times
/// are never copied into this record.
class TouristCompletedStop {
  final String destinationId;
  final int assignedDay;
  final DateTime actualStartedAt;
  final DateTime actualCompletedAt;
  final String sourceReference;

  const TouristCompletedStop({
    required this.destinationId,
    required this.assignedDay,
    required this.actualStartedAt,
    required this.actualCompletedAt,
    required this.sourceReference,
  });

  bool sameAs(TouristCompletedStop other) =>
      destinationId == other.destinationId &&
      assignedDay == other.assignedDay &&
      actualStartedAt == other.actualStartedAt &&
      actualCompletedAt == other.actualCompletedAt &&
      sourceReference == other.sourceReference;
}

class CircuitReference {
  final String id;
  final String name;
  final String? officialSource;

  const CircuitReference({
    required this.id,
    required this.name,
    this.officialSource,
  });
}

class CarsRunReference {
  final String id;

  const CarsRunReference(this.id);
}

class DraftValidation {
  final List<String> errors;

  DraftValidation(Iterable<String> errors) : errors = List.unmodifiable(errors);

  bool get isValid => errors.isEmpty;
}

abstract interface class DraftOptimizationResult {
  const DraftOptimizationResult();
}

class ItineraryDraft {
  final String id;
  final PlanningMethod method;
  final DraftStage stage;
  final DateTime createdAt;
  final DateTime updatedAt;
  final TripConfiguration trip;
  final List<DraftStop> stops;
  final List<CircuitReference> selectedCircuits;
  final CarsRunReference? carsRunReference;
  final DraftOptimizationResult? optimizationResult;
  final List<PreBookedReservation> preBookedReservations;
  final List<TouristCompletedStop> completedStops;

  ItineraryDraft({
    required this.id,
    required this.method,
    required this.stage,
    required this.createdAt,
    required this.updatedAt,
    required this.trip,
    required List<DraftStop> stops,
    List<CircuitReference> selectedCircuits = const [],
    List<PreBookedReservation> preBookedReservations = const [],
    List<TouristCompletedStop> completedStops = const [],
    this.carsRunReference,
    this.optimizationResult,
  }) : stops = List.unmodifiable(stops),
       selectedCircuits = List.unmodifiable(selectedCircuits),
       preBookedReservations = List.unmodifiable(preBookedReservations),
       completedStops = List.unmodifiable(completedStops) {
    if (method == PlanningMethod.manualSelection &&
        this.selectedCircuits.isNotEmpty) {
      throw ArgumentError('Manual drafts cannot contain selected circuits.');
    }
    if (method == PlanningMethod.manualSelection && carsRunReference != null) {
      throw ArgumentError('Manual drafts cannot contain a CARS run reference.');
    }
    if (method == PlanningMethod.circuitBased && carsRunReference != null) {
      throw ArgumentError(
        'Circuit drafts cannot contain a CARS run reference.',
      );
    }
  }

  factory ItineraryDraft.newManual({
    required TripConfiguration trip,
    List<DraftStop> stops = const [],
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    return ItineraryDraft(
      id: _newUuid(),
      method: PlanningMethod.manualSelection,
      stage: DraftStage.configuring,
      createdAt: timestamp,
      updatedAt: timestamp,
      trip: trip,
      stops: stops,
    );
  }

  factory ItineraryDraft.newCircuit({
    required TripConfiguration trip,
    required List<DraftStop> stops,
    required List<CircuitReference> selectedCircuits,
    List<PreBookedReservation> preBookedReservations = const [],
    DateTime? now,
  }) {
    if (selectedCircuits.isEmpty) {
      throw ArgumentError('Select at least one tourism circuit.');
    }
    final timestamp = (now ?? DateTime.now()).toUtc();
    return ItineraryDraft(
      id: _newUuid(),
      method: PlanningMethod.circuitBased,
      stage: DraftStage.draftReview,
      createdAt: timestamp,
      updatedAt: timestamp,
      trip: trip,
      stops: stops,
      selectedCircuits: selectedCircuits,
      preBookedReservations: preBookedReservations,
    );
  }

  DraftValidation validate() {
    final errors = <String>[...trip.validate()];
    final completedIds = <String>{};
    for (final completed in completedStops) {
      if (completed.destinationId.trim().isEmpty ||
          !completedIds.add(completed.destinationId) ||
          completed.assignedDay < 1 ||
          completed.assignedDay > trip.durationDays ||
          !completed.actualStartedAt.isUtc ||
          !completed.actualCompletedAt.isUtc ||
          completed.actualCompletedAt.isBefore(completed.actualStartedAt) ||
          completed.sourceReference.trim().isEmpty) {
        errors.add('Tourist-reported completed-stop evidence is invalid.');
      }
      if (!stops.any(
        (stop) =>
            stop.destinationId == completed.destinationId &&
            (stop.assignedDay ?? (trip.durationDays == 1 ? 1 : null)) ==
                completed.assignedDay,
      )) {
        errors.add(
          'Completed-stop evidence must match a retained accepted destination and day.',
        );
      }
    }
    final reservationIds = <String>{};
    for (final reservation in preBookedReservations) {
      errors.addAll(reservation.validate());
      if (!reservationIds.add(reservation.id)) {
        errors.add(
          'Duplicate Pre-Booked reservation identifier: ${reservation.id}.',
        );
      }
    }
    final active = stops.where((stop) => stop.isIncluded).toList();
    final ids = <String>{};
    for (final stop in active) {
      if (!isUuid(stop.destinationId)) {
        errors.add(
          'Included stop ${stop.destination.name} has an invalid database UUID.',
        );
      }
      if (stop.destination.id != stop.destinationId) {
        errors.add('Stop and destination snapshot identities do not match.');
      }
      if (!ids.add(stop.destinationId)) {
        errors.add(
          'Duplicate included destination UUID: ${stop.destinationId}.',
        );
      }
      if (stop.selectionOrder < 0) {
        errors.add('Selection order must be nonnegative.');
      }
      if (stop.assignedDay != null &&
          (stop.assignedDay! < 1 || stop.assignedDay! > trip.durationDays)) {
        errors.add('Assigned day must be within the requested trip duration.');
      }
    }
    return DraftValidation(errors);
  }

  /// Adds a structurally valid reservation without assessing its feasibility.
  ItineraryDraft addPreBookedReservation(
    PreBookedReservation reservation, {
    DateTime? now,
  }) {
    if (preBookedReservations.any((item) => item.id == reservation.id)) {
      throw ArgumentError('A reservation with this identifier already exists.');
    }
    _requireValidReservation(reservation);
    return _copyWithReservations([
      ...preBookedReservations,
      reservation,
    ], now: now);
  }

  /// Replaces editable fields while requiring the original local ID and
  /// creation timestamp to remain stable.
  ItineraryDraft updatePreBookedReservation(
    String reservationId,
    PreBookedReservation replacement, {
    DateTime? now,
  }) {
    final index = preBookedReservations.indexWhere(
      (item) => item.id == reservationId,
    );
    if (index < 0) {
      throw ArgumentError('Reservation $reservationId was not found.');
    }
    final original = preBookedReservations[index];
    if (replacement.id != original.id ||
        replacement.createdAt != original.createdAt) {
      throw ArgumentError(
        'Reservation edits must preserve ID and creation time.',
      );
    }
    final modifiedAt = (now ?? DateTime.now()).toUtc();
    final updatedReservation = replacement.withUpdatedAt(modifiedAt);
    _requireValidReservation(updatedReservation);
    final updated = [...preBookedReservations];
    updated[index] = updatedReservation;
    return _copyWithReservations(updated, now: modifiedAt);
  }

  /// Records a tourist-reported timing revision without changing the
  /// accepted arrangement timing or applying an itinerary proposal.
  ItineraryDraft recordPreBookedExtension({
    required String reservationId,
    required ReservationExtensionKind kind,
    required ReservationTimingSnapshot reportedTiming,
    required DateTime reportedAt,
    String? reason,
    String? revisionId,
  }) {
    final index = preBookedReservations.indexWhere(
      (item) => item.id == reservationId,
    );
    if (index < 0) {
      throw ArgumentError('Reservation $reservationId was not found.');
    }
    final revised = preBookedReservations[index].appendExtensionRevision(
      itineraryDraftId: id,
      kind: kind,
      reportedTiming: reportedTiming,
      reportedAt: reportedAt,
      reason: reason,
      revisionId: revisionId,
    );
    final updated = [...preBookedReservations]..[index] = revised;
    final timestamp = reportedAt.toUtc();
    return ItineraryDraft(
      id: id,
      method: method,
      stage: DraftStage.draftReview,
      createdAt: createdAt,
      updatedAt: timestamp,
      trip: trip,
      stops: stops,
      selectedCircuits: selectedCircuits,
      preBookedReservations: updated,
      completedStops: completedStops,
      carsRunReference: carsRunReference,
      // A changed commitment invalidates the previous assessment.
      optimizationResult: null,
    );
  }

  /// Removes only the local itinerary record; the external arrangement is
  /// unaffected.
  ItineraryDraft removePreBookedReservation(
    String reservationId, {
    DateTime? now,
  }) {
    if (!preBookedReservations.any((item) => item.id == reservationId)) {
      throw ArgumentError('Reservation $reservationId was not found.');
    }
    return _copyWithReservations(
      preBookedReservations.where((item) => item.id != reservationId).toList(),
      now: now,
    );
  }

  /// Replaces the editable local reservation collection while retaining IDs
  /// and creation timestamps for any record that already belongs to this draft.
  ItineraryDraft withPreBookedReservations(
    Iterable<PreBookedReservation> reservations, {
    DateTime? now,
  }) {
    final replacements = reservations.toList();
    final originals = {for (final item in preBookedReservations) item.id: item};
    for (final item in replacements) {
      _requireValidReservation(item);
      final original = originals[item.id];
      if (original != null && original.createdAt != item.createdAt) {
        throw ArgumentError(
          'Reservation edits must preserve the original creation time.',
        );
      }
    }
    if (replacements.map((item) => item.id).toSet().length !=
        replacements.length) {
      throw ArgumentError('Reservation identifiers must be unique.');
    }
    return _copyWithReservations(replacements, now: now);
  }

  ItineraryDraft _copyWithReservations(
    List<PreBookedReservation> reservations, {
    DateTime? now,
  }) => ItineraryDraft(
    id: id,
    method: method,
    stage: stage,
    createdAt: createdAt,
    updatedAt: (now ?? DateTime.now()).toUtc(),
    trip: trip,
    stops: stops,
    selectedCircuits: selectedCircuits,
    preBookedReservations: reservations,
    completedStops: completedStops,
    carsRunReference: carsRunReference,
    optimizationResult: optimizationResult,
  );

  ItineraryDraft recordCompletedStop({
    required String destinationId,
    required int assignedDay,
    required DateTime actualStartedAt,
    required DateTime actualCompletedAt,
    required String sourceReference,
    DateTime? recordedAt,
  }) {
    if (stage != DraftStage.itineraryReview) {
      throw StateError('Only an accepted itinerary can record completion.');
    }
    final stop = stops
        .where((item) => item.destinationId == destinationId && item.isIncluded)
        .firstOrNull;
    final acceptedDay =
        stop?.assignedDay ?? (trip.durationDays == 1 ? 1 : null);
    if (stop == null || acceptedDay != assignedDay) {
      throw ArgumentError('Completion must match an accepted visit and day.');
    }
    if (!actualStartedAt.isUtc ||
        !actualCompletedAt.isUtc ||
        actualCompletedAt.isBefore(actualStartedAt) ||
        sourceReference.trim().isEmpty) {
      throw ArgumentError('Actual completion evidence is invalid.');
    }
    if (completedStops.any((item) => item.destinationId == destinationId)) {
      return this;
    }
    return ItineraryDraft(
      id: id,
      method: method,
      stage: stage,
      createdAt: createdAt,
      updatedAt: (recordedAt ?? DateTime.now()).toUtc(),
      trip: trip,
      stops: stops,
      selectedCircuits: selectedCircuits,
      preBookedReservations: preBookedReservations,
      completedStops: [
        ...completedStops,
        TouristCompletedStop(
          destinationId: destinationId,
          assignedDay: assignedDay,
          actualStartedAt: actualStartedAt,
          actualCompletedAt: actualCompletedAt,
          sourceReference: sourceReference.trim(),
        ),
      ],
      carsRunReference: carsRunReference,
      optimizationResult: optimizationResult,
    );
  }

  static void _requireValidReservation(PreBookedReservation reservation) {
    final errors = reservation.validate();
    if (errors.isNotEmpty) throw ArgumentError(errors.join(' '));
  }

  ItineraryDraft transitionTo(
    DraftStage next, {
    DraftOptimizationResult? result,
    DateTime? now,
  }) {
    final transitions = <DraftStage, Set<DraftStage>>{
      DraftStage.configuring: {DraftStage.selecting},
      DraftStage.selecting: {DraftStage.draftReview},
      DraftStage.draftReview: {
        DraftStage.selecting,
        DraftStage.readyForOptimization,
      },
      DraftStage.readyForOptimization: {DraftStage.optimizing},
      DraftStage.optimizing: {
        DraftStage.optimizationResults,
        DraftStage.draftReview,
      },
      DraftStage.optimizationResults: {
        DraftStage.itineraryReview,
        DraftStage.draftReview,
      },
      DraftStage.itineraryReview: {DraftStage.draftReview},
    };
    if (method == PlanningMethod.systemGenerated) {
      transitions[DraftStage.recommendationReview] = {
        DraftStage.draftReview,
        DraftStage.readyForOptimization,
      };
      transitions[DraftStage.optimizing] = {
        DraftStage.optimizationResults,
        DraftStage.recommendationReview,
      };
      transitions[DraftStage.optimizationResults] = {
        DraftStage.itineraryReview,
        DraftStage.recommendationReview,
      };
      transitions[DraftStage.itineraryReview] = {
        DraftStage.recommendationReview,
      };
    }
    if (!(transitions[stage]?.contains(next) ?? false)) {
      throw StateError('Invalid draft transition: $stage -> $next.');
    }
    if (next == DraftStage.optimizationResults && result == null) {
      throw ArgumentError('An optimization result is required for that stage.');
    }
    return ItineraryDraft(
      id: id,
      method: method,
      stage: next,
      createdAt: createdAt,
      updatedAt: (now ?? DateTime.now()).toUtc(),
      trip: trip,
      stops: stops,
      selectedCircuits: selectedCircuits,
      preBookedReservations: preBookedReservations,
      completedStops: completedStops,
      carsRunReference: carsRunReference,
      optimizationResult: switch (next) {
        DraftStage.optimizationResults => result,
        DraftStage.itineraryReview => optimizationResult,
        _ => null,
      },
    );
  }
}

bool isUuid(String value) => RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
).hasMatch(value);

String _newUuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
