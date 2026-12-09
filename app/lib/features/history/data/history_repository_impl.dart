import 'dart:math';

import '../domain/entities/charging_session.dart';
import '../domain/repositories/history_repository.dart';

/// Mock data source. Replace [sessions] with a FastAPI call when the
/// backend exposes charging sessions; the domain/presentation layers stay unchanged.
class HistoryRepositoryImpl implements HistoryRepository {
  late final List<ChargingSession> _all = _seed();

  @override
  Future<List<ChargingSession>> sessions() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return _all;
  }

  @override
  Future<ChargingSession?> byId(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    for (final s in _all) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<ChargingSession> _seed() {
    final now = DateTime.now();
    final defs = [
      (hoursAgo: 20, from: 20.0, to: 85.0, mins: 95, peak: 38.0, health: 98.0, warn: false),
      (hoursAgo: 68, from: 35.0, to: 100.0, mins: 120, peak: 47.5, health: 97.0, warn: true),
      (hoursAgo: 120, from: 12.0, to: 80.0, mins: 105, peak: 36.0, health: 98.0, warn: false),
      (hoursAgo: 190, from: 40.0, to: 90.0, mins: 75, peak: 39.5, health: 98.0, warn: false),
      (hoursAgo: 260, from: 25.0, to: 95.0, mins: 110, peak: 41.0, health: 97.0, warn: false),
    ];
    final rand = Random(7);
    return [
      for (var i = 0; i < defs.length; i++)
        () {
          final d = defs[i];
          const n = 40;
          final soc = List.generate(n, (k) => d.from + (d.to - d.from) * (k / (n - 1)));
          final temp = List.generate(n, (k) {
            final t = k / (n - 1);
            return 28 + (d.peak - 28) * sin(t * pi * 0.9) + (rand.nextDouble() - 0.5) * 0.6;
          });
          return ChargingSession(
            id: 's${i + 1}',
            start: now.subtract(Duration(hours: d.hoursAgo)),
            duration: Duration(minutes: d.mins),
            startSoc: d.from,
            endSoc: d.to,
            healthPercent: d.health,
            peakTemp: d.peak,
            avgCurrent: 3.0 + rand.nextDouble() * 0.6,
            hadWarning: d.warn,
            hadCritical: false,
            socSeries: soc,
            tempSeries: temp,
          );
        }(),
    ];
  }
}
