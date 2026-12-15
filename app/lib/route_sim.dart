import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'path_tracker.dart';
import 'places.dart';

Future<PathModel>? _loading;
Future<PathModel> _loadModel() => _loading ??= rootBundle.load('assets/path_tracker.bin').then(PathModel.read).catchError((Object e) {
      _loading = null;
      throw e;
    });

/// Turns the simulated scooter's progress along a road into GPS-like readings, one per ride-second,
/// with realistic wobble, and runs the GRU path tracker on them: the cleaned path and the next 10 seconds.
/// share() says how far along the road the scooter is now (0 to 1). pace = ride-seconds per real second.
class RouteSim extends ChangeNotifier {
  final List<LatLng> path;
  final double Function() share;
  final double pace;

  List<LatLng> raw = [], clean = [], ahead = [];
  double speed = 0, km = 0;
  double? miss; // how far off the prediction made 10 ride-seconds ago was, in metres
  String status = 'Loading';

  static const _tick = 250; // ms between map updates
  Timer? _timer;
  bool _stopped = false;

  RouteSim(this.path, this.share, this.pace) {
    _start();
  }

  LatLng? get here => clean.isNotEmpty ? clean.last : raw.isNotEmpty ? raw.last : null;

  Future<void> _start() async {
    final along = pointAlong(path);
    final origin = path.first;
    final cos = math.cos(origin.latitude * math.pi / 180);
    XY toXY(LatLng p) => ((p.longitude - origin.longitude) * 111320 * cos, (p.latitude - origin.latitude) * 110540);
    LatLng toLL(XY p) => LatLng(origin.latitude + p.$2 / 110540, origin.longitude + p.$1 / (111320 * cos));
    final rawXY = <XY>[], cleanXY = <XY>[], guesses = <List<XY>>[];
    var last = 0.0, carry = 0.0, wx = 0.0, wy = 0.0;
    var aheadXY = <XY>[];
    final rnd = math.Random();
    double wobble(double w) => 0.8 * w + (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble() - 1.5) * 2; // about 3 m, like a phone GPS

    void step(PathModel model, double s) {
      wx = wobble(wx);
      wy = wobble(wy);
      final p = toXY(along(s));
      rawXY.add((p.$1 + wx, p.$2 + wy));
      if (rawXY.length > 400) rawXY.removeAt(0);
      if (rawXY.length < seq) return;
      aheadXY = predictPath(model, rawXY.sublist(rawXY.length - seq));
      final before = cleanXY.isEmpty ? null : cleanXY.last;
      cleanXY.add(aheadXY[0]);
      if (before != null) km += _dist(aheadXY[0], before) / 1000;
      guesses.add(aheadXY);
      if (guesses.length > 11) guesses.removeAt(0);
      if (guesses.length == 11) miss = _dist(guesses[0][10], aheadXY[0]);
    }

    try {
      final model = await _loadModel();
      if (_stopped) return;
      _timer = Timer.periodic(const Duration(milliseconds: _tick), (_) {
        carry += (pace * _tick) / 1000; // ride-seconds that passed
        final n = carry.floor();
        carry -= n;
        if (n == 0) return;
        final now = math.max(last, math.min(1.0, share())); // never ride backwards
        for (var i = 1; i <= n; i++) {
          step(model, last + ((now - last) * i) / n);
        }
        final moved = rawXY.length > 6 ? _dist(rawXY.last, rawXY[rawXY.length - 6]) / 5 : 0.0;
        last = now;
        raw = rawXY.sublist(math.max(0, rawXY.length - 120)).map(toLL).toList();
        clean = cleanXY.map(toLL).toList();
        ahead = aheadXY.map(toLL).toList();
        speed = moved < 0.7 ? 0 : moved;
        status = rawXY.length < seq ? 'The path tracker is learning the movement' : '';
        if (!_stopped) notifyListeners();
      });
      status = '';
      notifyListeners();
    } catch (_) {
      if (_stopped) return;
      status = 'Could not load the path tracker.';
      notifyListeners();
    }
  }

  static double _dist(XY a, XY b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

  @override
  void dispose() {
    _stopped = true;
    _timer?.cancel();
    super.dispose();
  }
}
