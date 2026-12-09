import '../../../../core/constants/thresholds.dart';

enum SafetyStatus {
  normal,
  warning,
  critical,
  disconnected;

  static SafetyStatus parse(String? s) {
    switch (s?.toLowerCase()) {
      case 'warning':
        return SafetyStatus.warning;
      case 'critical':
        return SafetyStatus.critical;
      default:
        return SafetyStatus.normal;
    }
  }

  /// Fallback only (simulation). On a real server the server decides.
  static SafetyStatus derive({required double risk, required double temperature}) {
    if (risk >= Thresholds.riskCritical || temperature >= Thresholds.tempCritical) {
      return SafetyStatus.critical;
    }
    if (risk >= Thresholds.riskWarning || temperature >= Thresholds.tempWarning) {
      return SafetyStatus.warning;
    }
    return SafetyStatus.normal;
  }
}

enum Trend { rising, steady, falling }

class Telemetry {
  const Telemetry({
    required this.soc,
    required this.voltage,
    required this.current,
    required this.temperature,
    required this.risk,
    required this.timeToCritical,
    required this.status,
    required this.charging,
    required this.ambient,
    required this.powerW,
    required this.gradient,
    required this.heatGeneration,
    required this.timestamp,
  });

  /// 0..100
  final double soc;
  final double voltage;

  /// Positive = discharging, negative = charging.
  final double current;

  /// °C
  final double temperature;

  /// 0..1
  final double risk;

  /// Minutes. null = no danger expected, 0 = critical now.
  final int? timeToCritical;
  final SafetyStatus status;
  final bool charging;
  final double ambient;
  final double powerW;

  /// °C per second.
  final double gradient;
  final double heatGeneration;
  final DateTime timestamp;

  double get riskPercent => risk * 100;

  Trend get trend {
    if (gradient > 0.05) return Trend.rising;
    if (gradient < -0.05) return Trend.falling;
    return Trend.steady;
  }

  bool get gradientFast => gradient >= Thresholds.gradientFast;

  factory Telemetry.fromJson(Map<String, dynamic> j) {
    double d(String k, [double def = 0]) => (j[k] as num?)?.toDouble() ?? def;
    final temp = j.containsKey('temperature') ? d('temperature') : d('cell_temperature');
    var risk = d('risk', d('risk_probability'));
    if (risk > 1) risk /= 100;
    final voltage = d('voltage');
    final current = d('current');
    final ttcRaw = j['time_to_critical'] ?? j['time_to_critical_min'];
    final status = j['status'] is String
        ? SafetyStatus.parse(j['status'] as String)
        : SafetyStatus.derive(risk: risk, temperature: temp);
    return Telemetry(
      soc: d('soc', d('charge_level')),
      voltage: voltage,
      current: current,
      temperature: temp,
      risk: risk.clamp(0.0, 1.0).toDouble(),
      timeToCritical: status == SafetyStatus.critical
          ? 0
          : (ttcRaw as num?)?.round(),
      status: status,
      charging: j['charging'] as bool? ?? current < 0,
      ambient: d('ambient_temperature', d('ambient_temp', d('ambient'))),
      powerW: j.containsKey('power') ? d('power') : voltage * current.abs(),
      gradient: d('gradient', d('temperature_gradient')),
      heatGeneration: d('heat_generation'),
      timestamp: DateTime.now(),
    );
  }
}
