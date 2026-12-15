// Real places and roads, from free OpenStreetMap services:
//   Nominatim, then Photon, then Open-Meteo   place search
//   OSRM              the road route (the public demo server, then the FOSSGIS one)
//   Open-Meteo        ground height along the route, for the hills
// Only the two places are sent, never the battery data.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class Place {
  final String name, detail;
  final LatLng at;
  const Place(this.name, this.detail, this.at);
}

class RoadRoute {
  final double km, ascent, descent, carKmh;
  final List<LatLng> path;
  final List<List<double>> profile; // [km along the road, height m]
  const RoadRoute(this.km, this.path, this.ascent, this.descent, this.profile, this.carKmh);
}

const nayaRaipur = LatLng(21.16, 81.79); // search is biased here when nothing else is chosen

/// Nominatim asks apps (not browsers) to name themselves.
Map<String, String>? get _headers => kIsWeb ? null : {'User-Agent': 'VOLTRA-app/2.0'};

/// Tries each free search in turn, 7 s each, and keeps the first that finds something.
Future<List<Place>> searchPlaces(String text, LatLng? near) async {
  final at = near ?? nayaRaipur;
  var why = 'no answer';
  for (final find in [_nominatim, _photon, _openMeteo]) {
    try {
      final found = await find(text, at).timeout(const Duration(seconds: 7));
      if (found.isNotEmpty) return found;
      why = 'nothing found';
    } catch (_) {/* try the next one */}
  }
  if (why == 'nothing found') return [];
  throw Exception(why);
}

String _tidy(String name, List<Object?> parts) {
  final out = <String>[];
  for (final p in parts) {
    if (p is String && p.isNotEmpty && p != name && !out.contains(p)) out.add(p);
  }
  return out.join(', ');
}

Future<dynamic> _get(String url) async {
  final r = await http.get(Uri.parse(url), headers: _headers);
  if (r.statusCode >= 400) throw Exception('${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes));
}

/// OpenStreetMap's own search. Its rules: no search-as-you-type, at most one search a second.
Future<List<Place>> _nominatim(String text, LatLng at) async {
  final box = [at.longitude - 1, at.latitude + 1, at.longitude + 1, at.latitude - 1].map((v) => v.toStringAsFixed(3)).join(',');
  final j = await _get('https://nominatim.openstreetmap.org/search?format=jsonv2&addressdetails=1&limit=6&accept-language=en'
      '&viewbox=$box&q=${Uri.encodeComponent(text)}') as List;
  return [
    for (final p in j)
      () {
        final a = (p['address'] as Map?) ?? {};
        final n = p['name'] as String?;
        final name = n != null && n.isNotEmpty ? n : (p['display_name'] as String).split(',').first;
        return Place(name, _tidy(name, [a['suburb'], a['city'] ?? a['town'] ?? a['village'] ?? a['county'], a['state']]),
            LatLng(double.parse(p['lat']), double.parse(p['lon'])));
      }()
  ];
}

Future<List<Place>> _photon(String text, LatLng at) async {
  final j = await _get('https://photon.komoot.io/api/?q=${Uri.encodeComponent(text)}&limit=6&lang=en&lat=${at.latitude}&lon=${at.longitude}');
  return [
    for (final f in j['features'] as List)
      () {
        final p = f['properties'] as Map;
        final c = f['geometry']['coordinates'] as List;
        final name = (p['name'] ?? p['street'] ?? 'Unnamed place') as String;
        return Place(name, _tidy(name, [p['city'] ?? p['county'], p['state'], p['country']]), LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
      }()
  ];
}

/// Towns and cities only, but very dependable.
Future<List<Place>> _openMeteo(String text, LatLng at) async {
  final j = await _get('https://geocoding-api.open-meteo.com/v1/search?count=6&language=en&name=${Uri.encodeComponent(text)}');
  return [
    for (final p in (j['results'] as List?) ?? [])
      Place(p['name'], _tidy(p['name'], [p['admin2'], p['admin1'], p['country']]), LatLng((p['latitude'] as num).toDouble(), (p['longitude'] as num).toDouble()))
  ];
}

const _routers = ['https://router.project-osrm.org/route/v1/driving', 'https://routing.openstreetmap.de/routed-car/route/v1/driving'];

Future<RoadRoute> roadRoute(LatLng from, LatLng to) async {
  Map? best;
  for (final base in _routers) {
    // a free server can be busy or down: try the next one
    try {
      final r = await http
          .get(Uri.parse('$base/${from.longitude},${from.latitude};${to.longitude},${to.latitude}?overview=full&geometries=geojson'), headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (r.statusCode >= 400) continue;
      final j = jsonDecode(r.body) as Map;
      if (j['code'] == 'Ok' && (j['routes'] as List).isNotEmpty) {
        best = j['routes'][0] as Map;
        break;
      }
      if (j['code'] == 'NoRoute') throw const NoRoad(); // a real answer: no road joins them
    } on NoRoad {
      rethrow;
    } catch (_) {}
  }
  if (best == null) throw Exception('route');
  final path = [for (final c in best['geometry']['coordinates'] as List) LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())];
  var h = (ascent: 0.0, descent: 0.0, profile: <List<double>>[]);
  try {
    h = await _hills(path);
  } catch (_) {}
  final distance = (best['distance'] as num).toDouble(), duration = (best['duration'] as num).toDouble();
  return RoadRoute(distance / 1000, path, h.ascent, h.descent, h.profile, distance / math.max(1, duration) * 3.6);
}

class NoRoad implements Exception {
  const NoRoad();
}

/// Metres up and down along the route, from up to 100 evenly spaced heights.
Future<({double ascent, double descent, List<List<double>> profile})> _hills(List<LatLng> path) async {
  final n = math.min(100, path.length);
  final pick = [for (var i = 0; i < n; i++) path[((i * (path.length - 1)) / math.max(1, n - 1)).round()]];
  final url = 'https://api.open-meteo.com/v1/elevation?latitude=${pick.map((p) => p.latitude.toStringAsFixed(5)).join(',')}'
      '&longitude=${pick.map((p) => p.longitude.toStringAsFixed(5)).join(',')}';
  final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 12));
  if (r.statusCode >= 400) throw Exception('heights');
  final h = [for (final e in jsonDecode(r.body)['elevation'] as List) (e as num).toDouble()];
  final smooth = [for (var i = 0; i < h.length; i++) (h[math.max(0, i - 1)] + h[i] + h[math.min(h.length - 1, i + 1)]) / 3];
  var ascent = 0.0, descent = 0.0;
  for (var i = 1; i < smooth.length; i++) {
    final d = smooth[i] - smooth[i - 1];
    if (d > 0) {
      ascent += d;
    } else {
      descent -= d;
    }
  }
  final along = [0.0];
  for (var i = 1; i < pick.length; i++) {
    along.add(along[i - 1] + metres(pick[i - 1], pick[i]) / 1000);
  }
  final total = pathKm(path), scale = along.last > 0 ? total / along.last : 1;
  final profile = [
    for (var i = 0; i < smooth.length; i++) [double.parse((along[i] * scale).toStringAsFixed(3)), double.parse(smooth[i].toStringAsFixed(1))]
  ];
  return (ascent: ascent, descent: descent, profile: profile);
}

double pathKm(List<LatLng> path) {
  var m = 0.0;
  for (var i = 1; i < path.length; i++) {
    m += metres(path[i - 1], path[i]);
  }
  return m / 1000;
}

/// A point part of the way along a path (0 = start, 1 = end).
LatLng Function(double) pointAlong(List<LatLng> path) {
  final ends = [0.0];
  for (var i = 1; i < path.length; i++) {
    ends.add(ends[i - 1] + metres(path[i - 1], path[i]));
  }
  final total = ends.last;
  return (share) {
    final m = share.clamp(0.0, 1.0) * total;
    var lo = 0, hi = ends.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (ends[mid] <= m) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final k = ends[hi] > ends[lo] ? (m - ends[lo]) / (ends[hi] - ends[lo]) : 0.0;
    final a = path[lo], b = path[hi];
    return LatLng(a.latitude + (b.latitude - a.latitude) * k, a.longitude + (b.longitude - a.longitude) * k);
  };
}

/// Distance in metres between two points (fine for the few km we need).
double metres(LatLng a, LatLng b) {
  final k = math.cos(((a.latitude + b.latitude) / 2) * math.pi / 180);
  final dy = (b.latitude - a.latitude) * 110540, dx = (b.longitude - a.longitude) * 111320 * k;
  return math.sqrt(dx * dx + dy * dy);
}
