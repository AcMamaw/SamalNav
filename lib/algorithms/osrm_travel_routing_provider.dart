import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/itinerary_draft.dart';
import 'cars_travel_assessment.dart';

/// A routing profile that the caller has verified is supported by a specific
/// OSRM deployment. Profile names alone do not establish mode capability.
class OsrmRoutingProfileCapability {
  final String profileName;
  final bool deploymentCapabilityVerified;

  const OsrmRoutingProfileCapability({
    required this.profileName,
    required this.deploymentCapabilityVerified,
  });
}

/// Injectable OSRM Route API adapter. It performs no requests until
/// [estimateRoute] is called and has no default public endpoint or mode map.
class OsrmTravelRoutingProvider implements TravelRoutingProvider {
  final Uri baseUrl;
  final Map<PreferredTravelMode, OsrmRoutingProfileCapability>
  profileCapabilities;
  final http.Client _client;
  final Duration timeout;
  final DateTime Function() _clock;
  final DateTime? Function(TravelRouteRequest request, DateTime retrievedAt)?
  freshUntilResolver;

  OsrmTravelRoutingProvider({
    required this.baseUrl,
    required Map<PreferredTravelMode, OsrmRoutingProfileCapability>
    profileCapabilities,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    DateTime Function()? clock,
    this.freshUntilResolver,
  }) : profileCapabilities = Map.unmodifiable(profileCapabilities),
       _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now {
    if ((baseUrl.scheme != 'http' && baseUrl.scheme != 'https') ||
        baseUrl.host.isEmpty ||
        baseUrl.userInfo.isNotEmpty ||
        baseUrl.hasQuery ||
        baseUrl.hasFragment) {
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'Must be an HTTP(S) URL without query or fragment.',
      );
    }
    if (timeout <= Duration.zero || timeout > const Duration(minutes: 2)) {
      throw ArgumentError.value(
        timeout,
        'timeout',
        'Must be positive and no longer than two minutes.',
      );
    }
    for (final capability in profileCapabilities.values) {
      if (!_validProfileName(capability.profileName)) {
        throw ArgumentError.value(
          capability.profileName,
          'profileName',
          'Invalid OSRM profile name.',
        );
      }
    }
  }

  @override
  bool supports(PreferredTravelMode mode) {
    final capability = profileCapabilities[mode];
    return capability != null && capability.deploymentCapabilityVerified;
  }

  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    if (!request.from.isValid || !request.to.isValid) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.invalidRequest,
        request: request,
        providerIdentifier: 'osrm',
        message:
            'Route coordinates are outside valid latitude/longitude ranges.',
      );
    }
    final candidateId = request.candidateDestinationIdentifier;
    if (candidateId == null || candidateId.trim().isEmpty) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.invalidRequest,
        request: request,
        providerIdentifier: 'osrm',
        message:
            'A candidate destination identifier is required for route provenance.',
      );
    }
    final capability = profileCapabilities[request.mode];
    if (capability == null || !capability.deploymentCapabilityVerified) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.unsupportedMode,
        request: request,
        providerIdentifier: 'osrm',
        routingProfile: capability?.profileName,
        message: 'No verified OSRM profile is configured for this travel mode.',
      );
    }

    final endpoint = _routeUri(
      capability.profileName,
      request.from,
      request.to,
    );
    final http.Response response;
    try {
      response = await _client.get(endpoint).timeout(timeout);
    } on TimeoutException {
      return TravelRouteResult(
        status: TravelRouteResultStatus.timeout,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
        message: 'OSRM request exceeded the configured timeout.',
      );
    } on SocketException catch (error) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.networkUnavailable,
        message: error.message,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    } on http.ClientException catch (error) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.networkUnavailable,
        message: error.message,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    } catch (error) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.networkUnavailable,
        message: 'OSRM request failed: $error',
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }

    final decoded = _decode(response.body);
    if (decoded == null) {
      return TravelRouteResult(
        status: response.statusCode >= 200 && response.statusCode < 300
            ? TravelRouteResultStatus.malformedResponse
            : TravelRouteResultStatus.httpFailure,
        message: 'OSRM response was not valid JSON.',
        httpStatusCode: response.statusCode,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    final code = decoded['code'] is String ? decoded['code'] as String : null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.httpFailure,
        message:
            _message(decoded) ?? 'OSRM returned HTTP ${response.statusCode}.',
        providerCode: code,
        httpStatusCode: response.statusCode,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    if (code == 'NoRoute') {
      return TravelRouteResult(
        status: TravelRouteResultStatus.noRoute,
        message: _message(decoded) ?? 'OSRM found no route.',
        providerCode: code,
        httpStatusCode: response.statusCode,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    if (code == 'NoSegment') {
      return TravelRouteResult(
        status: TravelRouteResultStatus.noSegment,
        message:
            _message(decoded) ??
            'OSRM could not match a coordinate to a route segment.',
        providerCode: code,
        httpStatusCode: response.statusCode,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    if (code != 'Ok') {
      return TravelRouteResult(
        status: code == null
            ? TravelRouteResultStatus.malformedResponse
            : TravelRouteResultStatus.providerError,
        message:
            _message(decoded) ?? 'OSRM returned an unrecognized response code.',
        providerCode: code,
        httpStatusCode: response.statusCode,
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }

    final routes = decoded['routes'];
    if (routes is! List) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.malformedResponse,
        message: 'OSRM successful response is missing its routes array.',
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    if (routes.isEmpty) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.noRoute,
        message: 'OSRM returned an empty routes array.',
        providerCode: 'Ok',
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    if (routes.first is! Map) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.malformedResponse,
        message: 'OSRM route entry is malformed.',
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    final route = Map<String, dynamic>.from(routes.first as Map);
    final meters = _nonnegativeFinite(route['distance']);
    final seconds = _nonnegativeFinite(route['duration']);
    if (meters == null || seconds == null) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.invalidResponse,
        message: 'OSRM route distance or duration is missing or invalid.',
        providerCode: 'Ok',
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }
    final distanceKm = meters / 1000.0;
    final durationMinutes = seconds / 60.0;
    if (!distanceKm.isFinite || !durationMinutes.isFinite) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.invalidResponse,
        message: 'Converted OSRM route values are not finite.',
        providerCode: 'Ok',
        request: request,
        providerIdentifier: 'osrm',
        endpoint: endpoint,
        routingProfile: capability.profileName,
      );
    }

    final retrievedAt = _clock();
    final snapped = _snappedCoordinates(decoded['waypoints']);
    final estimate = TravelRouteEstimate(
      mode: request.mode,
      routeDistanceKm: distanceKm,
      durationMinutes: durationMinutes,
      source: 'OSRM Route API (${baseUrl.host})',
      retrievedAt: retrievedAt,
      freshUntil: freshUntilResolver?.call(request, retrievedAt),
      providerIdentifier: 'osrm',
      endpoint: endpoint,
      routingProfile: capability.profileName,
      candidateDestinationIdentifier: candidateId,
      itineraryDate: request.itineraryDate,
      requestedFrom: request.from,
      requestedTo: request.to,
      snappedFrom: snapped.$1,
      snappedTo: snapped.$2,
      providerDistanceMeters: meters,
      providerDurationSeconds: seconds,
    );
    return TravelRouteResult(
      status: TravelRouteResultStatus.available,
      estimate: estimate,
      providerCode: code,
      httpStatusCode: response.statusCode,
      request: request,
      providerIdentifier: 'osrm',
      endpoint: endpoint,
      routingProfile: capability.profileName,
    );
  }

  Uri _routeUri(String profile, TravelCoordinate from, TravelCoordinate to) {
    final basePath = baseUrl.path.replaceFirst(RegExp(r'/+$'), '');
    final path =
        '$basePath/route/v1/$profile/'
        '${_coordinate(from)};${_coordinate(to)}';
    return baseUrl.replace(
      path: path,
      queryParameters: const {
        'overview': 'false',
        'steps': 'false',
        'annotations': 'false',
      },
    );
  }

  String _coordinate(TravelCoordinate coordinate) =>
      '${coordinate.longitude},${coordinate.latitude}';

  Map<String, dynamic>? _decode(String body) {
    try {
      final value = jsonDecode(body);
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }

  (TravelCoordinate?, TravelCoordinate?) _snappedCoordinates(Object? value) {
    if (value is! List || value.length < 2) return (null, null);
    return (_coordinatePair(value[0]), _coordinatePair(value[1]));
  }

  TravelCoordinate? _coordinatePair(Object? value) {
    if (value is! Map || value['location'] is! List) return null;
    final location = value['location'] as List;
    if (location.length < 2) return null;
    final longitude = _finite(location[0]);
    final latitude = _finite(location[1]);
    if (longitude == null || latitude == null) return null;
    final coordinate = TravelCoordinate(latitude, longitude);
    return coordinate.isValid ? coordinate : null;
  }

  double? _nonnegativeFinite(Object? value) {
    final number = _finite(value);
    return number != null && number >= 0 ? number : null;
  }

  double? _finite(Object? value) {
    if (value is! num) return null;
    final number = value.toDouble();
    return number.isFinite ? number : null;
  }

  String? _message(Map<String, dynamic> body) =>
      body['message'] is String ? body['message'] as String : null;

  static bool _validProfileName(String value) =>
      value.isNotEmpty && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value);
}
