import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'settings.dart';

enum Level { normal, warning, critical }

enum Reason { ok, ai, fast, hot, critical, risk, checking, fault, hard, blocked }

/// What each live source is called. The scooter is our MATLAB model, laid out like an Ola S1 Pro.
class Names {
  static const hardware = '4S pack';
  static const scooter = 'Ola S1 Pro';
  static const model = 'Ola S1 Pro model';
}

/// Same limits as the MATLAB model and the server.
class Limits {
  static const warm = 45.0;
  static const critical = 60.0;
  static const rate = 0.1;
}

/// The battery check-up, run by the ESP32: hardware/ev_monitor/checkup.h
class Check {
  final String phase; // load_off, fan_on, done
  final int left;
  final double? heating; // degrees C per second with the load off
  final double? cooling;
  final String verdict; // none, cell_fault, hard_use, blocked, unsure
  const Check(this.phase, this.left, this.heating, this.cooling, this.verdict);

  static Check? read(Object? v) {
    if (v is! Map) return null;
    if (!['load_off', 'fan_on', 'done'].contains(v['phase'])) return null;
    return Check(v['phase'] as String, (num_(v['left']) ?? 0).round(), num_(v['heating']), num_(v['cooling']),
        v['verdict'] is String ? v['verdict'] as String : 'none');
  }
}

class Sample {
  final double x; // seconds, for charts
  final double temp, rate, volts, amps, watts, risk;
  final double? ambient, heat, soc, toCritical;
  final String riskFrom;
  final Level level;
  final Reason reason;
  final bool charging;
  final Check? check;
  final String? ride; // name of the simulated ride, if it is one
  final double? trip, km, kmh, t; // MATLAB riding a trip from the Trip page
  const Sample({
    required this.x,
    required this.temp,
    required this.rate,
    required this.volts,
    required this.amps,
    required this.watts,
    required this.risk,
    this.ambient,
    this.heat,
    this.soc,
    this.toCritical,
    required this.riskFrom,
    required this.level,
    required this.reason,
    this.charging = false,
    this.check,
    this.ride,
    this.trip,
    this.km,
    this.kmh,
    this.t,
  });
}

enum Link { connecting, live, offline, sim }

class AlertEvent {
  final int id;
  final DateTime clock;
  final Level level;
  final Reason reason;
  final double temp, rate;
  final bool simulated;
  AlertEvent(this.id, this.clock, this.level, this.reason, this.temp, this.rate, this.simulated);
}

class Playing {
  final String id;
  final double speed;
  final int from, run;
  final bool loop;
  const Playing(this.id, this.speed, this.from, this.run, this.loop);
}

class RideInfo {
  final String id, name, note;
  final double peak;
  const RideInfo(this.id, this.name, this.note, this.peak);
}

double? num_(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
double _clamp(double v) => v.clamp(0.0, 1.0).toDouble();

/// The server's level can only be raised here, never lowered.
(Level, Reason) judge(double temp, double rate, double risk, Level server, Check? check) {
  if (temp >= Limits.critical) return (Level.critical, Reason.critical);
  if (check?.verdict == 'cell_fault') return (Level.critical, Reason.fault);
  if (server == Level.critical) return (Level.critical, Reason.risk);
  if (check != null && check.phase != 'done') return (Level.warning, Reason.checking);
  if (check?.verdict == 'hard_use') return (Level.warning, Reason.hard);
  if (check?.verdict == 'blocked') return (Level.warning, Reason.blocked);
  if (rate >= Limits.rate) return (Level.warning, Reason.fast);
  if (temp >= Limits.warm) return (Level.warning, Reason.hot);
  if (server == Level.warning || risk >= 0.4) return (Level.warning, Reason.ai);
  return (Level.normal, Reason.ok);
}

double? timeLeft(double temp, double rate) {
  if (temp >= Limits.critical) return 0;
  return rate >= 0.02 ? (Limits.critical - temp) / rate : null;
}

/// Turns one server reply into a sample. Accepts both naming styles the team has used.
Sample fromServer(Map<String, dynamic> j, double x, List<Sample> past) {
  final temp = num_(j['temperature']) ?? num_(j['cell_temperature']);
  if (temp == null) throw const FormatException('The server reply has no temperature');
  var rate = num_(j['temperature_gradient']) ?? num_(j['gradient']);
  if (rate == null) {
    // not sent: measure it over the last 10 s
    final old = past.where((s) => x - s.x <= 11).firstOrNull;
    rate = old != null && x - old.x >= 8 ? (temp - old.temp) / (x - old.x) : 0;
  }
  final volts = num_(j['voltage']) ?? 0;
  final amps = num_(j['current']) ?? 0;
  var risk = num_(j['risk_probability']) ?? num_(j['risk']) ?? 0;
  if (risk > 1) risk /= 100;
  final server = j['status'] == 'critical' ? Level.critical : j['status'] == 'warning' ? Level.warning : Level.normal;
  final check = Check.read(j['check']);
  final (level, reason) = judge(temp, rate, risk, server, check);
  final minutes = num_(j['time_to_critical_min']) ?? num_(j['time_to_critical']);
  final rs = j['risk_source'];
  return Sample(
    x: x,
    temp: temp,
    rate: rate,
    volts: volts,
    amps: amps,
    risk: _clamp(risk),
    ambient: num_(j['ambient_temperature']) ?? num_(j['ambient_temp']),
    watts: num_(j['power']) ?? volts * amps,
    heat: num_(j['heat_generation']),
    soc: volts < 5 ? null : num_(j['soc']),
    toCritical: level == Level.critical
        ? 0
        : level == Level.normal
            ? null
            : minutes != null && minutes <= 60 && rate > 0
                ? minutes * 60
                : timeLeft(temp, rate),
    riskFrom: check?.phase == 'done' && check?.verdict != 'unsure'
        ? 'Battery check-up'
        : rs == 'ai'
            ? 'AI model'
            : rs == 'warming up'
                ? 'AI is warming up'
                : rs == 'rules'
                    ? 'Fixed limits only'
                    : 'From the server',
    charging: j['charging'] == true,
    check: check,
    ride: j['ride'] is String ? j['ride'] as String : null,
    trip: num_(j['trip']),
    km: num_(j['km']),
    kmh: num_(j['kmh']),
    t: num_(j['t']),
    level: level,
    reason: reason,
  );
}

/// A saved ride from the MATLAB model, scored by the AI in advance (model/score_rides.py).
class RideData {
  final Map<String, List<double>> v;
  final List<List<dynamic>?>? check;
  RideData(this.v, this.check);
  int get length => v['t']!.length;

  factory RideData.parse(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    final v = <String, List<double>>{};
    for (final k in ['t', 'temp', 'rate', 'ambient', 'volts', 'amps', 'watts', 'heat', 'soc', 'risk']) {
      v[k] = (j[k] as List).map((e) => (e as num?)?.toDouble() ?? 0).toList();
    }
    final c = (j['check'] as List?)?.map((e) => e as List<dynamic>?).toList();
    return RideData(v, c);
  }

  Sample at(int k) {
    final temp = v['temp']![k], rate = v['rate']![k], risk = v['risk']![k];
    final c = check != null && k < check!.length ? check![k] : null;
    final ch = c == null ? null : Check(c[0] as String, (c[1] as num).round(), num_(c[2]), num_(c[3]), c[4] as String);
    final (level, reason) = judge(temp, rate, risk, risk >= 0.7 ? Level.critical : Level.normal, ch);
    return Sample(
      x: v['t']![k],
      temp: temp,
      rate: rate,
      ambient: v['ambient']![k],
      volts: v['volts']![k],
      amps: v['amps']![k],
      watts: v['watts']![k],
      heat: v['heat']![k],
      soc: v['soc']![k],
      risk: risk,
      toCritical: level == Level.critical ? 0 : level == Level.normal ? null : timeLeft(temp, rate),
      riskFrom: ch?.phase == 'done' ? 'Battery check-up' : k < 29 ? 'AI is warming up' : 'AI model',
      check: ch,
      t: v['t']![k],
      level: level,
      reason: reason,
    );
  }
}

const _keep = 1200;
const _rank = {Level.normal: 0, Level.warning: 1, Level.critical: 2};

/// Readings from the server (ESP32 or MATLAB) or from a saved ride, and the alerts they raise.
class Telemetry extends ChangeNotifier {
  final SettingsStore store;
  Telemetry(this.store) {
    store.addListener(_settingsChanged);
    _source = store.value.source;
    _server = store.value.server;
    _restart();
    _watchSenders();
  }

  List<Sample> samples = [];
  Link link = Link.connecting;
  String problem = '';
  Playing playing = const Playing('city', 1, 0, 0, false);
  List<AlertEvent> events = [];
  AlertEvent? popup;
  bool sendingHardware = false, sendingMatlab = false;
  List<RideInfo> rides = [];

  Sample? get latest => samples.isEmpty ? null : samples.last;

  late Source _source;
  late String _server;
  Level _previous = Level.normal;
  final _lastPopup = {Level.warning: 0, Level.critical: 0};
  int _generation = 0;
  Timer? _timer, _sendersTimer;
  bool _disposed = false;

  void _settingsChanged() {
    final s = store.value;
    if (s.source != _source || s.server != _server) {
      final serverChanged = s.server != _server;
      _source = s.source;
      _server = s.server;
      _restart();
      if (serverChanged) _watchSenders();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _notice(Sample s, bool simulated) {
    final before = _previous;
    _previous = s.level;
    if (s.level == before) return;
    if (s.level == Level.normal) popup = null;
    final now = DateTime.now();
    final event = AlertEvent(now.microsecondsSinceEpoch, now, s.level, s.reason, s.temp, s.rate, simulated);
    events = [event, ...events].take(50).toList();
    if (s.level != Level.normal && _rank[s.level]! > _rank[before]!) {
      final ms = now.millisecondsSinceEpoch;
      if (ms - _lastPopup[s.level]! < 20000) return;
      _lastPopup[s.level] = ms;
      popup = event;
      if (store.value.vibration) {
        HapticFeedback.heavyImpact();
        if (s.level == Level.critical) Future.delayed(const Duration(milliseconds: 420), HapticFeedback.heavyImpact);
      }
      if (store.value.sound) {
        for (var i = 0; i < (s.level == Level.critical ? 3 : 1); i++) {
          Future.delayed(Duration(milliseconds: 280 * i), () => SystemSound.play(SystemSoundType.alert));
        }
      }
    }
  }

  void closePopup() {
    popup = null;
    _notify();
  }

  void _reset() {
    samples = [];
    popup = null;
    problem = '';
    _previous = Level.normal;
    _lastPopup[Level.warning] = 0;
    _lastPopup[Level.critical] = 0;
  }

  void _restart() {
    _generation++;
    _timer?.cancel();
    _reset();
    link = Link.connecting;
    if (_source == Source.sim) {
      _playSaved(_generation);
    } else {
      _pollServer(_generation);
    }
    _notify();
  }

  /// Plays a saved ride. speed: how many ride-seconds per real second.
  void play(String id, {double speed = 1, int from = 0, bool loop = false}) {
    playing = Playing(id, speed, from, playing.run + 1, loop);
    if (_source == Source.sim) _restart();
  }

  // Live readings, through the server: from the ESP32 or from MATLAB
  Future<void> _pollServer(int gen) async {
    final channel = _source == Source.matlab ? 'matlab' : 'hardware';
    final silent = _source == Source.matlab
        ? 'The ${Names.model} is not running. In MATLAB, run stream_to_website or ride_from_website.'
        : 'The server is on, but the ${Names.hardware} is not sending readings.';
    final server = _server;
    if (server.isEmpty) {
      link = Link.offline;
      problem = 'Add the server address in Settings.';
      return;
    }
    if (isBlocked(server)) {
      link = Link.offline;
      problem = 'This page is secure, so the server address must start with https.';
      return;
    }
    Object? stamp;
    var lastNew = DateTime.now().millisecondsSinceEpoch;
    final history = <Sample>[];
    while (gen == _generation && !_disposed) {
      try {
        final res = await http.get(Uri.parse('${serverUrl(server)}/api/latest?source=$channel'),
            headers: server.contains('ngrok') ? {'ngrok-skip-browser-warning': '1'} : null).timeout(const Duration(seconds: 3));
        if (res.statusCode >= 400) throw HttpError('The server answered with error ${res.statusCode}.');
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        if (gen != _generation) return;
        if (j['problem'] is String) {
          link = Link.offline;
          problem = j['problem'] as String;
          _notify();
        } else {
          // The server keeps its last reading after the sender stops. Skip repeats and old ones.
          final old = (num_(j['age_s']) ?? 0) > 5 || (channel == 'matlab' && j['source'] != 'matlab');
          final now = DateTime.now().millisecondsSinceEpoch;
          if (!old && num_(j['temperature']) != null && (!j.containsKey('timestamp') || j['timestamp'] != stamp)) {
            stamp = j['timestamp'];
            final s = fromServer(j, now / 1000, history);
            history.add(s);
            if (history.length > _keep) history.removeAt(0);
            lastNew = now;
            samples = List.of(history);
            link = Link.live;
            problem = '';
            _notice(s, channel == 'matlab');
            _notify();
          } else if (now - lastNew > 5000) {
            link = Link.offline;
            problem = silent;
            _notify();
          }
        }
      } catch (err) {
        if (gen != _generation) return;
        if (DateTime.now().millisecondsSinceEpoch - lastNew > 5000 || history.isEmpty) {
          link = Link.offline;
          problem = err is HttpError ? err.message : 'Cannot reach the server.';
          _notify();
        }
      }
      await Future.delayed(const Duration(seconds: 1));
    }
  }

  // Simulated ride, from the MATLAB model
  Future<void> _playSaved(int gen) async {
    final p = playing;
    try {
      final d = RideData.parse(await rootBundle.loadString('assets/rides/${p.id}.json'));
      if (gen != _generation) return;
      var k = p.from;
      final history = <Sample>[for (var i = (k - 120).clamp(0, k); i < k; i++) d.at(i)];
      void step() {
        final s = d.at(k);
        history.add(s);
        samples = List.of(history);
        link = Link.sim;
        _notice(s, true);
        k++;
        if (k >= d.length) {
          if (p.id != 'city' && !p.loop) {
            _timer?.cancel();
          } else {
            k = 0; // the normal ride repeats, and any ride on the Trip page
            history.clear();
          }
        }
        _notify();
      }

      step();
      _timer = Timer.periodic(Duration(microseconds: (1e6 / p.speed).round()), (_) => step());
    } catch (_) {
      if (gen != _generation) return;
      link = Link.offline;
      problem = 'Could not load the simulated ride.';
      _notify();
    }
  }

  Future<void> loadRides() async {
    final j = jsonDecode(await rootBundle.loadString('assets/rides_index.json')) as List;
    rides = [for (final r in j) RideInfo(r['id'], r['name'], r['note'], (r['peak'] as num).toDouble())];
    _notify();
  }

  /// Which senders are sending right now, for the dots on the source switch.
  void _watchSenders() {
    _sendersTimer?.cancel();
    sendingHardware = sendingMatlab = false;
    final server = _server;
    if (server.isEmpty || isBlocked(server)) return;
    Future<void> look() async {
      try {
        final r = await http.get(Uri.parse('${serverUrl(server)}/api/sources')).timeout(const Duration(seconds: 4));
        if (r.statusCode >= 400) throw Exception();
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        if (server != _server) return;
        sendingHardware = j['hardware'] == true;
        sendingMatlab = j['matlab'] == true;
      } catch (_) {
        if (server != _server) return;
        sendingHardware = sendingMatlab = false;
      }
      _notify();
    }

    look();
    _sendersTimer = Timer.periodic(const Duration(seconds: 4), (_) => look());
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    _sendersTimer?.cancel();
    store.removeListener(_settingsChanged);
    super.dispose();
  }
}

class HttpError implements Exception {
  final String message;
  HttpError(this.message);
}

class Copy {
  final String title, detail, action;
  const Copy(this.title, this.detail, this.action);
}

const copy = {
  Reason.ok: Copy('Battery healthy', 'Temperature is in the safe range', 'No action needed'),
  Reason.ai: Copy('Early warning', 'The AI sees unusual battery behaviour', 'Slow down and check'),
  Reason.checking: Copy('Checking the battery', 'Finding out why it is hot', 'Please wait'),
  Reason.fault: Copy('Cell fault found', 'It keeps heating with the load off', 'Stop and step away'),
  Reason.hard: Copy('Hot from hard riding', 'No cell fault found', 'Rest, then ride gently'),
  Reason.blocked: Copy('Cooling is blocked', 'The fan is not cooling it', 'Stop and clear the vents'),
  Reason.fast: Copy('Heating too fast', 'Rising faster than any normal ride', 'Slow down and pull over'),
  Reason.hot: Copy('Battery hot', 'Above 45 °C', 'Ease off and let it cool'),
  Reason.risk: Copy('High fire risk', 'Hot, and behaving abnormally', 'Stop when it is safe'),
  Reason.critical: Copy('Battery overheating', 'Above the 60 °C limit', 'Stop and step away'),
};

String formatLeft(double? s) {
  if (s == null) return 'Clear';
  if (s <= 0) return 'Now';
  return s < 120 ? '${s.round()} s' : '${(s / 60).round()} min';
}
