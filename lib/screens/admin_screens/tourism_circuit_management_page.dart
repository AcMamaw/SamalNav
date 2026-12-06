import 'package:flutter/material.dart';

import '../../models/destination_record.dart';
import '../../models/itinerary_draft.dart';
import '../../models/tourism_circuit.dart';
import '../../services/tourism_circuit_repository.dart';

class TourismCircuitManagementPage extends StatefulWidget {
  final TourismCircuitRepository repository;
  final List<DestinationRecord> destinations;
  final CircuitManagementActor actor;

  const TourismCircuitManagementPage({
    super.key,
    required this.repository,
    required this.destinations,
    required this.actor,
  });

  @override
  State<TourismCircuitManagementPage> createState() =>
      _TourismCircuitManagementPageState();
}

class _TourismCircuitManagementPageState
    extends State<TourismCircuitManagementPage> {
  List<TourismCircuit> _circuits = const [];
  bool _loading = true;
  String? _error;

  List<DestinationRecord> get _eligibleDestinations => widget.destinations
      .where(
        (destination) =>
            destination.source == DestinationRecordSource.database &&
            destination.isActive &&
            destination.isVerified &&
            isUuid(destination.id),
      )
      .toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TourismCircuitManagementPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final circuits = await widget.repository.listAll();
      if (mounted) setState(() => _circuits = circuits);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([TourismCircuit? circuit]) async {
    final edited = await showDialog<TourismCircuit>(
      context: context,
      builder: (_) => _CircuitEditorDialog(
        circuit: circuit,
        destinations: _eligibleDestinations,
        actor: widget.actor,
      ),
    );
    if (edited == null || !mounted) return;
    try {
      if (circuit == null) {
        await widget.repository.create(edited, actor: widget.actor);
      } else {
        await widget.repository.update(edited, actor: widget.actor);
      }
      await _load();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _setState(
    TourismCircuit circuit,
    TourismCircuitPublicationState state,
  ) async {
    try {
      await widget.repository.setPublicationState(
        circuit.id,
        state,
        actor: widget.actor,
      );
      await _load();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _archive(TourismCircuit circuit) async {
    try {
      await widget.repository.archive(circuit.id, actor: widget.actor);
      await _load();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tourism circuits',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('create_tourism_circuit'),
                      onPressed: widget.actor.mayManage ? () => _edit() : null,
                      icon: const Icon(Icons.add),
                      label: const Text('Create circuit'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'Development catalogue only. Circuits created here are held in memory on this device and are not deployed or synchronized. Stored destination order is for display; circuits are geographic groupings, not required visit sequences. Database-side administrator authorization and a deployed Tourism Office catalogue are still required for production.',
                    ),
                  ),
                ),
                if (_eligibleDestinations.isEmpty)
                  const Card(
                    key: Key('circuit_no_destination_directory'),
                    child: ListTile(
                      title: Text('No eligible destination directory records'),
                      subtitle: Text(
                        'Only active, verified destinations with canonical UUIDs can be added to circuits.',
                      ),
                    ),
                  ),
                if (_error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      key: const Key('circuit_management_error'),
                      title: Text(_error!),
                      trailing: IconButton(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  ),
                if (_circuits.isEmpty)
                  const Card(
                    key: Key('circuit_catalogue_empty'),
                    child: ListTile(
                      title: Text('No local circuits yet'),
                      subtitle: Text(
                        'Create synthetic development entries from verified directory destinations. No production circuits are preloaded.',
                      ),
                    ),
                  )
                else
                  for (final circuit in _circuits)
                    Card(
                      key: Key('admin_circuit_${circuit.id}'),
                      child: ExpansionTile(
                        title: Text(circuit.name),
                        subtitle: Text(
                          '${circuit.publicationState.name} · ${circuit.destinationIds.length} destinations',
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(circuit.description),
                            ),
                          ),
                          for (final id in circuit.destinationIds)
                            ListTile(
                              dense: true,
                              title: Text(_destinationName(id)),
                              subtitle: Text(id),
                            ),
                          Wrap(
                            children: [
                              TextButton.icon(
                                onPressed: widget.actor.mayManage
                                    ? () => _edit(circuit)
                                    : null,
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Edit'),
                              ),
                              if (circuit.publicationState !=
                                  TourismCircuitPublicationState.archived)
                                TextButton.icon(
                                  key: Key('toggle_publish_${circuit.id}'),
                                  onPressed: widget.actor.mayManage
                                      ? () => _setState(
                                          circuit,
                                          circuit.isPublished
                                              ? TourismCircuitPublicationState
                                                    .unpublished
                                              : TourismCircuitPublicationState
                                                    .published,
                                        )
                                      : null,
                                  icon: Icon(
                                    circuit.isPublished
                                        ? Icons.visibility_off_outlined
                                        : Icons.publish_outlined,
                                  ),
                                  label: Text(
                                    circuit.isPublished
                                        ? 'Unpublish'
                                        : 'Publish',
                                  ),
                                ),
                              TextButton.icon(
                                onPressed:
                                    widget.actor.mayManage &&
                                        circuit.publicationState !=
                                            TourismCircuitPublicationState
                                                .archived
                                    ? () => _archive(circuit)
                                    : null,
                                icon: const Icon(Icons.archive_outlined),
                                label: const Text('Archive'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    ),
  );

  String _destinationName(String id) =>
      _eligibleDestinations
          .where((destination) => destination.id == id)
          .map((destination) => destination.name)
          .firstOrNull ??
      id;
}

class _CircuitEditorDialog extends StatefulWidget {
  final TourismCircuit? circuit;
  final List<DestinationRecord> destinations;
  final CircuitManagementActor actor;

  const _CircuitEditorDialog({
    required this.circuit,
    required this.destinations,
    required this.actor,
  });

  @override
  State<_CircuitEditorDialog> createState() => _CircuitEditorDialogState();
}

class _CircuitEditorDialogState extends State<_CircuitEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.circuit?.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.circuit?.description ?? '',
  );
  late final List<String> _destinationIds = [
    ...?widget.circuit?.destinationIds,
  ];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final now = DateTime.now().toUtc();
    final current = widget.circuit;
    final circuit = current == null
        ? TourismCircuit.newDraft(
            name: _name.text.trim(),
            description: _description.text.trim(),
            destinationIds: _destinationIds,
            createdBy: widget.actor.userId,
            now: now,
          )
        : TourismCircuit(
            id: current.id,
            name: _name.text.trim(),
            description: _description.text.trim(),
            destinationIds: _destinationIds,
            publicationState: current.publicationState,
            createdAt: current.createdAt,
            updatedAt: now,
            createdBy: current.createdBy,
            updatedBy: widget.actor.userId,
          );
    final errors = circuit.validate(
      validDestinationIds: widget.destinations.map((item) => item.id).toSet(),
    );
    if (errors.isNotEmpty) {
      setState(() => _error = errors.join('\n'));
      return;
    }
    Navigator.pop(context, circuit);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.circuit == null ? 'Create circuit' : 'Edit circuit'),
    content: SizedBox(
      width: 560,
      child: Form(
        key: _formKey,
        child: ListView(
          shrinkWrap: true,
          children: [
            TextFormField(
              key: const Key('circuit_name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'Circuit name'),
              validator: _required,
            ),
            TextFormField(
              key: const Key('circuit_description'),
              controller: _description,
              decoration: const InputDecoration(labelText: 'Description'),
              minLines: 2,
              maxLines: 4,
              validator: _required,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'Included destinations (stored order is not route order)',
              ),
            ),
            for (final destination in widget.destinations)
              CheckboxListTile(
                key: Key('circuit_destination_${destination.id}'),
                value: _destinationIds.contains(destination.id),
                title: Text(destination.name),
                subtitle: Text(destination.id),
                onChanged: (selected) => setState(() {
                  if (selected == true) {
                    if (!_destinationIds.contains(destination.id)) {
                      _destinationIds.add(destination.id);
                    }
                  } else {
                    _destinationIds.remove(destination.id);
                  }
                }),
              ),
            for (var index = 0; index < _destinationIds.length; index++)
              ListTile(
                key: Key('circuit_order_${_destinationIds[index]}'),
                title: Text(
                  '${index + 1}. ${_nameFor(_destinationIds[index])}',
                ),
                trailing: Wrap(
                  children: [
                    IconButton(
                      tooltip: 'Move up',
                      onPressed: index == 0
                          ? null
                          : () => setState(() => _move(index, -1)),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      tooltip: 'Move down',
                      onPressed: index == _destinationIds.length - 1
                          ? null
                          : () => setState(() => _move(index, 1)),
                      icon: const Icon(Icons.arrow_downward),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Text(_error!, key: const Key('circuit_form_validation_error')),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('save_tourism_circuit'),
        onPressed: _save,
        child: const Text('Save circuit'),
      ),
    ],
  );

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  String _nameFor(String id) =>
      widget.destinations
          .where((destination) => destination.id == id)
          .map((destination) => destination.name)
          .firstOrNull ??
      id;

  void _move(int index, int delta) {
    final value = _destinationIds.removeAt(index);
    _destinationIds.insert(index + delta, value);
  }
}
