import '../models/destination_record.dart';
import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import '../models/tourism_circuit.dart';

class CircuitPlanningDraftBuilder {
  const CircuitPlanningDraftBuilder();

  ItineraryDraft build({
    required TripConfiguration trip,
    required List<TourismCircuit> circuits,
    required List<String> selectedCircuitIds,
    required List<String> selectedDestinationIds,
    required List<DestinationRecord> directory,
    required Map<String, int> assignedDays,
    List<PreBookedReservation> preBookedReservations = const [],
    ItineraryDraft? existingDraft,
    DateTime? now,
  }) {
    final tripErrors = trip.validate();
    if (tripErrors.isNotEmpty) throw ArgumentError(tripErrors.join(' '));
    if (selectedCircuitIds.isEmpty) {
      throw ArgumentError('Select at least one published circuit.');
    }
    if (selectedCircuitIds.toSet().length != selectedCircuitIds.length) {
      throw ArgumentError('Select each circuit only once.');
    }
    if (existingDraft != null &&
        existingDraft.method != PlanningMethod.circuitBased) {
      throw ArgumentError('Only a circuit draft can be updated.');
    }
    if (selectedDestinationIds.isEmpty) {
      throw ArgumentError('Select at least one destination.');
    }

    final directoryById = <String, DestinationRecord>{};
    for (final record in directory) {
      if (directoryById.containsKey(record.id)) {
        throw ArgumentError('The destination directory has duplicate UUIDs.');
      }
      directoryById[record.id] = record;
    }
    final selectedCircuits = <TourismCircuit>[];
    for (final id in selectedCircuitIds) {
      final circuit = circuits.where((item) => item.id == id).firstOrNull;
      if (circuit == null) {
        throw ArgumentError('A selected circuit is unavailable.');
      }
      final errors = circuit.validateForTouristSelection(
        validDestinationIds: directoryById.keys.toSet(),
      );
      if (errors.isNotEmpty) throw ArgumentError(errors.join(' '));
      selectedCircuits.add(circuit);
    }

    final provenanceByDestination = <String, Set<StopProvenance>>{};
    for (final circuit in selectedCircuits) {
      for (final destinationId in circuit.destinationIds) {
        provenanceByDestination
            .putIfAbsent(destinationId, () => <StopProvenance>{})
            .add(
              StopProvenance(
                kind: StopProvenanceKind.circuit,
                sourceId: circuit.id,
                sourceName: circuit.name,
              ),
            );
      }
    }
    final selectedSet = selectedDestinationIds.toSet();
    if (selectedSet.length != selectedDestinationIds.length) {
      throw ArgumentError(
        'Destination UUIDs must be unique after combining circuits.',
      );
    }
    for (final id in selectedSet) {
      final record = directoryById[id];
      if (record == null ||
          record.source != DestinationRecordSource.database ||
          !record.isActive ||
          !record.isVerified ||
          !isUuid(record.id)) {
        throw ArgumentError(
          'Selected destinations must be active, verified directory UUIDs.',
        );
      }
      if (!provenanceByDestination.containsKey(id)) {
        provenanceByDestination[id] = {
          const StopProvenance(
            kind: StopProvenanceKind.circuit,
            sourceName: 'Tourist customization',
          ),
        };
      }
      if (trip.durationDays > 1) {
        final day = assignedDays[id];
        if (day == null || day < 1 || day > trip.durationDays) {
          throw ArgumentError(
            'Assign every selected destination to a valid trip day.',
          );
        }
      }
    }
    if (assignedDays.keys.any((id) => !selectedSet.contains(id))) {
      throw ArgumentError(
        'Day assignment references an unselected destination.',
      );
    }

    final stops = <DraftStop>[];
    for (final id in selectedDestinationIds) {
      final record = directoryById[id]!;
      stops.add(
        DraftStop(
          destinationId: id,
          destination: DestinationDisplaySnapshot.fromRecord(record),
          selectionOrder: stops.length,
          assignedDay: trip.durationDays == 1 ? null : assignedDays[id],
          provenance: provenanceByDestination[id]!,
        ),
      );
    }

    final references = selectedCircuits
        .map((circuit) => CircuitReference(id: circuit.id, name: circuit.name))
        .toList();
    if (existingDraft == null) {
      return ItineraryDraft.newCircuit(
        trip: trip,
        stops: stops,
        selectedCircuits: references,
        preBookedReservations: preBookedReservations,
        now: now,
      );
    }
    final timestamp = (now ?? DateTime.now()).toUtc();
    return ItineraryDraft(
      id: existingDraft.id,
      method: PlanningMethod.circuitBased,
      stage: DraftStage.draftReview,
      createdAt: existingDraft.createdAt,
      updatedAt: timestamp,
      trip: trip,
      stops: stops,
      selectedCircuits: references,
      preBookedReservations: preBookedReservations,
    );
  }
}
