import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/public_establishment_record.dart';

enum EstablishmentQualificationStatus { eligible, ineligible, unknown }

class EstablishmentQualificationDecision {
  final EstablishmentQualificationStatus status;
  final String reason;

  const EstablishmentQualificationDecision(this.status, this.reason);
}

/// Owner-approved accreditation/publication semantics must be supplied here.
/// The interface keeps listing policy separate from the public data projection.
abstract interface class EstablishmentQualificationPolicy {
  EstablishmentQualificationDecision qualify(PublicEstablishmentRecord record);
}

/// Safe default until accreditation and publication fields/rules are verified.
class FailClosedEstablishmentQualificationPolicy
    implements EstablishmentQualificationPolicy {
  const FailClosedEstablishmentQualificationPolicy();

  @override
  EstablishmentQualificationDecision qualify(
    PublicEstablishmentRecord record,
  ) => const EstablishmentQualificationDecision(
    EstablishmentQualificationStatus.unknown,
    'Accreditation and publication eligibility are not established.',
  );
}

class EstablishmentDirectorySnapshot {
  final List<PublicEstablishmentRecord> establishments;
  final int unresolvedEligibilityCount;
  final DateTime retrievedAt;

  EstablishmentDirectorySnapshot({
    required Iterable<PublicEstablishmentRecord> establishments,
    required this.unresolvedEligibilityCount,
    required this.retrievedAt,
  }) : establishments = List.unmodifiable(establishments);
}

enum EstablishmentDirectoryFailureKind {
  unavailable,
  authentication,
  authorization,
  invalidResponse,
}

class EstablishmentDirectoryException implements Exception {
  final EstablishmentDirectoryFailureKind kind;
  final String message;

  const EstablishmentDirectoryException(this.kind, this.message);

  @override
  String toString() => message;

  static EstablishmentDirectoryException from(Object error) {
    if (error is AuthException) {
      return const EstablishmentDirectoryException(
        EstablishmentDirectoryFailureKind.authentication,
        'Sign in is required to access the establishment directory.',
      );
    }
    if (error is PostgrestException && error.code == '42501') {
      return EstablishmentDirectoryException(
        EstablishmentDirectoryFailureKind.authorization,
        'The establishment directory is not available to this account.',
      );
    }
    if (error is FormatException) {
      return EstablishmentDirectoryException(
        EstablishmentDirectoryFailureKind.invalidResponse,
        'The establishment directory returned invalid public data: $error',
      );
    }
    return EstablishmentDirectoryException(
      EstablishmentDirectoryFailureKind.unavailable,
      'The establishment directory is unavailable: $error',
    );
  }
}

abstract interface class EstablishmentDirectoryRepository {
  Future<EstablishmentDirectorySnapshot> listEligible({
    String? search,
    String? category,
  });

  Future<PublicEstablishmentRecord?> getEligibleById(String id);
}

EstablishmentQualificationDecision _qualify(
  PublicEstablishmentRecord record,
  EstablishmentQualificationPolicy policy,
) {
  final negative =
      record.publicationState == EstablishmentListingState.unpublished ||
      record.accreditationState ==
          EstablishmentAccreditationState.notAccredited ||
      record.verificationState == EstablishmentVerificationState.unverified ||
      record.activityState == EstablishmentActivityState.inactive ||
      (record.associatedDestinationId != null &&
          (record.associatedDestinationActivityState ==
                  EstablishmentActivityState.inactive ||
              record.associatedDestinationVerificationState ==
                  EstablishmentVerificationState.unverified));
  if (negative) {
    return const EstablishmentQualificationDecision(
      EstablishmentQualificationStatus.ineligible,
      'A required publication, accreditation, verification, or active state is negative.',
    );
  }

  final requiredStatesKnown =
      record.publicationState == EstablishmentListingState.published &&
      record.accreditationState == EstablishmentAccreditationState.accredited &&
      record.verificationState == EstablishmentVerificationState.verified &&
      record.activityState == EstablishmentActivityState.active;
  if (!requiredStatesKnown) {
    return const EstablishmentQualificationDecision(
      EstablishmentQualificationStatus.unknown,
      'Publication, accreditation, verification, or active state is unknown.',
    );
  }
  return policy.qualify(record);
}

/// Never substitutes synthetic directory entries when production wiring is
/// absent. Tests and local demos must inject an explicit in-memory repository.
class UnconfiguredEstablishmentDirectoryRepository
    implements EstablishmentDirectoryRepository {
  const UnconfiguredEstablishmentDirectoryRepository();

  @override
  Future<PublicEstablishmentRecord?> getEligibleById(String id) => Future.error(
    const EstablishmentDirectoryException(
      EstablishmentDirectoryFailureKind.unavailable,
      'No verified establishment directory source is configured.',
    ),
  );

  @override
  Future<EstablishmentDirectorySnapshot> listEligible({
    String? search,
    String? category,
  }) => Future.error(
    const EstablishmentDirectoryException(
      EstablishmentDirectoryFailureKind.unavailable,
      'No verified establishment directory source is configured.',
    ),
  );
}

/// Synthetic repository for isolated tests and local development only.
class InMemoryEstablishmentDirectoryRepository
    implements EstablishmentDirectoryRepository {
  final List<PublicEstablishmentRecord> records;
  final EstablishmentQualificationPolicy qualificationPolicy;
  final DateTime Function() clock;

  InMemoryEstablishmentDirectoryRepository({
    required Iterable<PublicEstablishmentRecord> records,
    this.qualificationPolicy =
        const FailClosedEstablishmentQualificationPolicy(),
    DateTime Function()? clock,
  }) : records = List.unmodifiable(records),
       clock = clock ?? DateTime.now;

  @override
  Future<EstablishmentDirectorySnapshot> listEligible({
    String? search,
    String? category,
  }) async {
    final eligible = <PublicEstablishmentRecord>[];
    var unresolved = 0;
    for (final record in records) {
      final decision = _qualify(record, qualificationPolicy);
      if (decision.status == EstablishmentQualificationStatus.unknown) {
        unresolved++;
        continue;
      }
      if (decision.status != EstablishmentQualificationStatus.eligible) {
        continue;
      }
      if (search != null &&
          !record.name.toLowerCase().contains(search.trim().toLowerCase())) {
        continue;
      }
      if (category != null &&
          category.trim().isNotEmpty &&
          record.category?.toLowerCase() != category.trim().toLowerCase()) {
        continue;
      }
      eligible.add(record);
    }
    eligible.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return EstablishmentDirectorySnapshot(
      establishments: eligible,
      unresolvedEligibilityCount: unresolved,
      retrievedAt: clock().toUtc(),
    );
  }

  @override
  Future<PublicEstablishmentRecord?> getEligibleById(String id) async {
    final snapshot = await listEligible();
    for (final item in snapshot.establishments) {
      if (item.id == id) return item;
    }
    return null;
  }
}

/// Concrete, injectable Supabase reader. Its projection is intentionally
/// limited to fields present in the checked-in schema evidence. That evidence
/// does not establish accreditation/publication, so the default policy admits
/// no rows. Do not wire this repository into production until schema/RLS and
/// eligibility policy are separately verified.
class SupabaseEstablishmentDirectoryRepository
    implements EstablishmentDirectoryRepository {
  static const publicProjection =
      'id,name,description,address,lat,lng,category,category_id,is_verified';

  final SupabaseClient client;
  final EstablishmentQualificationPolicy qualificationPolicy;
  final DateTime Function() clock;
  final int pageSize;

  const SupabaseEstablishmentDirectoryRepository({
    required this.client,
    this.qualificationPolicy =
        const FailClosedEstablishmentQualificationPolicy(),
    this.pageSize = 200,
    this.clock = DateTime.now,
  }) : assert(pageSize > 0);

  @override
  Future<EstablishmentDirectorySnapshot> listEligible({
    String? search,
    String? category,
  }) async {
    final retrievedAt = clock().toUtc();
    final eligible = <PublicEstablishmentRecord>[];
    var unresolved = 0;
    var offset = 0;
    try {
      while (true) {
        final rows = await client
            .from('public_establishments')
            .select(publicProjection)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        for (final row in rows) {
          final record = _decode(row, retrievedAt);
          final decision = _qualify(record, qualificationPolicy);
          if (decision.status == EstablishmentQualificationStatus.unknown) {
            unresolved++;
            continue;
          }
          if (decision.status != EstablishmentQualificationStatus.eligible) {
            continue;
          }
          if (search != null &&
              !record.name.toLowerCase().contains(
                search.trim().toLowerCase(),
              )) {
            continue;
          }
          if (category != null &&
              category.trim().isNotEmpty &&
              record.category?.toLowerCase() != category.trim().toLowerCase()) {
            continue;
          }
          eligible.add(record);
        }
        if (rows.length < pageSize) break;
        offset += pageSize;
      }
      return EstablishmentDirectorySnapshot(
        establishments: eligible,
        unresolvedEligibilityCount: unresolved,
        retrievedAt: retrievedAt,
      );
    } on EstablishmentDirectoryException {
      rethrow;
    } on Object catch (error) {
      throw EstablishmentDirectoryException.from(error);
    }
  }

  @override
  Future<PublicEstablishmentRecord?> getEligibleById(String id) async {
    try {
      final row = await client
          .from('public_establishments')
          .select(publicProjection)
          .eq('id', id)
          .maybeSingle();
      if (row == null) return null;
      final record = _decode(row, clock().toUtc());
      return _qualify(record, qualificationPolicy).status ==
              EstablishmentQualificationStatus.eligible
          ? record
          : null;
    } on EstablishmentDirectoryException {
      rethrow;
    } on Object catch (error) {
      throw EstablishmentDirectoryException.from(error);
    }
  }

  PublicEstablishmentRecord _decode(Map<String, dynamic> row, DateTime at) {
    try {
      final id = row['id'];
      final name = row['name'];
      if (id is! String || name is! String) {
        throw const FormatException('Public establishment ID/name is missing.');
      }
      final latitude = _number(row['lat']);
      final longitude = _number(row['lng']);
      return PublicEstablishmentRecord(
        id: id,
        name: name,
        description: _string(row['description']),
        category: _string(row['category']),
        address: _string(row['address']),
        latitude: latitude,
        longitude: longitude,
        // `contact_phone` is not marked as public in the local schema
        // evidence, so it is not selected or exposed from this source.
        publicPhone: null,
        // The checked-in schema does not expose publication/accreditation
        // evidence. Do not infer either state from verification.
        publicationState: _publication(row['publication_status']),
        accreditationState: _accreditation(row['accreditation_status']),
        verificationState: _verification(row['is_verified']),
        activityState: _activity(row['is_active'] ?? row['status']),
        source: PublicEstablishmentSource.supabaseProjection,
        retrievedAt: at,
      );
    } on Object catch (error) {
      throw EstablishmentDirectoryException(
        EstablishmentDirectoryFailureKind.invalidResponse,
        'Invalid public establishment projection: $error',
      );
    }
  }

  static String? _string(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static double? _number(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;

  static EstablishmentListingState _publication(Object? value) =>
      switch (value) {
        'published' => EstablishmentListingState.published,
        'unpublished' => EstablishmentListingState.unpublished,
        _ => EstablishmentListingState.unknown,
      };

  static EstablishmentAccreditationState _accreditation(Object? value) =>
      switch (value) {
        'accredited' => EstablishmentAccreditationState.accredited,
        'not_accredited' => EstablishmentAccreditationState.notAccredited,
        _ => EstablishmentAccreditationState.unknown,
      };

  static EstablishmentVerificationState _verification(Object? value) =>
      switch (value) {
        true || 'verified' => EstablishmentVerificationState.verified,
        false || 'unverified' => EstablishmentVerificationState.unverified,
        _ => EstablishmentVerificationState.unknown,
      };

  static EstablishmentActivityState _activity(Object? value) => switch (value) {
    true || 'active' => EstablishmentActivityState.active,
    false || 'inactive' => EstablishmentActivityState.inactive,
    _ => EstablishmentActivityState.unknown,
  };
}
