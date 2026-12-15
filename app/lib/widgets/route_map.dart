import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../places.dart';
import '../route_sim.dart';
import '../theme.dart';

/// A place on the ride where the rider acted on a battery alert.
class Mark {
  final LatLng at;
  final String tone, text;
  const Mark(this.at, this.tone, this.text);
}

/// OpenStreetMap tiles turned dark, like the website's map.
const _dark = ColorFilter.matrix([
  0.49, -1.22, -0.12, 0, 225, //
  -0.36, -0.37, -0.12, 0, 225,
  -0.36, -1.22, 0.73, 0, 225,
  0, 0, 0, 1, 0,
]);

/// The planned road (grey), and during a simulated ride: GPS-like dots, the cleaned path, the next 10 seconds.
class RouteMap extends StatefulWidget {
  final RouteSim? route;
  final List<LatLng>? plan;
  final LatLng? from, to;
  final List<Mark> marks;
  const RouteMap({super.key, this.route, this.plan, this.from, this.to, this.marks = const []});
  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final map = MapController();
  bool ready = false, placed = false;

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    if (!ready) return;
    final planChanged = old.plan != widget.plan || old.from != widget.from || old.to != widget.to || (old.route == null) != (widget.route == null);
    if (widget.route == null) placed = false;
    if (planChanged && widget.route == null) WidgetsBinding.instance.addPostFrameCallback((_) => _fitPlan());
  }

  void _fitPlan() {
    if (!mounted) return;
    final plan = widget.plan;
    final one = widget.from ?? widget.to;
    if (plan != null && plan.length > 1) {
      map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(plan), padding: const EdgeInsets.all(40), maxZoom: 16));
    } else if (one != null) {
      map.move(one, 14);
    }
  }

  void _follow(LatLng? here) {
    if (here == null || !ready) return;
    if (placed) {
      map.move(here, map.camera.zoom);
    } else {
      map.move(here, 15); // 20x is fast: show the neighbourhood
      placed = true;
    }
  }

  CircleMarker _dot(LatLng p, Color fill, {double radius = 8, Color border = C.bg}) =>
      CircleMarker(point: p, radius: radius, color: fill, borderColor: border, borderStrokeWidth: 3);

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    return Semantics(
      label: 'Map of the trip',
      child: ListenableBuilder(
        listenable: route ?? ValueNotifier(0),
        builder: (context, _) {
          if (route != null) WidgetsBinding.instance.addPostFrameCallback((_) => _follow(route.here));
          final here = route?.here;
          return FlutterMap(
            mapController: map,
            options: MapOptions(
              initialCenter: nayaRaipur,
              initialZoom: 11,
              backgroundColor: const Color(0xFF10171D),
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onMapReady: () {
                ready = true;
                _fitPlan();
              },
            ),
            children: [
              ColorFiltered(
                colorFilter: _dark,
                child: TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.ev_voltra', maxZoom: 19),
              ),
              PolylineLayer(polylines: [
                if (widget.plan != null && widget.plan!.length > 1)
                  Polyline(points: widget.plan!, color: C.muted.withValues(alpha: 0.8), strokeWidth: 6, strokeCap: StrokeCap.round, strokeJoin: StrokeJoin.round),
                if (route != null && route.clean.length > 1) Polyline(points: route.clean, color: C.green, strokeWidth: 5, strokeCap: StrokeCap.round),
                if (route != null && route.ahead.length > 1)
                  Polyline(points: route.ahead, color: C.blue, strokeWidth: 5, pattern: const StrokePattern.dotted(spacingFactor: 2.2)),
              ]),
              CircleLayer(circles: [
                if (route != null)
                  for (final p in route.raw) CircleMarker(point: p, radius: 2.5, color: C.soft.withValues(alpha: 0.7)),
                if (widget.from != null) _dot(widget.from!, C.text),
                if (widget.to != null) _dot(widget.to!, C.amber),
                if (route != null && route.ahead.isNotEmpty) _dot(route.ahead.last, C.bg, radius: 7, border: C.blue),
                for (final k in widget.marks) _dot(k.at, toneOf(k.tone)),
                if (here != null) _dot(here, C.green, radius: 9, border: Colors.white),
              ]),
              MarkerLayer(markers: [
                for (final k in widget.marks)
                  Marker(
                    point: k.at,
                    width: 160,
                    height: 60,
                    alignment: Alignment.topCenter,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xEB090D11), borderRadius: BorderRadius.circular(8)),
                        child: Text(k.text, style: head(12, color: toneOf(k.tone))),
                      ),
                    ),
                  ),
              ]),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  color: const Color(0xBF090D11),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text('© OpenStreetMap', style: body(11, color: C.soft)),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 36,
                child: Column(children: [
                  _ZoomButton(Icons.add, () => map.move(map.camera.center, map.camera.zoom + 1)),
                  const SizedBox(height: 6),
                  _ZoomButton(Icons.remove, () => map.move(map.camera.center, map.camera.zoom - 1)),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _ZoomButton(this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        color: C.surface2,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(borderRadius: BorderRadius.circular(10), onTap: onTap, child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 18, color: C.soft))),
      );
}
