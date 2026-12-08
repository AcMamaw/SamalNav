import '../models/itinerary_draft.dart';
import 'cars_travel_assessment.dart';

enum CarsTimeDurationUnit { minutes, hours }

enum CarsTimeEvidenceAvailability { available, unavailable, invalid, stale }

enum CarsTimeEvidenceQualification { verified, unverified }

extension CarsTimeDurationUnitConversion on CarsTimeDurationUnit {
  double toMinutes(double value) => switch (this) {
    CarsTimeDurationUnit.minutes => value,
    CarsTimeDurationUnit.hours => value * 60,
  };
}

/// Exact selected-day time allowance. Each intended day must have its own
/// allocation; unused minutes from another day are never carried forward.
class CarsDailyAvailableTimeEvidence {
  final int dayNumber;
  final DateTime date;
  final double availableDuration;
  final CarsTimeDurationUnit durationUnit;
  final String? sourceReference;
  final DateTime? recordedAt;

  const CarsDailyAvailableTimeEvidence({
    required this.dayNumber,
    required this.date,
    required this.availableDuration,
    required this.durationUnit,
    this.sourceReference,
    this.recordedAt,
  });
}

/// Provider-backed route duration for exactly one selected origin, candidate,
/// mode, and intended visit date. No geometry-based estimate can satisfy this
/// contract unless a caller incorrectly mislabels its provenance.
class CarsCandidateRouteDurationEvidence {
  final String candidateDestinationIdentifier;
  final TravelCoordinate originCoordinates;
  final TravelCoordinate destinationCoordinates;
  final PreferredTravelMode travelMode;
  final double duration;
  final CarsTimeDurationUnit durationUnit;
  final String providerIdentifier;
  final String sourceReference;
  final CarsTimeEvidenceAvailability availability;
  final CarsTimeEvidenceQualification qualification;
  final DateTime retrievedAt;
  final DateTime? validUntil;
  final TravelRouteEstimate? sourceEstimate;

  const CarsCandidateRouteDurationEvidence({
    required this.candidateDestinationIdentifier,
    required this.originCoordinates,
    required this.destinationCoordinates,
    required this.travelMode,
    required this.duration,
    required this.durationUnit,
    required this.providerIdentifier,
    required this.sourceReference,
    required this.availability,
    required this.qualification,
    required this.retrievedAt,
    required this.validUntil,
    this.sourceEstimate,
  });

  /// Copies route provenance from an OSRM/provider result without deciding
  /// whether that provider is academically approved. The caller must supply
  /// the qualification established by its surrounding policy.
  factory CarsCandidateRouteDurationEvidence.fromRouteEstimate(
    TravelRouteEstimate estimate, {
    required CarsTimeEvidenceQualification qualification,
  }) => CarsCandidateRouteDurationEvidence(
    candidateDestinationIdentifier:
        estimate.candidateDestinationIdentifier ?? '',
    originCoordinates:
        estimate.requestedFrom ??
        const TravelCoordinate(double.nan, double.nan),
    destinationCoordinates:
        estimate.requestedTo ?? const TravelCoordinate(double.nan, double.nan),
    travelMode: estimate.mode,
    duration: estimate.durationMinutes,
    durationUnit: CarsTimeDurationUnit.minutes,
    providerIdentifier: estimate.providerIdentifier ?? '',
    sourceReference: estimate.endpoint?.toString() ?? estimate.source,
    availability: CarsTimeEvidenceAvailability.available,
    qualification: qualification,
    retrievedAt: estimate.retrievedAt,
    validUntil: estimate.freshUntil,
    sourceEstimate: estimate,
  );
}

/// Explicitly qualified visit-duration evidence. Destination model defaults
/// are not converted to this type automatically.
class CarsCandidateVisitDurationEvidence {
  final String candidateDestinationIdentifier;
  final double duration;
  final CarsTimeDurationUnit durationUnit;
  final String sourceReference;
  final CarsTimeEvidenceAvailability availability;
  final CarsTimeEvidenceQualification qualification;
  final DateTime evidenceAt;
  final DateTime? retrievedAt;
  final DateTime? validUntil;

  const CarsCandidateVisitDurationEvidence({
    required this.candidateDestinationIdentifier,
    required this.duration,
    required this.durationUnit,
    required this.sourceReference,
    required this.availability,
    required this.qualification,
    required this.evidenceAt,
    required this.retrievedAt,
    required this.validUntil,
  });
}

/// Complete input provenance for assessing one destination against one
/// intended trip day. Trip end is explicit and checked against start plus the
/// declared duration so inconsistent date boundaries cannot be scored.
class CarsAvailableTimeEvidence {
  final String candidateDestinationIdentifier;
  final TripOrigin? selectedOrigin;
  final TravelCoordinate? candidateDestinationCoordinates;
  final PreferredTravelMode? selectedTravelMode;
  final DateTime? tripStartDate;
  final DateTime? tripEndDate;
  final int? tripDurationDays;
  final int? intendedVisitDayNumber;
  final DateTime? intendedVisitDate;
  final List<CarsDailyAvailableTimeEvidence>? dailyAllocations;
  final CarsCandidateRouteDurationEvidence? routeEvidence;
  final CarsCandidateVisitDurationEvidence? visitDurationEvidence;
  final DateTime assessedAt;

  CarsAvailableTimeEvidence({
    required this.candidateDestinationIdentifier,
    required this.selectedOrigin,
    required this.candidateDestinationCoordinates,
    required this.selectedTravelMode,
    required this.tripStartDate,
    required this.tripEndDate,
    required this.tripDurationDays,
    required this.intendedVisitDayNumber,
    required this.intendedVisitDate,
    required List<CarsDailyAvailableTimeEvidence>? dailyAllocations,
    required this.routeEvidence,
    required this.visitDurationEvidence,
    required this.assessedAt,
  }) : dailyAllocations = dailyAllocations == null
           ? null
           : List.unmodifiable(dailyAllocations);
}
