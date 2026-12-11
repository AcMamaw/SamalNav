import 'package:flutter/material.dart';

import '../../models/destination_record.dart';
import '../../models/pre_booked_reservation.dart';
import '../../models/public_establishment_record.dart';
import '../../services/establishment_directory_repository.dart';
import '../../theme/tourist_planning_theme.dart';
import '../../widgets/planning_content_frame.dart';

bool _isUuid(String value) => RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
).hasMatch(value);

String preBookedReservationTypeLabel(PreBookedReservation reservation) =>
    switch (reservation.type) {
      PreBookedReservationType.accommodation => 'Accommodation',
      PreBookedReservationType.activity => 'Activity',
      PreBookedReservationType.dining => 'Dining',
      PreBookedReservationType.other => 'Other',
    };

String preBookedScheduleLabel(PreBookedReservation reservation) {
  final stay = reservation.accommodationStay;
  if (stay != null) {
    final times = [
      if (stay.checkInTime != null) 'check-in ${stay.checkInTime}',
      if (stay.checkOutTime != null) 'check-out ${stay.checkOutTime}',
    ];
    return 'Stay ${stay.checkInDate.toIso8601String()} to '
        '${stay.checkOutDate.toIso8601String()}'
        '${times.isEmpty ? '' : ' · ${times.join(', ')}'} (Asia/Manila dates)';
  }
  final appointment = reservation.appointmentTime;
  if (appointment == null) return 'Schedule not supplied';
  String manila(DateTime instant) {
    final local = instant.add(const Duration(hours: 8));
    final date =
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  final detail = switch (appointment.suppliedAs) {
    AppointmentTimeInputKind.startOnly => 'end/duration not supplied',
    AppointmentTimeInputKind.endTime =>
      'ends ${manila(appointment.suppliedEndsAt!)}',
    AppointmentTimeInputKind.duration =>
      'duration ${appointment.suppliedDurationSeconds} seconds',
  };
  return 'Starts ${manila(appointment.startsAt)} · $detail (Asia/Manila)';
}

/// Shared local editor for tourist-reported arrangements made outside SAMAL NAV.
/// It only returns values to the caller; the existing draft store owns saving.
class PreBookedReservationsPage extends StatefulWidget {
  final List<PreBookedReservation> reservations;
  final List<DestinationRecord> destinations;
  final EstablishmentDirectoryRepository establishmentDirectoryRepository;

  const PreBookedReservationsPage({
    super.key,
    this.reservations = const [],
    this.destinations = const [],
    this.establishmentDirectoryRepository =
        const UnconfiguredEstablishmentDirectoryRepository(),
  });

  @override
  State<PreBookedReservationsPage> createState() =>
      _PreBookedReservationsPageState();
}

class _PreBookedReservationsPageState extends State<PreBookedReservationsPage> {
  late final List<PreBookedReservation> _reservations = [
    ...widget.reservations,
  ];
  List<PublicEstablishmentRecord> _eligibleEstablishments = const [];
  bool _directoryLoaded = false;
  String? _directoryError;

  @override
  void initState() {
    super.initState();
    _loadDirectory();
  }

  Future<void> _loadDirectory() async {
    try {
      final snapshot = await widget.establishmentDirectoryRepository
          .listEligible();
      if (!mounted) return;
      setState(() {
        _eligibleEstablishments = snapshot.establishments;
        _directoryError = null;
        _directoryLoaded = true;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _eligibleEstablishments = const [];
        _directoryError = error.toString();
        _directoryLoaded = true;
      });
    }
  }

  Future<void> _edit([PreBookedReservation? current]) async {
    await _loadDirectory();
    if (!mounted) return;
    final value = await showDialog<PreBookedReservation>(
      context: context,
      builder: (context) => _ReservationEditorDialog(
        reservation: current,
        destinations: widget.destinations
            .where(
              (destination) =>
                  destination.source == DestinationRecordSource.database &&
                  destination.isActive &&
                  destination.isVerified &&
                  _isUuid(destination.id),
            )
            .toList(),
        establishments: _eligibleEstablishments,
        directoryError: _directoryError,
      ),
    );
    if (value == null || !mounted) return;
    setState(() {
      final index = _reservations.indexWhere((item) => item.id == value.id);
      if (index < 0) {
        _reservations.add(value);
      } else {
        _reservations[index] = value;
      }
    });
  }

  Future<void> _remove(PreBookedReservation reservation) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove itinerary record?'),
        content: const Text(
          'Remove this reservation from your itinerary? This will not cancel your actual reservation with the establishment.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove from itinerary'),
          ),
        ],
      ),
    );
    if (remove == true && mounted) {
      setState(
        () => _reservations.removeWhere((item) => item.id == reservation.id),
      );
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
    final overlaps = assessReservationOverlaps(_reservations);
    final reservationById = {for (final item in _reservations) item.id: item};
    final unresolvedLocationCount = _reservations
        .where((item) => item.latitude == null || item.longitude == null)
        .length;
    return Scaffold(
      appBar: AppBar(title: const Text('Pre-Booked arrangements')),
      body: SafeArea(
        child: PlanningContentFrame(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Optional trip information',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'These are arrangements you made outside SAMAL NAV. SAMAL NAV does not create, confirm, pay for, or cancel them. You can continue without adding any.',
                      ),
                      SizedBox(height: 6),
                      Text(reservationVerificationLabel),
                    ],
                  ),
                ),
              ),
              if (overlaps.knownOverlaps.isNotEmpty)
                _Notice(
                  key: const Key('prebooked_known_overlaps'),
                  message:
                      'Known schedule overlap detected. Review the listed times; reservations are not changed automatically.',
                  error: true,
                ),
              if (overlaps.unassessedReservationIds.isNotEmpty)
                _Notice(
                  key: const Key('prebooked_incomplete_schedule'),
                  message:
                      'Some appointment schedules have no supplied end or duration. Their complete timing and route feasibility are unknown.',
                ),
              if (unresolvedLocationCount > 0)
                _Notice(
                  key: const Key('prebooked_incomplete_location'),
                  message:
                      '$unresolvedLocationCount arrangement(s) have no coordinates. Their location and route feasibility are unknown.',
                ),
              if (_reservations.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('No Pre-Booked arrangements added.'),
                    subtitle: Text('This is optional.'),
                  ),
                )
              else
                for (final reservation in _reservations)
                  _ReservationCard(
                    reservation: reservation,
                    directoryStatus: _directoryStatus(reservation),
                    conflicts: overlaps.knownOverlaps.any(
                      (overlap) =>
                          overlap.firstReservationId == reservation.id ||
                          overlap.secondReservationId == reservation.id,
                    ),
                    onEdit: () => _edit(reservation),
                    onRemove: () => _remove(reservation),
                  ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('add_prebooked_reservation'),
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Add an arrangement'),
              ),
              if (reservationById.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Valid form data does not prove travel feasibility. Unknown locations or travel times remain unknown.',
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Align(
            alignment: Alignment.center,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('continue_without_prebooked'),
                      onPressed: () => Navigator.pop(context, _reservations),
                      child: Text(
                        _reservations.isEmpty
                            ? 'Continue without reservations'
                            : 'Continue with current reservations',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('continue_with_prebooked'),
                      onPressed: () => Navigator.pop(context, _reservations),
                      child: const Text('Continue'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _directoryStatus(PreBookedReservation reservation) {
    if (reservation.establishmentId == null || !_directoryLoaded) return null;
    if (_directoryError != null) {
      return 'Establishment directory unavailable; saved details retained.';
    }
    if (_eligibleEstablishments.any(
      (record) => record.id == reservation.establishmentId,
    )) {
      return 'Currently listed in the eligible directory.';
    }
    return 'Directory listing unavailable; saved details retained.';
  }
}

class _Notice extends StatelessWidget {
  final String message;
  final bool error;

  const _Notice({super.key, required this.message, this.error = false});

  @override
  Widget build(BuildContext context) => Card(
    color: error ? Theme.of(context).colorScheme.errorContainer : null,
    child: Padding(padding: const EdgeInsets.all(12), child: Text(message)),
  );
}

class _ReservationCard extends StatelessWidget {
  final PreBookedReservation reservation;
  final String? directoryStatus;
  final bool conflicts;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const _ReservationCard({
    required this.reservation,
    required this.directoryStatus,
    required this.conflicts,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        key: Key('prebooked_item_${reservation.id}'),
        leading: const Icon(Icons.event_note),
        title: Text(reservation.nameSnapshot),
        subtitle: Text(
          '${preBookedReservationTypeLabel(reservation)} · ${preBookedScheduleLabel(reservation)}\n${reservation.locationSnapshot ?? 'Location unresolved'}${conflicts ? '\nKnown schedule overlap' : ''}${directoryStatus == null ? '' : '\n$directoryStatus'}\n$reservationVerificationLabel',
        ),
        isThreeLine: true,
        trailing: Wrap(
          children: [
            IconButton(
              tooltip: 'Edit',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Remove from itinerary',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReservationEditorDialog extends StatefulWidget {
  final PreBookedReservation? reservation;
  final List<DestinationRecord> destinations;
  final List<PublicEstablishmentRecord> establishments;
  final String? directoryError;

  const _ReservationEditorDialog({
    required this.reservation,
    required this.destinations,
    required this.establishments,
    required this.directoryError,
  });

  @override
  State<_ReservationEditorDialog> createState() =>
      _ReservationEditorDialogState();
}

class _ReservationEditorDialogState extends State<_ReservationEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late PreBookedReservationType _type =
      widget.reservation?.type ?? PreBookedReservationType.activity;
  late final TextEditingController _name = TextEditingController(
    text: widget.reservation?.nameSnapshot ?? '',
  );
  late final TextEditingController _other = TextEditingController(
    text: widget.reservation?.otherDescription ?? '',
  );
  late final TextEditingController _location = TextEditingController(
    text: widget.reservation?.locationSnapshot ?? '',
  );
  late final TextEditingController _lat = TextEditingController(
    text: widget.reservation?.latitude?.toString() ?? '',
  );
  late final TextEditingController _lng = TextEditingController(
    text: widget.reservation?.longitude?.toString() ?? '',
  );
  late final TextEditingController _notes = TextEditingController(
    text: widget.reservation?.notes ?? '',
  );
  late final TextEditingController _startDate = TextEditingController(
    text: _initialStartDate(),
  );
  late final TextEditingController _startTime = TextEditingController(
    text: _initialStartTime(),
  );
  late final TextEditingController _endTime = TextEditingController(
    text: _initialEndTime(),
  );
  late final TextEditingController _endDate = TextEditingController(
    text: _initialEndDate(),
  );
  late final TextEditingController _duration = TextEditingController(
    text: _initialDuration(),
  );
  late final TextEditingController _checkIn = TextEditingController(
    text: _initialCheckIn(),
  );
  late final TextEditingController _checkOut = TextEditingController(
    text: _initialCheckOut(),
  );
  late final TextEditingController _checkInTime = TextEditingController(
    text: widget.reservation?.accommodationStay?.checkInTime ?? '',
  );
  late final TextEditingController _checkOutTime = TextEditingController(
    text: widget.reservation?.accommodationStay?.checkOutTime ?? '',
  );
  String? _destinationId;
  bool _destinationSelectionChanged = false;
  String? _establishmentId;
  late AppointmentTimeInputKind _timeKind;
  String? _error;

  String _initialStartDate() {
    final value = widget.reservation?.appointmentTime?.startsAt.add(
      const Duration(hours: 8),
    );
    return value == null ? '' : _date(value);
  }

  String _initialStartTime() {
    final value = widget.reservation?.appointmentTime?.startsAt.add(
      const Duration(hours: 8),
    );
    return value == null ? '' : _clock(value);
  }

  String _initialEndTime() {
    final value = widget.reservation?.appointmentTime?.suppliedEndsAt?.add(
      const Duration(hours: 8),
    );
    return value == null ? '' : _clock(value);
  }

  String _initialEndDate() {
    final value = widget.reservation?.appointmentTime?.suppliedEndsAt?.add(
      const Duration(hours: 8),
    );
    return value == null ? '' : _date(value);
  }

  String _initialDuration() {
    final value = widget.reservation?.appointmentTime?.suppliedDurationSeconds;
    return value == null ? '' : (value / 60).toString();
  }

  String _initialCheckIn() =>
      widget.reservation?.accommodationStay?.checkInDate.toIso8601String() ??
      '';
  String _initialCheckOut() =>
      widget.reservation?.accommodationStay?.checkOutDate.toIso8601String() ??
      '';
  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  static String _clock(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _destinationId = widget.reservation?.destinationId;
    _establishmentId = widget.reservation?.establishmentId;
    _timeKind =
        widget.reservation?.appointmentTime?.suppliedAs ??
        AppointmentTimeInputKind.startOnly;
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _other,
      _location,
      _lat,
      _lng,
      _notes,
      _startDate,
      _startTime,
      _endTime,
      _endDate,
      _duration,
      _checkIn,
      _checkOut,
      _checkInTime,
      _checkOutTime,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  DateTime _manilaInstant(String date, String time) {
    final parsedDate = ReservationLocalDate.parse(date);
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(time);
    if (match == null) {
      throw const FormatException('Use 24-hour HH:mm for time.');
    }
    // The approved schedule timezone is Asia/Manila (UTC+08:00).
    return DateTime.utc(
      parsedDate.year,
      parsedDate.month,
      parsedDate.day,
      int.parse(match[1]!) - 8,
      int.parse(match[2]!),
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    try {
      DestinationRecord? destination;
      for (final item in widget.destinations) {
        if (item.id == _destinationId) {
          destination = item;
          break;
        }
      }
      PublicEstablishmentRecord? establishment;
      for (final item in widget.establishments) {
        if (item.id == _establishmentId) {
          establishment = item;
          break;
        }
      }
      final latText = _lat.text.trim();
      final lngText = _lng.text.trim();
      if ((latText.isEmpty) != (lngText.isEmpty)) {
        throw ArgumentError('Enter both coordinates or leave both blank.');
      }
      final establishmentCoordinates =
          establishment?.latitude != null && establishment?.longitude != null;
      final preserveExistingEstablishmentSnapshot =
          widget.reservation?.establishmentId != null &&
          widget.reservation!.establishmentId == _establishmentId;
      final preserveExistingDestinationSnapshot =
          _establishmentId == null &&
          !_destinationSelectionChanged &&
          widget.reservation?.destinationId != null &&
          widget.reservation!.destinationId == _destinationId;
      final preserveExistingLinkedSnapshot =
          preserveExistingEstablishmentSnapshot ||
          preserveExistingDestinationSnapshot;
      final destinationCoordinates = destination?.hasUsableCoordinates == true;
      final directoryCoordinates =
          establishmentCoordinates || destinationCoordinates;
      final latitude = preserveExistingLinkedSnapshot
          ? widget.reservation!.latitude
          : establishmentCoordinates
          ? establishment!.latitude
          : destinationCoordinates
          ? destination!.lat
          : latText.isEmpty
          ? null
          : double.parse(latText);
      final longitude = preserveExistingLinkedSnapshot
          ? widget.reservation!.longitude
          : establishmentCoordinates
          ? establishment!.longitude
          : destinationCoordinates
          ? destination!.lng
          : lngText.isEmpty
          ? null
          : double.parse(lngText);
      final locationSource = preserveExistingLinkedSnapshot
          ? widget.reservation!.locationSource
          : latitude == null
          ? ReservationLocationSource.unknown
          : directoryCoordinates
          ? ReservationLocationSource.directory
          : ReservationLocationSource.touristEntered;
      ReservationAppointmentTime? appointment;
      ReservationAccommodationStay? stay;
      if (_type == PreBookedReservationType.accommodation) {
        stay = ReservationAccommodationStay(
          checkInDate: ReservationLocalDate.parse(_checkIn.text.trim()),
          checkOutDate: ReservationLocalDate.parse(_checkOut.text.trim()),
          checkInTime: _checkInTime.text.trim().isEmpty
              ? null
              : _checkInTime.text.trim(),
          checkOutTime: _checkOutTime.text.trim().isEmpty
              ? null
              : _checkOutTime.text.trim(),
          overnightLocationSnapshot:
              destination?.location ??
              (_location.text.trim().isEmpty ? null : _location.text.trim()),
        );
      } else {
        final start = _manilaInstant(
          _startDate.text.trim(),
          _startTime.text.trim(),
        );
        appointment = switch (_timeKind) {
          AppointmentTimeInputKind.startOnly => ReservationAppointmentTime(
            startsAt: start,
            suppliedAs: _timeKind,
          ),
          AppointmentTimeInputKind.endTime => ReservationAppointmentTime(
            startsAt: start,
            suppliedAs: _timeKind,
            suppliedEndsAt: _manilaInstant(
              _endDate.text.trim(),
              _endTime.text.trim(),
            ),
          ),
          AppointmentTimeInputKind.duration => ReservationAppointmentTime(
            startsAt: start,
            suppliedAs: _timeKind,
            suppliedDurationSeconds: (int.parse(_duration.text.trim()) * 60),
          ),
        };
      }
      final record = PreBookedReservation(
        id: widget.reservation?.id,
        type: _type,
        nameSnapshot: preserveExistingLinkedSnapshot
            ? widget.reservation!.nameSnapshot
            : establishment?.name ?? destination?.name ?? _name.text.trim(),
        otherDescription: _type == PreBookedReservationType.other
            ? _other.text.trim()
            : null,
        establishmentId: _establishmentId,
        destinationId: _establishmentId == null
            ? destination?.id ??
                  (preserveExistingDestinationSnapshot
                      ? widget.reservation!.destinationId
                      : null)
            : null,
        locationSnapshot: preserveExistingLinkedSnapshot
            ? widget.reservation!.locationSnapshot
            : establishment?.address ??
                  destination?.location ??
                  (_location.text.trim().isEmpty
                      ? null
                      : _location.text.trim()),
        latitude: latitude,
        longitude: longitude,
        locationSource: locationSource,
        appointmentTime: appointment,
        accommodationStay: stay,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        createdAt: widget.reservation?.createdAt,
        updatedAt: DateTime.now().toUtc(),
      );
      Navigator.pop(context, record);
    } on Object catch (error) {
      setState(
        () => _error = error.toString().replaceFirst('ArgumentError: ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.reservation == null ? 'Add arrangement' : 'Edit arrangement',
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<PreBookedReservationType>(
                key: const Key('prebooked_type'),
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(
                    value: PreBookedReservationType.accommodation,
                    child: Text('Accommodation'),
                  ),
                  DropdownMenuItem(
                    value: PreBookedReservationType.activity,
                    child: Text('Activity'),
                  ),
                  DropdownMenuItem(
                    value: PreBookedReservationType.dining,
                    child: Text('Dining'),
                  ),
                  DropdownMenuItem(
                    value: PreBookedReservationType.other,
                    child: Text('Other'),
                  ),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
              ),
              if (widget.destinations.isNotEmpty || _destinationId != null)
                DropdownButtonFormField<String?>(
                  key: const Key('prebooked_destination'),
                  isExpanded: true,
                  initialValue: _destinationId,
                  decoration: const InputDecoration(
                    labelText: 'Directory destination (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Off-directory / enter details'),
                    ),
                    if (_destinationId != null &&
                        !widget.destinations.any(
                          (item) => item.id == _destinationId,
                        ))
                      DropdownMenuItem<String?>(
                        value: _destinationId,
                        child: Text(
                          'Unavailable destination',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ...widget.destinations.map(
                      (item) => DropdownMenuItem<String?>(
                        value: item.id,
                        child: Text(item.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() {
                    _destinationId = value;
                    _destinationSelectionChanged = true;
                    if (value != null) _establishmentId = null;
                  }),
                ),
              if (_establishmentId != null || widget.establishments.isNotEmpty)
                DropdownButtonFormField<String?>(
                  key: const Key('prebooked_establishment'),
                  isExpanded: true,
                  initialValue: _establishmentId,
                  decoration: const InputDecoration(
                    labelText: 'Eligible establishment (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Off-directory / enter details'),
                    ),
                    if (_establishmentId != null &&
                        !widget.establishments.any(
                          (item) => item.id == _establishmentId,
                        ))
                      DropdownMenuItem<String?>(
                        value: _establishmentId,
                        child: Text(
                          'Unavailable establishment',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ...widget.establishments.map(
                      (item) => DropdownMenuItem<String?>(
                        value: item.id,
                        child: Text(item.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() {
                    _establishmentId = value;
                    if (value != null) _destinationId = null;
                  }),
                ),
              if (widget.directoryError != null)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Directory unavailable. Existing linked details are retained; off-directory details can still be entered.',
                    key: Key('prebooked_establishment_directory_unavailable'),
                  ),
                ),
              if (_establishmentId == null && _destinationId == null)
                TextFormField(
                  key: const Key('prebooked_name'),
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Establishment or arrangement name',
                  ),
                  validator: _required,
                ),
              if (_establishmentId == null && _destinationId == null)
                TextFormField(
                  key: const Key('prebooked_location'),
                  controller: _location,
                  decoration: const InputDecoration(
                    labelText: 'Location details (optional)',
                  ),
                ),
              if (_establishmentId == null && _destinationId == null) ...[
                TextFormField(
                  controller: _lat,
                  decoration: const InputDecoration(
                    labelText: 'Latitude (optional)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                ),
                TextFormField(
                  controller: _lng,
                  decoration: const InputDecoration(
                    labelText: 'Longitude (optional)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                ),
              ],
              if (_type == PreBookedReservationType.other)
                TextFormField(
                  key: const Key('prebooked_other_description'),
                  controller: _other,
                  decoration: const InputDecoration(labelText: 'Description'),
                  validator: _required,
                ),
              if (_type == PreBookedReservationType.accommodation) ...[
                TextFormField(
                  key: const Key('prebooked_check_in_date'),
                  controller: _checkIn,
                  decoration: const InputDecoration(
                    labelText: 'Check-in date (YYYY-MM-DD)',
                  ),
                  validator: _required,
                ),
                TextFormField(
                  key: const Key('prebooked_check_out_date'),
                  controller: _checkOut,
                  decoration: const InputDecoration(
                    labelText: 'Check-out date (YYYY-MM-DD)',
                  ),
                  validator: _required,
                ),
                TextFormField(
                  controller: _checkInTime,
                  decoration: const InputDecoration(
                    labelText: 'Check-in time (optional, HH:mm)',
                  ),
                ),
                TextFormField(
                  controller: _checkOutTime,
                  decoration: const InputDecoration(
                    labelText: 'Check-out time (optional, HH:mm)',
                  ),
                ),
              ] else ...[
                TextFormField(
                  key: const Key('prebooked_start_date'),
                  controller: _startDate,
                  decoration: const InputDecoration(
                    labelText: 'Date (YYYY-MM-DD)',
                  ),
                  validator: _required,
                ),
                TextFormField(
                  key: const Key('prebooked_start_time'),
                  controller: _startTime,
                  decoration: const InputDecoration(
                    labelText: 'Start time (HH:mm)',
                  ),
                  validator: _required,
                ),
                DropdownButtonFormField<AppointmentTimeInputKind>(
                  key: const Key('prebooked_time_kind'),
                  initialValue: _timeKind,
                  decoration: const InputDecoration(
                    labelText: 'End/duration information',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: AppointmentTimeInputKind.startOnly,
                      child: Text('Start only'),
                    ),
                    DropdownMenuItem(
                      value: AppointmentTimeInputKind.endTime,
                      child: Text('End time supplied'),
                    ),
                    DropdownMenuItem(
                      value: AppointmentTimeInputKind.duration,
                      child: Text('Duration supplied'),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => _timeKind = value ?? _timeKind),
                ),
                if (_timeKind == AppointmentTimeInputKind.endTime) ...[
                  TextFormField(
                    key: const Key('prebooked_end_date'),
                    controller: _endDate,
                    decoration: const InputDecoration(
                      labelText: 'End date (YYYY-MM-DD)',
                    ),
                    validator: _required,
                  ),
                  TextFormField(
                    key: const Key('prebooked_end_time'),
                    controller: _endTime,
                    decoration: const InputDecoration(
                      labelText: 'End time (HH:mm)',
                    ),
                    validator: _required,
                  ),
                ],
                if (_timeKind == AppointmentTimeInputKind.duration)
                  TextFormField(
                    key: const Key('prebooked_duration'),
                    controller: _duration,
                    decoration: const InputDecoration(
                      labelText: 'Duration (whole minutes)',
                    ),
                    keyboardType: TextInputType.number,
                    validator: _required,
                  ),
              ],
              TextFormField(
                key: const Key('prebooked_notes'),
                controller: _notes,
                decoration: const InputDecoration(
                  labelText: 'Tourist notes (optional)',
                ),
                maxLines: 2,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    key: const Key('prebooked_validation_error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'No payment details or booking confirmation codes are collected. The app has no public tourist-facing establishment directory; you can select a directory destination or enter an off-directory establishment name.',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('save_prebooked_reservation'),
        onPressed: _save,
        child: const Text('Save arrangement'),
      ),
    ],
  );
}
