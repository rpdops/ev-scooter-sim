enum TripLoad { riderOnly, riderAndPassenger }

enum TripVerdict { reachable, tight, notReachable }

class TripRequest {
  const TripRequest({required this.destination, required this.load, required this.socPercent});
  final String destination;
  final TripLoad load;
  final double socPercent;
}

/// Real GPS coordinate (latitude, longitude) plus predicted cell temperature (°C).
class RoutePoint {
  const RoutePoint(this.lat, this.lng, this.temperature);
  final double lat;
  final double lng;
  final double temperature;
}

class TripResult {
  const TripResult({
    required this.destination,
    required this.distanceKm,
    required this.duration,
    required this.energyPercent,
    required this.arrivalSoc,
    required this.startSoc,
    required this.verdict,
    required this.route,
    required this.thermalForecast,
    required this.peakTemp,
    required this.warningMessage,
  });

  final String destination;
  final double distanceKm;
  final Duration duration;
  final double energyPercent;
  final double startSoc;
  final double arrivalSoc;
  final TripVerdict verdict;
  final List<RoutePoint> route;
  final List<double> thermalForecast;
  final double peakTemp;
  final String? warningMessage;
}
