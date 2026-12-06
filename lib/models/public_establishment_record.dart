/// Publicly displayable establishment data. This type intentionally has no
/// owner account ID, private notes, accreditation documents, or booking data.
enum EstablishmentListingState { published, unpublished, unknown }

enum EstablishmentAccreditationState { accredited, notAccredited, unknown }

enum EstablishmentVerificationState { verified, unverified, unknown }

enum EstablishmentActivityState { active, inactive, unknown }

enum PublicEstablishmentSource { supabaseProjection, syntheticFixture }

class PublicEstablishmentRecord {
  final String id;
  final String name;
  final String? description;
  final String? category;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? publicPhone;
  final List<String> imageUrls;
  final String? associatedDestinationId;

  /// Separate qualification facts. `unknown` is never treated as approval.
  final EstablishmentListingState publicationState;
  final EstablishmentAccreditationState accreditationState;
  final EstablishmentVerificationState verificationState;
  final EstablishmentActivityState activityState;
  final EstablishmentActivityState associatedDestinationActivityState;
  final EstablishmentVerificationState associatedDestinationVerificationState;

  final PublicEstablishmentSource source;
  final DateTime retrievedAt;

  PublicEstablishmentRecord({
    required this.id,
    required this.name,
    this.description,
    this.category,
    this.address,
    this.latitude,
    this.longitude,
    this.publicPhone,
    Iterable<String> imageUrls = const [],
    this.associatedDestinationId,
    this.publicationState = EstablishmentListingState.unknown,
    this.accreditationState = EstablishmentAccreditationState.unknown,
    this.verificationState = EstablishmentVerificationState.unknown,
    this.activityState = EstablishmentActivityState.unknown,
    this.associatedDestinationActivityState =
        EstablishmentActivityState.unknown,
    this.associatedDestinationVerificationState =
        EstablishmentVerificationState.unknown,
    required this.source,
    required this.retrievedAt,
  }) : imageUrls = List.unmodifiable(imageUrls) {
    if (id.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Public establishment ID and name are required.');
    }
    if ((latitude == null) != (longitude == null)) {
      throw ArgumentError('Public coordinates must be supplied as a pair.');
    }
    if (latitude != null &&
        (!latitude!.isFinite ||
            latitude! < -90 ||
            latitude! > 90 ||
            !longitude!.isFinite ||
            longitude! < -180 ||
            longitude! > 180)) {
      throw ArgumentError('Public establishment coordinates are invalid.');
    }
  }

  String get publicLocation => address?.trim().isNotEmpty == true
      ? address!.trim()
      : 'Public location unavailable';
}
