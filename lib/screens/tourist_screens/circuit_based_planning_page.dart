import 'package:flutter/material.dart';

import '../../algorithms/circuit_planning_draft_builder.dart';
import '../../algorithms/qualified_moga_workflow_service.dart';
import '../../models/destination_record.dart';
import '../../models/itinerary_draft.dart';
import '../../models/pre_booked_reservation.dart';
import '../../models/tourism_circuit.dart';
import '../../services/local_itinerary_draft_store.dart';
import '../../services/tourism_circuit_repository.dart';
import '../../theme/tourist_planning_theme.dart';
import '../../widgets/planning_content_frame.dart';
import '../../services/establishment_directory_repository.dart';
import 'pre_booked_reservations_page.dart';
import 'system_generated_draft_review_page.dart';

/// Tourist circuit selection is a CARS-free destination-set workflow. Circuit
/// membership/order is provenance and presentation, never a fixed visit route.
class CircuitBasedPlanningPage extends StatefulWidget {
  final TripConfiguration trip;
  final List<DestinationRecord> destinations;
  final TourismCircuitRepository? repository;
  final LocalItineraryDraftStore? localDraftStore;
  final ItineraryDraft? initialDraft;
  final QualifiedMogaWorkflowService? qualifiedMogaWorkflow;
  final EstablishmentDirectoryRepository establishmentDirectoryRepository;

  const CircuitBasedPlanningPage({
    super.key,
    required this.trip,
    required this.destinations,
    this.repository,
    this.localDraftStore,
    this.initialDraft,
    this.qualifiedMogaWorkflow,
    this.establishmentDirectoryRepository =
        const UnconfiguredEstablishmentDirectoryRepository(),
  });

  @override
  State<CircuitBasedPlanningPage> createState() =>
      _CircuitBasedPlanningPageState();
}

class _CircuitBasedPlanningPageState extends State<CircuitBasedPlanningPage> {
  List<TourismCircuit> _circuits = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _selectedCircuitIds = <String>{};
  final Set<String> _removedCircuitDestinationIds = <String>{};
  final Set<String> _customDestinationIds = <String>{};
  final Map<String, int> _assignedDays = <String, int>{};
  final Set<String> _restoredDraftDestinationIds = <String>{};
  List<PreBookedReservation> _reservations = const [];
  ItineraryDraft? _draft;
  ItineraryDraft? _baseDraft;
  ItineraryDraft? _lastOptimizedDraft;
  String? _draftError;
  String? _saveMessage;

  List<DestinationRecord> get _eligibleDestinations => widget.destinations
      .where(
        (destination) =>
            destination.source == DestinationRecordSource.database &&
            destination.isActive &&
            destination.isVerified &&
            isUuid(destination.id),
      )
      .toList();

  Map<String, DestinationRecord> get _directoryById => {
    for (final destination in _eligibleDestinations)
      destination.id: destination,
  };

  TourismCircuitRepository get _repository =>
      widget.repository ?? InMemoryTourismCircuitRepository.shared;

  Set<String> get _circuitDestinationIds => {
    for (final circuit in _circuits)
      if (_selectedCircuitIds.contains(circuit.id)) ...circuit.destinationIds,
  };

  Set<String> get _selectedDestinationIds {
    final result = _circuitDestinationIds
      ..removeAll(_removedCircuitDestinationIds);
    result.addAll(_customDestinationIds);
    result.removeWhere((id) => !_directoryById.containsKey(id));
    return result;
  }

  @override
  void initState() {
    super.initState();
    InMemoryTourismCircuitRepository.registerSharedDestinationIds(
      _eligibleDestinations.map((destination) => destination.id),
    );
    final draft = widget.initialDraft;
    if (draft != null && draft.method == PlanningMethod.circuitBased) {
      _draft = draft;
      _baseDraft = draft;
      _reservations = draft.preBookedReservations;
      _selectedCircuitIds.addAll(
        draft.selectedCircuits.map((circuit) => circuit.id),
      );
      _assignedDays.addEntries(
        draft.stops
            .where((stop) => stop.assignedDay != null)
            .map((stop) => MapEntry(stop.destinationId, stop.assignedDay!)),
      );
      _restoredDraftDestinationIds.addAll(
        draft.stops
            .where((stop) => stop.isIncluded)
            .map((stop) => stop.destinationId),
      );
    }
    _loadCircuits();
  }

  Future<void> _loadCircuits() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final available = await _repository.listPublished();
      final ids = _directoryById.keys.toSet();
      final qualified = available.where((circuit) {
        final errors = circuit.validateForTouristSelection(
          validDestinationIds: ids,
        );
        return errors.isEmpty;
      }).toList();
      if (mounted) {
        setState(() {
          _circuits = qualified;
          if (widget.initialDraft != null) {
            final baseDestinations = qualified
                .where((circuit) => _selectedCircuitIds.contains(circuit.id))
                .expand((circuit) => circuit.destinationIds)
                .toSet();
            _customDestinationIds
              ..clear()
              ..addAll(
                _restoredDraftDestinationIds.difference(baseDestinations),
              );
            _removedCircuitDestinationIds
              ..clear()
              ..addAll(
                baseDestinations.difference(_restoredDraftDestinationIds),
              );
          }
          final missingSelected = _selectedCircuitIds.difference(
            qualified.map((circuit) => circuit.id).toSet(),
          );
          if (missingSelected.isNotEmpty) {
            _error =
                'Some saved circuits are no longer published or valid: '
                '${missingSelected.join(', ')}. Their saved destination details remain intact.';
          }
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleCircuit(TourismCircuit circuit, bool selected) {
    setState(() {
      if (selected) {
        _selectedCircuitIds.add(circuit.id);
        for (final id in circuit.destinationIds) {
          _removedCircuitDestinationIds.remove(id);
        }
      } else {
        _selectedCircuitIds.remove(circuit.id);
        final stillPresent = _circuitDestinationIds;
        _removedCircuitDestinationIds.removeWhere(
          (id) => !stillPresent.contains(id),
        );
      }
      _assignedDays.removeWhere(
        (id, _) => !_selectedDestinationIds.contains(id),
      );
      _draft = null;
      _lastOptimizedDraft = null;
    });
  }

  void _toggleDestination(String id, bool selected) {
    setState(() {
      if (selected) {
        if (_circuitDestinationIds.contains(id)) {
          _removedCircuitDestinationIds.remove(id);
        } else {
          _customDestinationIds.add(id);
        }
      } else {
        if (_circuitDestinationIds.contains(id)) {
          _removedCircuitDestinationIds.add(id);
        }
        _customDestinationIds.remove(id);
        _assignedDays.remove(id);
      }
      _draft = null;
      _lastOptimizedDraft = null;
    });
  }

  Future<void> _manageReservations() async {
    final updated = await Navigator.of(context)
        .push<List<PreBookedReservation>>(
          MaterialPageRoute(
            builder: (_) => PreBookedReservationsPage(
              reservations: _reservations,
              destinations: widget.destinations,
              establishmentDirectoryRepository:
                  widget.establishmentDirectoryRepository,
            ),
          ),
        );
    if (mounted && updated != null) {
      setState(() {
        _reservations = updated;
        _draft = null;
      });
    }
  }

  void _buildDraft() {
    try {
      _draft = const CircuitPlanningDraftBuilder().build(
        trip: widget.trip,
        circuits: _circuits,
        selectedCircuitIds: _selectedCircuitIds.toList(),
        selectedDestinationIds: _orderedSelectedIds,
        directory: _eligibleDestinations,
        assignedDays: _assignedDays,
        preBookedReservations: _reservations,
        existingDraft: _baseDraft,
      );
      _baseDraft = _draft;
      _draftError = null;
      _saveMessage = null;
    } on Object catch (error) {
      _draftError = error.toString().replaceFirst('Invalid argument(s): ', '');
    }
    setState(() {});
  }

  List<String> get _orderedSelectedIds {
    final ids = _selectedDestinationIds.toList();
    ids.sort((a, b) {
      final orderA = _assignedDays[a] ?? 1;
      final orderB = _assignedDays[b] ?? 1;
      return orderA.compareTo(orderB);
    });
    return ids;
  }

  Future<LocalItineraryDraftStore> _store() async =>
      widget.localDraftStore ?? await LocalItineraryDraftStore.open();

  Future<void> _saveDraft() async {
    final draft = _draft;
    if (draft == null) return;
    try {
      await (await _store()).saveDraft(draft);
      if (mounted) {
        setState(() => _saveMessage = 'Draft saved on this device only.');
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveMessage = 'Could not save draft: $error');
      }
    }
  }

  Future<void> _reviewAndOptimize() async {
    final draft = _draft;
    if (draft == null) return;
    final result = await Navigator.of(context).push<ItineraryDraft>(
      MaterialPageRoute(
        builder: (_) => SystemGeneratedDraftReviewPage(
          draft: draft,
          qualifiedWorkflow: widget.qualifiedMogaWorkflow,
          localDraftStore: widget.localDraftStore,
          destinationsForReservations: widget.destinations,
          establishmentDirectoryRepository:
              widget.establishmentDirectoryRepository,
          onReservationsChanged: (items) {
            if (!mounted) return;
            setState(() {
              _reservations = items;
              _draft = _draft?.withPreBookedReservations(items);
              _baseDraft = _baseDraft?.withPreBookedReservations(items);
            });
          },
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() => _lastOptimizedDraft = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: TouristPlanningTheme.light,
      child: Builder(builder: _buildPage),
    );
  }

  Widget _buildPage(BuildContext context) {
    final selectedIds = _selectedDestinationIds;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Circuit-based planning'),
        actions: [
          IconButton(
            key: const Key('circuit_manage_prebooked'),
            tooltip: 'Pre-Booked arrangements (optional)',
            onPressed: _manageReservations,
            icon: const Icon(Icons.event_note),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : PlanningContentFrame(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: ListTile(
                        key: const Key('circuit_trip_configuration'),
                        leading: const Icon(Icons.tune),
                        title: Text(
                          '${widget.trip.durationDays} day(s) · ${widget.trip.availableHoursPerDay} hours per day',
                        ),
                        subtitle: Text(
                          'Origin, dates, budget, group and travel mode are retained from shared trip settings. CARS is not used in Circuit-Based Planning.',
                        ),
                      ),
                    ),
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Tourism circuits are published destination groupings. Their catalogue order does not require a visit sequence; you can combine circuits and edit the destination set before MO-GA.',
                        ),
                      ),
                    ),
                    if (_error != null)
                      Card(
                        child: ListTile(
                          key: const Key('circuit_catalogue_error'),
                          title: Text(_error!),
                          trailing: IconButton(
                            onPressed: _loadCircuits,
                            icon: const Icon(Icons.refresh),
                          ),
                        ),
                      ),
                    if (_circuits.isEmpty)
                      const Card(
                        key: Key('no_published_tourism_circuits'),
                        child: ListTile(
                          title: Text('No published circuits are available'),
                          subtitle: Text(
                            'The current circuit catalogue is local development data and starts empty. Tourism Office circuits have not been deployed or supplied.',
                          ),
                        ),
                      ),
                    for (final circuit in _circuits)
                      CheckboxListTile(
                        key: Key('select_circuit_${circuit.id}'),
                        value: _selectedCircuitIds.contains(circuit.id),
                        title: Text(circuit.name),
                        subtitle: Text(
                          '${circuit.description}\n${circuit.destinationIds.length} grouped destinations',
                        ),
                        isThreeLine: true,
                        onChanged: (value) =>
                            _toggleCircuit(circuit, value == true),
                      ),
                    if (_circuits.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Customize destinations (${selectedIds.length} selected)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final destination in _eligibleDestinations)
                        CheckboxListTile(
                          key: Key('circuit_stop_${destination.id}'),
                          value: selectedIds.contains(destination.id),
                          title: Text(destination.name),
                          subtitle: Text(
                            _circuitDestinationIds.contains(destination.id)
                                ? 'Included by selected circuit(s)'
                                : 'Additional verified directory destination',
                          ),
                          onChanged: (value) =>
                              _toggleDestination(destination.id, value == true),
                        ),
                      if (widget.trip.durationDays > 1)
                        for (final id in _orderedSelectedIds)
                          DropdownButtonFormField<int>(
                            key: Key('circuit_day_$id'),
                            initialValue: _assignedDays[id],
                            decoration: InputDecoration(
                              labelText:
                                  'Day for ${_directoryById[id]?.name ?? id}',
                            ),
                            items: [
                              for (
                                var day = 1;
                                day <= widget.trip.durationDays;
                                day++
                              )
                                DropdownMenuItem(
                                  value: day,
                                  child: Text('Day $day'),
                                ),
                            ],
                            onChanged: (day) {
                              if (day != null) {
                                setState(() => _assignedDays[id] = day);
                              }
                            },
                          ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('build_circuit_draft'),
                        onPressed: _buildDraft,
                        icon: const Icon(Icons.preview_outlined),
                        label: const Text('Review selected destinations'),
                      ),
                    ],
                    if (_draftError != null)
                      Card(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: ListTile(
                          key: const Key('circuit_draft_error'),
                          title: Text(_draftError!),
                        ),
                      ),
                    if (_draft != null) ...[
                      Card(
                        key: const Key('circuit_draft_review'),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Circuit draft review',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              for (final circuit in _draft!.selectedCircuits)
                                Text(
                                  'Circuit: ${circuit.name} (${circuit.id})',
                                ),
                              for (final stop in _draft!.stops)
                                Text(
                                  '${stop.destination.name}${widget.trip.durationDays > 1 ? ' · Day ${stop.assignedDay ?? 'unassigned'}' : ''}',
                                ),
                              if (_draft!.preBookedReservations.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  'Pre-Booked arrangements (tourist-reported)',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                for (final reservation
                                    in _draft!.preBookedReservations)
                                  Text(
                                    '${preBookedReservationTypeLabel(reservation)} · ${reservation.nameSnapshot} · ${preBookedScheduleLabel(reservation)} · ${reservation.locationSnapshot ?? 'Location unresolved'}'
                                    '${reservation.latitude == null ? ' · coordinates unresolved' : ''}'
                                    '${assessReservationOverlaps(_draft!.preBookedReservations).knownOverlaps.any((overlap) => overlap.firstReservationId == reservation.id || overlap.secondReservationId == reservation.id) ? ' · known schedule overlap' : ''}'
                                    '${assessReservationOverlaps(_draft!.preBookedReservations).unassessedReservationIds.contains(reservation.id) ? ' · full timing unknown' : ''}',
                                  ),
                                const Text(
                                  'These entries are retained but are not current MO-GA constraints.',
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        key: const Key('save_circuit_draft'),
                        onPressed: _saveDraft,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Save draft on this device'),
                      ),
                      FilledButton.icon(
                        key: const Key('optimize_circuit_draft'),
                        onPressed:
                            _draft!.preBookedReservations.isNotEmpty &&
                                widget.qualifiedMogaWorkflow == null
                            ? null
                            : _reviewAndOptimize,
                        icon: const Icon(Icons.route),
                        label: Text(
                          _draft!.preBookedReservations.isNotEmpty &&
                                  widget.qualifiedMogaWorkflow == null
                              ? 'Optimization unavailable with reservations'
                              : 'Continue to MO-GA review',
                        ),
                      ),
                      if (_draft!.preBookedReservations.isNotEmpty &&
                          widget.qualifiedMogaWorkflow == null)
                        const Card(
                          key: Key('circuit_reservation_optimization_guard'),
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              'MO-GA is unavailable for this draft because the current optimizer does not account for Pre-Booked schedules. The draft can be saved and reviewed without optimization.',
                            ),
                          ),
                        ),
                    ],
                    if (_saveMessage != null)
                      Text(
                        _saveMessage!,
                        key: const Key('circuit_save_status'),
                      ),
                    if (_lastOptimizedDraft != null)
                      const Card(
                        key: Key('circuit_optimized_result_status'),
                        child: ListTile(
                          title: Text('MO-GA proposal reviewed'),
                          subtitle: Text(
                            'The reviewed result is held in this session. The editable circuit draft remains available for local saving.',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
