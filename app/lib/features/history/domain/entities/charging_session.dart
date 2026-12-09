class ChargingSession {
  const ChargingSession({
    required this.id,
    required this.start,
    required this.duration,
    required this.startSoc,
    required this.endSoc,
    required this.healthPercent,
    required this.peakTemp,
    required this.avgCurrent,
    required this.hadWarning,
    required this.hadCritical,
    required this.socSeries,
    required this.tempSeries,
  });

  final String id;
  final DateTime start;
  final Duration duration;
  final double startSoc;
  final double endSoc;
  final double healthPercent;

  /// °C
  final double peakTemp;

  /// A (absolute value of charging current)
  final double avgCurrent;
  final bool hadWarning;
  final bool hadCritical;
  final List<double> socSeries;
  final List<double> tempSeries;

  bool get hadIncident => hadWarning || hadCritical;
}
