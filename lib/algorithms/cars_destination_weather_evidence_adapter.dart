import '../models/destination_record.dart';
import '../services/open_weather_map_service.dart';

/// Destination-bound forecast evidence. The destination identity and visit
/// instant remain attached until the assessment assembler verifies them.
class CarsDestinationWeatherEvidence {
  final String destinationIdentifier;
  final double destinationLatitude;
  final double destinationLongitude;
  final DateTime intendedVisitAt;
  final WeatherForecastResult forecast;

  const CarsDestinationWeatherEvidence({
    required this.destinationIdentifier,
    required this.destinationLatitude,
    required this.destinationLongitude,
    required this.intendedVisitAt,
    required this.forecast,
  });

  bool matches(DestinationRecord destination) =>
      destinationIdentifier == destination.id &&
      destinationLatitude == destination.lat &&
      destinationLongitude == destination.lng &&
      forecast.requestedLocation.latitude == destinationLatitude &&
      forecast.requestedLocation.longitude == destinationLongitude;
}

/// Requests forecast coverage for one database destination and one intended
/// visit date. The adapter contains no API key, default endpoint override,
/// scoring threshold, activity requirement, or weather classification.
class CarsDestinationWeatherEvidenceAdapter {
  final OpenWeatherMapService service;

  const CarsDestinationWeatherEvidenceAdapter({required this.service});

  Future<CarsDestinationWeatherEvidence> fetchForVisit({
    required DestinationRecord destination,
    required DateTime intendedVisitAt,
  }) async {
    if (destination.id.trim().isEmpty ||
        destination.source != DestinationRecordSource.database ||
        !destination.hasUsableCoordinates ||
        !destination.lat.isFinite ||
        !destination.lng.isFinite ||
        destination.lat < -90 ||
        destination.lat > 90 ||
        destination.lng < -180 ||
        destination.lng > 180) {
      throw ArgumentError.value(
        destination,
        'destination',
        'A database destination with valid coordinates is required.',
      );
    }

    final location = WeatherLocation.fromDestination(destination);
    // Trip schedules use Asia/Manila calendar semantics regardless of the
    // device's local timezone.
    final manilaVisit = intendedVisitAt.toUtc().add(const Duration(hours: 8));
    final visitDate = DateTime.utc(
      manilaVisit.year,
      manilaVisit.month,
      manilaVisit.day,
    );
    final forecast = await service.forecast(
      location: location,
      startDate: visitDate,
      endDate: visitDate,
    );
    return CarsDestinationWeatherEvidence(
      destinationIdentifier: destination.id,
      destinationLatitude: destination.lat,
      destinationLongitude: destination.lng,
      intendedVisitAt: intendedVisitAt,
      forecast: forecast,
    );
  }
}
