import 'dart:convert';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../domain/entities/trip.dart';
import '../domain/repositories/trip_repository.dart';

/// Plans EV routes from the user's current GPS location to the searched
/// destination using OpenStreetMap Nominatim (geocoding) and OSRM (routing),
/// paired with VOLTRA's thermal-risk & energy estimation model.
class TripRepositoryImpl implements TripRepository {
  static const double _fallbackLat = 28.6139;
  static const double _fallbackLng = 77.2090;

  Future<(double, double)> _currentLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return (_fallbackLat, _fallbackLng);

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return (_fallbackLat, _fallbackLng);
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return (pos.latitude, pos.longitude);
    } catch (_) {
      return (_fallbackLat, _fallbackLng);
    }
  }

  Future<(double, double)?> _geocode(String query) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'json',
        'limit': '1',
      });
      final res = await http.get(
        uri,
        headers: const {'User-Agent': 'voltra_ev_app/1.0'},
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode != 200) return null;
      final list = jsonDecode(res.body) as List<dynamic>;
      if (list.isEmpty) return null;
      final first = list.first as Map<String, dynamic>;
      final lat = double.tryParse(first['lat']?.toString() ?? '');
      final lon = double.tryParse(first['lon']?.toString() ?? '');
      if (lat == null || lon == null) return null;
      return (lat, lon);
    } catch (_) {
      return null;
    }
  }

  Future<({List<(double, double)> coords, double distanceKm, Duration duration})?> _fetchRoute(
    double startLat,
    double startLng,
    double destLat,
    double destLng,
  ) async {
    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '$startLng,$startLat;$destLng,$destLat'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final first = routes.first as Map<String, dynamic>;
      final distanceMeters = (first['distance'] as num).toDouble();
      final durationSeconds = (first['duration'] as num).toDouble();
      final geometry = first['geometry'] as Map<String, dynamic>;
      final rawCoords = geometry['coordinates'] as List<dynamic>;

      final coords = <(double, double)>[
        for (final pt in rawCoords)
          ((pt as List<dynamic>)[1] as num).toDouble().let((lat) => (lat, (pt[0] as num).toDouble())),
      ];
      if (coords.length < 2) return null;

      return (
        coords: coords,
        distanceKm: distanceMeters / 1000.0,
        duration: Duration(seconds: durationSeconds.round()),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<TripResult> plan(TripRequest r) async {
    final (startLat, startLng) = await _currentLocation();
    final dest = await _geocode(r.destination);

    final passenger = r.load == TripLoad.riderAndPassenger;
    final seed = r.destination.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0xFFFF);

    List<(double, double)> coords;
    double distanceKm;
    Duration duration;

    if (dest != null) {
      final osrm = await _fetchRoute(startLat, startLng, dest.$1, dest.$2);
      if (osrm != null) {
        coords = osrm.coords;
        distanceKm = osrm.distanceKm;
        duration = osrm.duration;
      } else {
        coords = _interpolate(startLat, startLng, dest.$1, dest.$2, 24);
        distanceKm = max(1.5, Geolocator.distanceBetween(startLat, startLng, dest.$1, dest.$2) / 1000.0);
        duration = Duration(minutes: (distanceKm / 34 * 60).round().clamp(3, 600));
      }
    } else {
      // Offline / unresolved fallback around current location
      final dLat = 0.04 + (seed % 10) * 0.005;
      final dLng = 0.04 + ((seed >> 4) % 10) * 0.005;
      coords = _interpolate(startLat, startLng, startLat + dLat, startLng + dLng, 24);
      distanceKm = 8.0 + (seed % 25);
      duration = Duration(minutes: (distanceKm / 34 * 60).round());
    }

    // Energy consumption model (~1.15% per km, +30% with passenger)
    final energy = (distanceKm * 1.15 * (passenger ? 1.3 : 1.0)).clamp(1.0, 100.0).toDouble();
    final arrival = (r.socPercent - energy).clamp(0.0, 100.0).toDouble();

    // Sample up to 36 points for thermal forecast chart + color-coded polyline
    const forecastSamples = 24;
    final hillAt = 0.45 + (seed % 20) / 100;
    final temps = List<double>.generate(forecastSamples, (i) {
      final t = i / (forecastSamples - 1);
      final base = 31 + min(distanceKm * 0.18, 8.0) * t + (passenger ? 3.5 : 0);
      final hill = (distanceKm > 12 ? 12 : 7) * exp(-pow((t - hillAt) * 7, 2));
      return base + hill * (passenger ? 1.25 : 1.0);
    });
    final peak = temps.reduce(max);

    final route = List<RoutePoint>.generate(coords.length, (i) {
      final t = coords.length > 1 ? i / (coords.length - 1) : 0.0;
      final idx = (t * (temps.length - 1)).round().clamp(0, temps.length - 1);
      return RoutePoint(coords[i].$1, coords[i].$2, temps[idx]);
    });

    final TripVerdict verdict;
    if (arrival >= 25) {
      verdict = TripVerdict.reachable;
    } else if (arrival >= 10) {
      verdict = TripVerdict.tight;
    } else {
      verdict = TripVerdict.notReachable;
    }

    return TripResult(
      destination: r.destination,
      distanceKm: distanceKm,
      duration: duration,
      energyPercent: energy,
      startSoc: r.socPercent,
      arrivalSoc: arrival,
      verdict: verdict,
      route: route,
      thermalForecast: temps,
      peakTemp: peak,
      warningMessage: peak >= 45
          ? 'High load or sustained speed on this route may push cell temperature into the warning zone.'
          : null,
    );
  }

  List<(double, double)> _interpolate(double lat1, double lng1, double lat2, double lng2, int n) {
    return List.generate(n, (i) {
      final t = i / (n - 1);
      return (lat1 + (lat2 - lat1) * t, lng1 + (lng2 - lng1) * t);
    });
  }
}

extension _Let<T> on T {
  R let<R>(R Function(T it) fn) => fn(this);
}
