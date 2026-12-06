import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samal_nav/algorithms/cars_destination_weather_evidence_adapter.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

DestinationRecord _destination({
  DestinationRecordSource source = DestinationRecordSource.database,
  bool hasUsableCoordinates = true,
}) => DestinationRecord(
  id: 'destination-1',
  name: 'Synthetic destination',
  location: 'Synthetic location',
  lat: 7.1,
  lng: 125.7,
  category: 'Synthetic',
  rating: null,
  status: 'active',
  isVerified: true,
  source: source,
  hasUsableCoordinates: hasUsableCoordinates,
);

Map<String, Object?> _forecastResponse(DateTime forecastAt) => {
  'cod': '200',
  'city': {
    'coord': {'lat': 7.1, 'lon': 125.7},
    'timezone': 0,
    'name': 'Synthetic provider place',
    'country': 'PH',
  },
  'list': [
    {
      'dt': forecastAt.millisecondsSinceEpoch ~/ 1000,
      'main': {'temp': 28.0},
      'weather': [
        {'id': 800, 'main': 'Clear', 'description': 'clear'},
      ],
      'wind': {'speed': 1.0},
      'clouds': {'all': 0},
    },
  ],
};

void main() {
  final now = DateTime.utc(2026, 12, 1, 0);
  final intendedVisitAt = DateTime(2026, 12, 1, 10);

  test('requests destination coordinates and intended visit date', () async {
    Uri? requestedUri;
    final service = OpenWeatherMapService(
      apiKey: 'synthetic-test-key',
      clock: () => now,
      client: MockClient((request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode(_forecastResponse(now.add(const Duration(hours: 3)))),
          200,
        );
      }),
    );
    addTearDown(service.close);
    const destination = DestinationRecord(
      id: 'destination-1',
      name: 'Synthetic destination',
      location: 'Synthetic location',
      lat: 7.1,
      lng: 125.7,
      category: 'Synthetic',
      rating: null,
      status: 'active',
      isVerified: true,
      source: DestinationRecordSource.database,
      hasUsableCoordinates: true,
    );

    final evidence = await CarsDestinationWeatherEvidenceAdapter(
      service: service,
    ).fetchForVisit(destination: destination, intendedVisitAt: intendedVisitAt);

    expect(requestedUri!.queryParameters['lat'], '7.1');
    expect(requestedUri!.queryParameters['lon'], '125.7');
    expect(evidence.destinationIdentifier, destination.id);
    expect(evidence.intendedVisitAt, intendedVisitAt);
    expect(evidence.matches(destination), isTrue);
    expect(evidence.forecast.coverage, WeatherForecastCoverage.available);
    expect(evidence.forecast.requestedStartDate, DateTime.utc(2026, 12, 1));
    expect(evidence.forecast.requestedEndDate, DateTime.utc(2026, 12, 1));
  });

  test(
    'fallback or coordinate-less destinations are rejected before request',
    () async {
      var requests = 0;
      final service = OpenWeatherMapService(
        apiKey: 'synthetic-test-key',
        clock: () => now,
        client: MockClient((_) async {
          requests++;
          return http.Response(
            jsonEncode(_forecastResponse(now.add(const Duration(hours: 3)))),
            200,
          );
        }),
      );
      addTearDown(service.close);
      await expectLater(
        CarsDestinationWeatherEvidenceAdapter(service: service).fetchForVisit(
          destination: _destination(source: DestinationRecordSource.fallback),
          intendedVisitAt: intendedVisitAt,
        ),
        throwsArgumentError,
      );
      await expectLater(
        CarsDestinationWeatherEvidenceAdapter(service: service).fetchForVisit(
          destination: _destination(hasUsableCoordinates: false),
          intendedVisitAt: intendedVisitAt,
        ),
        throwsArgumentError,
      );
      expect(requests, 0);
    },
  );
}
