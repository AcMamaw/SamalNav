import 'package:latlong2/latlong.dart';

/// Known corrections for legacy Samal rows, shared by the map and planner.
/// Points are mapped resort features (or their mapped parking entrance).
const _paradiseIsland = LatLng(7.10236, 125.66361);
const _cavanico = LatLng(7.1763612, 125.6930940);
const _chemas = LatLng(7.0947243, 125.6649990);
const _blueWaters = LatLng(7.0958940, 125.6644156);

const _mappedPins = <String, LatLng>{
  // OSM relations 14960755 and 14964367; Canibad Cove node 5180990022.
  'babu santa beach': LatLng(6.9495706, 125.6700687),
  'isla reta beach': LatLng(6.9357973, 125.7205490),
  'isla reta beach resort': LatLng(6.9357973, 125.7205490),
  'canibad beach': LatLng(7.0905898, 125.7858561),
  'canibad cove': LatLng(7.0905898, 125.7858561),
  // Club Samal node 7893986385 and Secdea reception node 2338790837.
  'club samal resort': LatLng(7.1162239, 125.6706814),
  'secdea beach resort': LatLng(7.1773086, 125.7260826),
  'monfort bat sanctuary': LatLng(7.1653625, 125.6927388),
  'monfort bat cave': LatLng(7.1653625, 125.6927388),
  // Maxima Water Park node 1223932719, Puting Bato peak node 760196289.
  'maxima aquafun': LatLng(7.0514916, 125.7187070),
  'mt. puting bato': LatLng(7.0661825, 125.7682443),
  'mt puting bato': LatLng(7.0661825, 125.7682443),
  'coral garden': LatLng(6.9182835, 125.6818521),
  // OSM node 1237361470 and ways 217435399 and 31754135.
  'precious garden of samal': LatLng(7.14457, 125.68820),
  'punta del sol beach resort': LatLng(7.06376, 125.67969),
  'vanishing island': LatLng(7.15782, 125.68188),
  // OpenStreetMap node 1223935688.
  'hof gorei beach resort': LatLng(6.9939226, 125.7278861),
  // OpenStreetMap ways 31620503, 143562598 and 158516443.
  'costa marina beach resort': LatLng(7.0977251, 125.6645499),
  'camp holiday resort': LatLng(7.1211971, 125.6740048),
  'camp holiday resort & recreation area': LatLng(7.1211971, 125.6740048),
  'blue waters samal resort': _blueWaters,
  'blue waters beach resort': _blueWaters,
  // OSM relation 9472621 and node 4760957024, cross-checked with Samal Turismo.
  'paradise island': _paradiseIsland,
  'paradise island park & beach resort': _paradiseIsland,
  'paradise island park and beach resort': _paradiseIsland,
  'paradise island beach resort': _paradiseIsland,
  'cavanico bella beach resort': _cavanico,
  'cavanico il mare': _cavanico,
  'cavanico il ma re beach resort': _cavanico,
  // OSM parking node 1707017825 identifies the land approach.
  'chema s by the sea': _chemas,
  'chemas by the sea': _chemas,
  'chema s beach resort': _chemas,
  'chemas beach resort': _chemas,
  // The mapped beach resort is distinct from the legacy view-deck entry.
  'bali bali beach resort': LatLng(7.0644828, 125.6838311),
};

String _pinKey(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r"[-’']"), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

LatLng? correctedSamalDestinationPin(String name) => _mappedPins[_pinKey(name)];

bool hasKnownUnverifiedSamalPin(String name) =>
    _pinKey(name) == 'bali bali view deck';
