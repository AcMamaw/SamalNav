import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/tour_navigation.dart';
import 'package:samal_nav/services/routing_service.dart';
import 'package:samal_nav/services/samal_coastline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(SamalCoastline.load);

  const mainland = LatLng(7.073, 125.612);
  const island = LatLng(7.085, 125.73);
  const first = (point: LatLng(7.10236, 125.66361), name: 'Paradise Island');
  const second = (point: LatLng(7.1763612, 125.6930940), name: 'Cavanico');

  TourNavigation makeTour() => TourNavigation(
    startDate: DateTime(2026, 12, 7),
    days: [
      TourDay(1, [first]),
      TourDay(2, [second]),
    ],
  );

  test('outside Samal, GPS must reach each side of the ferry crossing', () {
    final tour = makeTour();
    final now = DateTime.utc(2026, 12, 7, 1);
    tour.update(now: now, position: mainland, accuracy: 12);
    expect(tour.stage, TourStage.toWharf);
    final crossing = tour.crossing!;
    expect(tour.target!.point, crossing.davaoWharf);

    tour.update(now: now, position: crossing.davaoWharf, accuracy: 150);
    expect(tour.stage, TourStage.toWharf);
    tour.update(now: now, position: crossing.davaoWharf, accuracy: 12);
    expect(tour.stage, TourStage.ferry);
    expect(tour.target!.point, crossing.samalPier);
    tour.update(now: now, position: mainland, accuracy: 12);
    expect(tour.stage, TourStage.ferry);
    tour.update(now: now, position: crossing.samalPier, accuracy: 12);
    expect(tour.stage, TourStage.destinations);
    expect(tour.target, first);
    expect(tour.stageOrigin, crossing.samalPier);
  });

  test(
    'a completed day stays pending until midnight in Samal, even after restoring',
    () {
      final tour = makeTour();
      final beforeMidnight = DateTime.utc(2026, 12, 7, 15, 59, 59);
      tour.update(now: beforeMidnight, position: island, accuracy: 10);
      expect(tour.stage, TourStage.destinations);
      tour.update(now: beforeMidnight, position: first.point, accuracy: 10);
      expect(tour.stage, TourStage.waitingForDay);
      expect(tour.target, isNull);

      final restored = TourNavigation.fromJson(
        jsonDecode(jsonEncode(tour.toJson())) as Map<String, dynamic>,
      );
      restored.update(now: beforeMidnight, position: island, accuracy: 10);
      expect(restored.stage, TourStage.waitingForDay);
      restored.update(
        now: DateTime.utc(2026, 12, 7, 16),
        position: island,
        accuracy: 10,
      );
      expect(restored.day.number, 2);
      expect(restored.stage, TourStage.destinations);
      expect(restored.target, second);
    },
  );

  test('coastline separates the mainland and water from island GPS', () {
    expect(PortLocations.isOnSamal(mainland), isFalse);
    expect(PortLocations.isOnSamal(const LatLng(7.128, 125.669)), isFalse);
    expect(PortLocations.isOnSamal(island), isTrue);
    expect(PortLocations.isOnTalicud(const LatLng(6.92, 125.70)), isTrue);
  });

  test(
    'legacy Paradise Island coordinates are corrected for map and planner',
    () {
      final resort = DestinationRecord.fromJson({
        'id': 'resort',
        'name': 'Paradise Island',
        'lat': 7.1147,
        'lng': 125.6585,
      });
      expect(LatLng(resort.lat, resort.lng), first.point);
      expect(PortLocations.isRoutableDestination(first.point), isTrue);
      expect(PortLocations.isRoutableDestination(second.point), isTrue);
    },
  );
}
