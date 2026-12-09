import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/thresholds.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../domain/entities/trip.dart';

Color tempColor(double t) {
  if (t >= Thresholds.tempCritical) return VoltraColors.critical;
  if (t >= Thresholds.tempWarning) return VoltraColors.warning;
  return VoltraColors.normal;
}

/// Interactive OpenStreetMap widget framed inside a glass-neumorphic VCard.
/// Centers on the user's current GPS position when no route is provided, or
/// auto-fits the full route with thermal-colored segments when a route exists.
class RouteMap extends StatefulWidget {
  const RouteMap({super.key, this.route = const [], this.height = 220});

  final List<RoutePoint> route;
  final double height;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final MapController _mapController = MapController();
  LatLng _currentCenter = const LatLng(28.6139, 77.2090);
  bool _hasGps = false;

  @override
  void initState() {
    super.initState();
    if (widget.route.isEmpty) {
      _resolveCurrentLocation();
    }
  }

  Future<void> _resolveCurrentLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      if (!mounted) return;
      final gps = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _currentCenter = gps;
        _hasGps = true;
      });
      _mapController.move(gps, 14);
    } catch (_) {
      // Keep fallback center silently
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final hasRoute = route.length >= 2;
    final points = [for (final p in route) LatLng(p.lat, p.lng)];

    final initialOptions = hasRoute
        ? MapOptions(
            initialCameraFit: CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(points),
              padding: const EdgeInsets.all(36),
            ),
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
          )
        : MapOptions(
            initialCenter: _currentCenter,
            initialZoom: 13.5,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
          );

    return VCard(
      padding: const EdgeInsets.all(6),
      radius: 22,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: widget.height,
          child: FlutterMap(
            mapController: _mapController,
            options: initialOptions,
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.voltra',
              ),
              if (hasRoute)
                PolylineLayer(
                  polylines: [
                    for (var i = 0; i < route.length - 1; i++)
                      Polyline(
                        points: [
                          LatLng(route[i].lat, route[i].lng),
                          LatLng(route[i + 1].lat, route[i + 1].lng),
                        ],
                        strokeWidth: 5.5,
                        color: tempColor((route[i].temperature + route[i + 1].temperature) / 2),
                      ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (hasRoute) ...[
                    Marker(
                      point: points.first,
                      width: 28,
                      height: 28,
                      child: Container(
                        decoration: BoxDecoration(
                          color: VoltraColors.accent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: [BoxShadow(color: VoltraColors.accent.withOpacity(0.5), blurRadius: 8)],
                        ),
                      ),
                    ),
                    Marker(
                      point: points.last,
                      width: 36,
                      height: 36,
                      child: const Icon(Icons.location_on_rounded, color: VoltraColors.critical, size: 34),
                    ),
                  ] else
                    Marker(
                      point: _currentCenter,
                      width: 28,
                      height: 28,
                      child: Container(
                        decoration: BoxDecoration(
                          color: _hasGps ? VoltraColors.accent : VoltraColors.offline,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: [BoxShadow(color: VoltraColors.accent.withOpacity(0.45), blurRadius: 10)],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
