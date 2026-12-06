import 'dart:math';

import 'itinerary_draft.dart';

enum TourismCircuitPublicationState { unpublished, published, archived }

/// A published circuit is a geographic destination grouping. Its stored order
/// is for catalogue presentation only and is not a required visit sequence.
class TourismCircuit {
  final String id;
  final String name;
  final String description;
  final List<String> destinationIds;
  final TourismCircuitPublicationState publicationState;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? createdBy;
  final String? updatedBy;

  TourismCircuit({
    required this.id,
    required this.name,
    required this.description,
    required List<String> destinationIds,
    required this.publicationState,
    required this.createdAt,
    required this.updatedAt,
    this.createdBy,
    this.updatedBy,
  }) : destinationIds = List.unmodifiable(destinationIds);

  bool get isPublished =>
      publicationState == TourismCircuitPublicationState.published;

  List<String> validate({Set<String>? validDestinationIds}) {
    final errors = <String>[];
    if (!isUuid(id)) errors.add('Circuit identifier must be a UUID.');
    if (name.trim().isEmpty) errors.add('Circuit name is required.');
    if (description.trim().isEmpty) {
      errors.add('Circuit description is required.');
    }
    if (destinationIds.isEmpty) {
      errors.add('A circuit must include at least one destination.');
    }
    final seen = <String>{};
    for (final destinationId in destinationIds) {
      if (!isUuid(destinationId)) {
        errors.add('Destination references must use database UUIDs.');
      }
      if (!seen.add(destinationId)) {
        errors.add(
          'Circuit contains duplicate destination UUID $destinationId.',
        );
      }
      if (validDestinationIds != null &&
          !validDestinationIds.contains(destinationId)) {
        errors.add('Destination $destinationId is not in the directory.');
      }
    }
    if (updatedAt.isBefore(createdAt)) {
      errors.add('Circuit modification time cannot precede creation time.');
    }
    return List.unmodifiable(errors);
  }

  List<String> validateForTouristSelection({Set<String>? validDestinationIds}) {
    final errors = [...validate(validDestinationIds: validDestinationIds)];
    if (!isPublished) errors.add('Circuit is not currently published.');
    return List.unmodifiable(errors);
  }

  TourismCircuit copyWith({
    String? name,
    String? description,
    List<String>? destinationIds,
    TourismCircuitPublicationState? publicationState,
    DateTime? updatedAt,
    String? updatedBy,
  }) => TourismCircuit(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    destinationIds: destinationIds ?? this.destinationIds,
    publicationState: publicationState ?? this.publicationState,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    createdBy: createdBy,
    updatedBy: updatedBy ?? this.updatedBy,
  );

  factory TourismCircuit.newDraft({
    required String name,
    required String description,
    required List<String> destinationIds,
    String? createdBy,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    return TourismCircuit(
      id: _uuid(),
      name: name,
      description: description,
      destinationIds: destinationIds,
      publicationState: TourismCircuitPublicationState.unpublished,
      createdAt: timestamp,
      updatedAt: timestamp,
      createdBy: createdBy,
      updatedBy: createdBy,
    );
  }

  factory TourismCircuit.fromJson(Map<String, dynamic> json) => TourismCircuit(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String,
    destinationIds: (json['destination_ids'] as List).cast<String>(),
    publicationState: TourismCircuitPublicationState.values.byName(
      json['publication_state'] as String,
    ),
    createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    createdBy: json['created_by'] as String?,
    updatedBy: json['updated_by'] as String?,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'destination_ids': destinationIds,
    'publication_state': publicationState.name,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'created_by': createdBy,
    'updated_by': updatedBy,
  };
}

String _uuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final value = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
      '${value.substring(12, 16)}-${value.substring(16, 20)}-${value.substring(20)}';
}
