import 'dart:async';
import 'dart:math';

import '../../domain/entities/telemetry.dart';
import 'telemetry_source.dart';

/// Offline demo feed. Idles in Normal; [runDemo] scripts a full safety story
/// (≈ 45 s): rising temperature → Warning → Critical → cooling → Recovered.
class SimulatedTelemetrySource implements TelemetrySource {
  final _rand = Random();
  final _controller = StreamController<Telemetry>.broadcast();
  Timer? _timer;

  int _demoTick = -1;
  double _temp = 31;
  double _prevTemp = 31;
  double _soc = 72;

  @override
  Stream<Telemetry> stream() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), _tick);
    return _controller.stream;
  }

  void runDemo() => _demoTick = 0;

  double _target() {
    if (_demoTick < 0) return 31;
    _demoTick++;
    final t = _demoTick;
    if (t <= 8) return 31 + 14 * t / 8; // → 45
    if (t <= 20) return 45 + 14 * (t - 8) / 12; // → 59
    if (t <= 28) return 59 + 5 * (t - 20) / 8; // → 64 (critical)
    if (t <= 44) return 64 - 33 * (t - 28) / 16; // cool down
    _demoTick = -1;
    return 31;
  }

  void _tick(Timer _) {
    final target = _target();
    _prevTemp = _temp;
    _temp += (target - _temp) * 0.6 + (_rand.nextDouble() - 0.5) * 0.15;
    final gradient = _temp - _prevTemp;

    final risk = (0.08 + ((_temp - 31).clamp(0.0, 40.0) / 30) * 0.85).clamp(0.0, 1.0).toDouble();
    final status = SafetyStatus.derive(risk: risk, temperature: _temp);

    int? ttc;
    if (status == SafetyStatus.critical) {
      ttc = 0;
    } else if (status == SafetyStatus.warning) {
      ttc = max(1, ((60 - _temp) * 0.8).round());
    }

    final hot = _demoTick >= 0;
    final current = 2.1 + (hot ? (_temp - 31) * 0.12 : 0) + (_rand.nextDouble() - 0.5) * 0.2;
    final voltage = 15.4 - (hot ? (_temp - 31) * 0.02 : 0) + (_rand.nextDouble() - 0.5) * 0.05;
    _soc = max(0, _soc - 0.003);

    if (_controller.hasListener) {
      _controller.add(Telemetry(
        soc: _soc,
        voltage: voltage,
        current: current,
        temperature: _temp,
        risk: risk,
        timeToCritical: ttc,
        status: status,
        charging: false,
        ambient: 27 + (_rand.nextDouble() - 0.5) * 0.4,
        powerW: voltage * current,
        gradient: gradient,
        heatGeneration: 4 + (_temp - 31) * 0.9,
        timestamp: DateTime.now(),
      ));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}
