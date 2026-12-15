// The path tracker: a small GRU that takes 20 seconds of GPS positions and
// returns a cleaned current position plus the next 10 seconds of travel.
// It runs on the device, so positions never leave the phone.
import 'dart:math' as math;
import 'dart:typed_data';

typedef XY = (double, double); // metres east, metres north

const seq = 20;
const _horizon = 10, _pos = 100.0, _delta = 10.0, _h = 64;
const _knownSpeed = 6.0; // m/s. The model is only accurate up to about here.

class Gru {
  final Float32List wi, wh, bi, bh;
  final int n;
  Gru(this.wi, this.wh, this.bi, this.bh, this.n);
}

class PathModel {
  final Gru g1, g2;
  final Float32List h1, b1, h2, b2;
  PathModel._(this.g1, this.g2, this.h1, this.b1, this.h2, this.b2);

  factory PathModel.read(ByteData data) {
    final all = data.buffer.asFloat32List(data.offsetInBytes, data.lengthInBytes ~/ 4);
    var at = 0;
    Float32List take(int n) => Float32List.sublistView(all, at, at += n);
    Gru gru(int n) => Gru(take(3 * _h * n), take(3 * _h * _h), take(3 * _h), take(3 * _h), n);
    final m = PathModel._(gru(4), gru(_h), take(_h * _h), take(_h), take(22 * _h), take(22));
    if (at != all.length) throw const FormatException('The path tracker file has the wrong size');
    return m;
  }
}

double _sigmoid(double x) => 1 / (1 + math.exp(-x));

double _row(Float32List w, int r, List<double> x) {
  var sum = 0.0;
  final o = r * x.length;
  for (var i = 0; i < x.length; i++) {
    sum += w[o + i] * x[i];
  }
  return sum;
}

double _tanh(double x) {
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

List<List<double>> _runGru(Gru g, List<List<double>> xs) {
  var h = List<double>.filled(_h, 0);
  final out = <List<double>>[];
  for (final x in xs) {
    final next = List<double>.filled(_h, 0);
    for (var j = 0; j < _h; j++) {
      final r = _sigmoid(_row(g.wi, j, x) + g.bi[j] + _row(g.wh, j, h) + g.bh[j]);
      final z = _sigmoid(_row(g.wi, _h + j, x) + g.bi[_h + j] + _row(g.wh, _h + j, h) + g.bh[_h + j]);
      final n = _tanh(_row(g.wi, 2 * _h + j, x) + g.bi[2 * _h + j] + r * (_row(g.wh, 2 * _h + j, h) + g.bh[2 * _h + j]));
      next[j] = (1 - z) * n + z * h[j];
    }
    out.add(h = next);
  }
  return out;
}

/// fixes: the last 20 positions, one per second. Returns [now, +1 s, ... +10 s].
List<XY> predictPath(PathModel model, List<XY> fixes) {
  final last = fixes[seq - 1], back = fixes[seq - 11];
  final speed = math.sqrt(math.pow(last.$1 - back.$1, 2) + math.pow(last.$2 - back.$2, 2)) / 10;
  final shrink = math.min(1.0, _knownSpeed / math.max(speed, 0.1)); // bring fast rides into the range it knows
  final p = [for (final f in fixes) ((f.$1 - last.$1) * shrink, (f.$2 - last.$2) * shrink)];
  final input = [
    for (var i = 0; i < p.length; i++)
      [p[i].$1 / _pos, p[i].$2 / _pos, i > 0 ? (p[i].$1 - p[i - 1].$1) / _delta : 0.0, i > 0 ? (p[i].$2 - p[i - 1].$2) / _delta : 0.0]
  ];
  final h = _runGru(model.g2, _runGru(model.g1, input))[seq - 1];
  final mid = [for (var j = 0; j < _h; j++) math.max(0.0, _row(model.h1, j, h) + model.b1[j])];
  final out = [for (var j = 0; j < 22; j++) ((_row(model.h2, j, mid) + model.b2[j]) * _pos) / shrink];
  return [for (var k = 0; k <= _horizon; k++) (last.$1 + out[2 * k], last.$2 + out[2 * k + 1])];
}
