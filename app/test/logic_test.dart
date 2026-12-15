import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:voltra/path_tracker.dart';
import 'package:voltra/range.dart';
import 'package:voltra/telemetry.dart';
import 'package:voltra/widgets/ride_story.dart';

void main() {
  group('alert levels match the website and server', () {
    test('60 C is critical whatever the AI says', () {
      expect(judge(61, 0, 0, Level.normal, null), (Level.critical, Reason.critical));
    });
    test('heating fast is an early warning', () {
      expect(judge(35, 0.12, 0, Level.normal, null), (Level.warning, Reason.fast));
    });
    test('the AI alone can warn', () {
      expect(judge(30, 0, 0.5, Level.normal, null), (Level.warning, Reason.ai));
    });
    test('a cell fault from the check-up is critical', () {
      expect(judge(40, 0, 0, Level.normal, const Check('done', 0, 0.05, null, 'cell_fault')), (Level.critical, Reason.fault));
    });
    test('calm is normal', () {
      expect(judge(30, 0.01, 0.1, Level.normal, null), (Level.normal, Reason.ok));
    });
  });

  test('a server reply becomes a sample', () {
    final s = fromServer({
      'temperature': 50.0,
      'temperature_gradient': 0.05,
      'voltage': 14.8,
      'current': 3.0,
      'risk_probability': 45,
      'soc': 80,
      'risk_source': 'ai',
      'status': 'normal',
    }, 100, []);
    expect(s.level, Level.warning);
    expect(s.reason, Reason.hot);
    expect(s.risk, closeTo(0.45, 1e-9));
    expect(s.watts, closeTo(44.4, 1e-9));
    expect(s.soc, 80);
    expect(s.riskFrom, 'AI model');
    expect(s.toCritical, closeTo(200, 1e-9));
  });

  test('no battery connected below 5 V', () {
    final s = fromServer({'temperature': 25.0, 'voltage': 0.2, 'soc': 0}, 0, []);
    expect(s.soc, isNull);
  });

  test('every saved ride parses', () {
    for (final f in Directory('assets/rides').listSync().whereType<File>()) {
      final d = RideData.parse(f.readAsStringSync());
      expect(d.length, greaterThan(100), reason: f.path);
      d.at(d.length - 1);
    }
  });

  test('range: a short flat city trip arrives with charge left', () {
    const t = RoadTrip(km: 10, speed: 40, passenger: false, city: true);
    final p = planRoad(t, 80);
    expect(p.arriveSoc, inInclusiveRange(60, 80));
    expect(fastestSpeed(t, 80), 80);
    expect(fastestSpeed(const RoadTrip(km: 200, speed: 40, passenger: true, city: false), 20), isNull);
  });

  test('reads what scooter_live adds to the ride name', () {
    final (action, whatIf) = readRide('Trip 3 · slowed · else 60 C at 3.4 km');
    expect(action, 'slowed');
    expect(whatIf!.hits, isTrue);
    expect(whatIf.value, 3.4);
  });

  test('path tracker gives the same answer as the website', () {
    final bytes = File('assets/path_tracker.bin').readAsBytesSync();
    final model = PathModel.read(ByteData.sublistView(bytes));
    final fixes = [for (var i = 0; i < 20; i++) (i * 8 + math.sin(i) * 2, i * 3 + math.cos(i))];
    final out = predictPath(model, fixes);
    // From web/src/pathTracker.ts, run in Node on the same input.
    expect(out.first.$1, closeTo(151.5828, 1e-3));
    expect(out.first.$2, closeTo(57.0931, 1e-3));
    expect(out.last.$1, closeTo(231.5641, 1e-3));
    expect(out.last.$2, closeTo(88.3974, 1e-3));
  });
}
