import 'package:latlong2/latlong.dart';

import '../services/routing_service.dart';

typedef TourStop = ({LatLng point, String name});

class TourDay {
  TourDay(this.number, Iterable<TourStop> stops)
    : stops = List.unmodifiable(stops);

  final int number;
  final List<TourStop> stops;
}

enum TourStage {
  waitingForDay,
  waitingForGps,
  toWharf,
  ferry,
  destinations,
  finished,
}

class TourNavigation {
  TourNavigation({required DateTime startDate, required Iterable<TourDay> days})
    : _dayOne = DateTime.utc(startDate.year, startDate.month, startDate.day),
      days = List.unmodifiable(days);

  static const samalOffset = Duration(hours: 8);
  final DateTime _dayOne;
  final List<TourDay> days;
  int _dayIndex = 0;
  int stopIndex = 0;
  TourStage stage = TourStage.waitingForDay;
  FerryCrossing? crossing;
  bool wharfSelectedByRoad = false;
  LatLng? stageOrigin;

  TourDay get day => days[_dayIndex];
  int get futureDays => days.length - _dayIndex - 1;
  DateTime get dayDate => _dayOne.add(Duration(days: day.number - 1));
  TourStop? get target => switch (stage) {
    TourStage.toWharf => (
      point: crossing!.davaoWharf,
      name: crossing!.davaoWharfName,
    ),
    TourStage.ferry => (
      point: crossing!.samalPier,
      name: crossing!.samalPierName,
    ),
    TourStage.destinations => day.stops[stopIndex],
    _ => null,
  };

  static DateTime samalDate(DateTime instant) {
    final clock = instant.toUtc().add(samalOffset);
    return DateTime.utc(clock.year, clock.month, clock.day);
  }

  Map<String, Object?> toJson() => {
    'startDate': _dayOne.toIso8601String(),
    'days': [
      for (final day in days)
        {
          'number': day.number,
          'stops': [
            for (final stop in day.stops)
              {'point': _encodePoint(stop.point), 'name': stop.name},
          ],
        },
    ],
    'dayIndex': _dayIndex,
    'stopIndex': stopIndex,
    'stage': stage.name,
    'crossing': crossing == null
        ? null
        : PortLocations.channelCrossings.indexOf(crossing!),
    'selectedWharf': wharfSelectedByRoad,
    'origin': stageOrigin == null ? null : _encodePoint(stageOrigin!),
  };

  factory TourNavigation.fromJson(Map<String, dynamic> json) {
    final result = TourNavigation(
      startDate: DateTime.parse(json['startDate'] as String),
      days: (json['days'] as List).map(
        (day) => TourDay(
          day['number'] as int,
          (day['stops'] as List).map<TourStop>(
            (stop) => (
              point: _decodePoint(stop['point']),
              name: stop['name'] as String,
            ),
          ),
        ),
      ),
    );
    result._dayIndex = json['dayIndex'] as int;
    result.stopIndex = json['stopIndex'] as int;
    result.stage = TourStage.values.byName(json['stage'] as String);
    final crossingIndex = json['crossing'] as int?;
    if (crossingIndex != null) {
      result.crossing = PortLocations.channelCrossings[crossingIndex];
    }
    result.wharfSelectedByRoad = json['selectedWharf'] as bool;
    if (json['origin'] != null) {
      result.stageOrigin = _decodePoint(json['origin']);
    }
    // Validate the stored indices and phase before restoring it to the map.
    result.day;
    result.target;
    return result;
  }

  static List<double> _encodePoint(LatLng point) => [
    point.latitude,
    point.longitude,
  ];

  static LatLng _decodePoint(dynamic raw) {
    final point = raw as List;
    return LatLng((point[0] as num).toDouble(), (point[1] as num).toDouble());
  }

  void selectWharf(FerryCrossing value) {
    crossing = value;
    wharfSelectedByRoad = true;
  }

  /// Returns true whenever the visible day, phase, or target changes.
  bool update({required DateTime now, LatLng? position, double? accuracy}) {
    final before = (_dayIndex, stage, stopIndex);
    final today = samalDate(now);
    while (futureDays > 0 &&
        !today.isBefore(
          _dayOne.add(Duration(days: days[_dayIndex + 1].number - 1)),
        )) {
      _dayIndex++;
      stopIndex = 0;
      if (stage != TourStage.toWharf && stage != TourStage.ferry) {
        stage = TourStage.waitingForDay;
      }
    }

    final trustedPosition =
        position != null &&
            accuracy != null &&
            accuracy.isFinite &&
            accuracy >= 0 &&
            accuracy <= 100
        ? position
        : null;
    if (stage == TourStage.waitingForDay && !today.isBefore(dayDate)) {
      stage = TourStage.waitingForGps;
    }
    if (stage == TourStage.waitingForGps && trustedPosition != null) {
      stageOrigin = trustedPosition;
      if (PortLocations.isOnSamal(trustedPosition)) {
        stage = TourStage.destinations;
      } else {
        crossing = PortLocations.getNearestChannelCrossing(
          origin: trustedPosition,
        );
        wharfSelectedByRoad = false;
        stage = TourStage.toWharf;
      }
    }

    final next = target;
    if (trustedPosition != null && next != null) {
      final meters = const Distance().as(
        LengthUnit.Meter,
        trustedPosition,
        next.point,
      );
      final radius = stage == TourStage.destinations ? 80 : 120;
      if (meters + accuracy! / 2 <= radius) {
        switch (stage) {
          case TourStage.toWharf:
            stage = TourStage.ferry;
          case TourStage.ferry:
            stageOrigin = crossing!.samalPier;
            stage = TourStage.destinations;
          case TourStage.destinations:
            stopIndex++;
            if (stopIndex == day.stops.length) {
              if (futureDays == 0) {
                stage = TourStage.finished;
              } else {
                _dayIndex++;
                stopIndex = 0;
                stage = TourStage.waitingForDay;
              }
            }
          case TourStage.waitingForDay:
          case TourStage.waitingForGps:
          case TourStage.finished:
            break;
        }
      }
    }
    return before != (_dayIndex, stage, stopIndex);
  }
}
