import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../places.dart';
import '../range.dart';
import '../route_sim.dart';
import '../settings.dart';
import '../telemetry.dart';
import '../theme.dart';
import '../widgets/ride_story.dart';
import '../widgets/route_map.dart';
import '../widgets/ui.dart';

const _pace = 20.0; // the ride plays 20x faster than real time
const _parked = 'Parked, waiting for a trip'; // what ride_from_website sends between trips
const _ready = ' · Trip ready'; // scooter_live adds this to its fixed ride: it switches to a trip when one starts

/// A ride under way. matlab: MATLAB rides it in Simulink. saved: a saved recording plays while the scooter moves.
class _Ride {
  final int n;
  final String mode; // matlab or saved
  final int? id;
  final int began; // ms
  final double soc0;
  final String state; // sending, waiting, riding, done, empty, stopped, error
  final String msg;
  final double? endKm, endSec;
  const _Ride(this.n, this.mode, this.id, this.began, this.soc0, this.state, this.msg, this.endKm, [this.endSec]);
  _Ride copy({int? id, int? began, String? state, String? msg, double? endKm, double? endSec}) =>
      _Ride(n, mode, id ?? this.id, began ?? this.began, soc0, state ?? this.state, msg ?? this.msg, endKm ?? this.endKm, endSec ?? this.endSec);
}

class _Seen {
  Level level = Level.normal;
  String action = '';
  double? peak;
  WhatIf? whatIf;
}

int _now() => DateTime.now().millisecondsSinceEpoch;

/// Plan a real trip, see if the charge is enough, then let MATLAB or a saved ride ride it on the map.
class TripScreen extends StatefulWidget {
  final Telemetry tele;
  final SettingsStore store;
  final String? battery; // where the live battery comes from, or null
  const TripScreen({super.key, required this.tele, required this.store, required this.battery});
  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  Place? from, to;
  String roadState = 'none'; // none, loading, ok, error
  RoadRoute? d;
  int roadAsk = 0;
  int speed = 40;
  bool passenger = false, city = true;
  int manualKm = 25;
  _Ride? ride;
  RouteSim? route;
  final events = <({RideEvent e, LatLng? at, bool mark})>[];
  final seen = _Seen();
  double lastSec = 0, lastShare = 0;
  Timer? tripWatch, clockTick;
  late Source source = widget.store.value.source;
  int? lastSampleTrip;
  Sample? lastSeenSample;

  Sample? get latest => widget.tele.latest;
  Settings get settings => widget.store.value;
  bool get riding => ride != null && const ['sending', 'waiting', 'riding'].contains(ride!.state);

  @override
  void didUpdateWidget(TripScreen old) {
    super.didUpdateWidget(old);
    // Changing the battery source ends the ride.
    if (settings.source != source) {
      if (ride?.mode == 'matlab' && ride?.id != null) _api('/api/trip/stop', {}).catchError((_) => null);
      source = settings.source;
      _endRide();
    }
    if (latest != lastSeenSample) {
      lastSeenSample = latest;
      _noteEvents();
    }
  }

  @override
  void dispose() {
    tripWatch?.cancel();
    clockTick?.cancel();
    route?.dispose();
    super.dispose();
  }

  Future<dynamic> _api(String path, [Object? bodyJson]) async {
    final url = Uri.parse('${serverUrl(settings.server)}$path');
    final r = bodyJson == null
        ? await http.get(url).timeout(const Duration(seconds: 15))
        : await http.post(url, headers: {'content-type': 'application/json'}, body: jsonEncode(bodyJson)).timeout(const Duration(seconds: 15));
    if (r.statusCode >= 400) throw HttpError('error ${r.statusCode}');
    return jsonDecode(r.body);
  }

  void _findRoad() {
    final ask = ++roadAsk;
    if (from == null || to == null) {
      setState(() {
        roadState = 'none';
        d = null;
      });
      return;
    }
    setState(() {
      roadState = 'loading';
      d = null;
    });
    roadRoute(from!.at, to!.at).then((data) {
      if (ask != roadAsk || !mounted) return;
      setState(() {
        d = data;
        roadState = 'ok';
        city = data.carKmh < 40;
      });
    }).catchError((_) {
      if (ask == roadAsk && mounted) setState(() => roadState = 'error');
    });
  }

  // How far along the road the scooter is: 0 to 1.
  double share() {
    final r = ride, l = latest, road = d;
    if (r == null || road == null) return 0;
    if (r.endKm != null) return r.endKm! / road.km;
    if (r.mode == 'saved') return ((_now() - r.began) / 1000) * _pace * (speed / 3600) / road.km;
    if (l != null && l.trip == r.id && l.km != null) {
      final ahead = math.min(_pace, (_now() / 1000 - l.x) * _pace); // ride-seconds since this reading
      lastShare = math.max(lastShare, (l.km! + ((l.kmh ?? 0) / 3600) * ahead) / road.km);
    }
    return lastShare;
  }

  void _endRide() {
    tripWatch?.cancel();
    clockTick?.cancel();
    route?.dispose();
    route = null;
    ride = null;
  }

  void _setRide(_Ride r) {
    final before = ride;
    ride = r;
    if (before?.n != r.n) {
      route?.dispose();
      route = d == null ? null : RouteSim(d!.path, share, _pace);
    }
    final nowRiding = riding;
    if (nowRiding && clockTick == null) {
      // Saved ride: arrive when the scooter reaches the end. Redraw the clock every second.
      clockTick = Timer.periodic(const Duration(seconds: 1), (_) {
        final r = ride;
        if (r?.mode == 'saved' && d != null && share() >= 1) {
          _setRide(r!.copy(state: 'done', endKm: d!.km, endSec: (d!.km / speed) * 3600));
        }
        if (mounted) setState(() {});
      });
    } else if (!nowRiding) {
      clockTick?.cancel();
      clockTick = null;
    }
    // MATLAB: watch the trip on the server until it is ridden.
    if (r.mode == 'matlab' && nowRiding && r.id != null) {
      tripWatch ??= Timer.periodic(const Duration(seconds: 2), (_) => _lookTrip());
    } else {
      tripWatch?.cancel();
      tripWatch = null;
    }
  }

  Future<void> _lookTrip() async {
    try {
      final t = await _api('/api/trip') as Map;
      final r = ride;
      if (r == null || !mounted || d == null) return;
      final l = latest;
      _Ride next = r;
      if (t['id'] != r.id) {
        next = r.copy(state: 'stopped', msg: 'Someone started another trip, so this one ended.');
      } else if (t['status'] == 'stopped') {
        next = r.copy(
            state: 'stopped',
            msg: l?.trip == r.id && (l?.ride?.endsWith('pulled over') ?? false)
                ? 'The battery reached critical, so the scooter pulled over and stopped, as the alert said.'
                : '');
      } else if (t['status'] == 'done') {
        next = r.copy(state: 'done', endKm: d!.km, endSec: lastSec);
      } else if (t['status'] == 'empty') {
        next = r.copy(state: 'empty', endKm: (l?.trip == r.id && l?.km != null ? l!.km! / d!.km : lastShare) * d!.km, endSec: lastSec);
      } else if (t['status'] == 'riding') {
        next = r.copy(state: 'riding', msg: '');
      } else if (_now() - r.began > 12000) {
        next = r.copy(msg: 'The ${Names.model} has not picked up the trip yet. In MATLAB, run scooter_live.');
      }
      setState(() => _setRide(next));
    } catch (_) {}
  }

  // MATLAB rides: note each time the battery's level goes up, and each time the rider acts on it, with where it happened.
  void _noteEvents() {
    final r = ride, l = latest;
    if (r == null || r.mode != 'matlab' || l == null || l.trip != r.id) return;
    final (action, whatIf) = readRide(l.ride);
    final km = l.km ?? 0;
    final here = route?.here;
    seen.peak = math.max(seen.peak ?? l.temp, l.temp);
    if (whatIf != null) seen.whatIf = whatIf;
    const rank = {Level.normal: 0, Level.warning: 1, Level.critical: 2};
    if (rank[l.level]! > rank[seen.level]!) {
      seen.level = l.level;
      events.add((
        e: RideEvent(km, l.level.name, '${l.level == Level.critical ? 'Critical' : 'Warning'} at ${showTemp(l.temp, settings.fahrenheit)} ${settings.unit}'),
        at: here,
        mark: false
      ));
    }
    if (action.isNotEmpty && action != seen.action) {
      seen.action = action;
      events.add((e: RideEvent(km, action == 'pulled' ? 'critical' : 'warning', action == 'pulled' ? 'Pulled over' : 'Slowed to $advised km/h'), at: here, mark: true));
    }
  }

  void start(double charge) {
    if (d == null) return;
    final n = (ride?.n ?? 0) + 1;
    lastSec = 0;
    lastShare = 0;
    seen
      ..level = Level.normal
      ..action = ''
      ..peak = null
      ..whatIf = null;
    events.clear();
    if (source == Source.sim) {
      widget.tele.play(widget.tele.playing.id, speed: _pace, loop: true);
      setState(() => _setRide(_Ride(n, 'saved', null, _now(), charge, 'riding', '', null)));
      return;
    }
    setState(() => _setRide(_Ride(n, 'matlab', null, _now(), charge, 'sending', '', null)));
    final road = d!;
    String cut(String s) => s.length > 80 ? s.substring(0, 80) : s;
    _api('/api/trip', {
      'start': cut(from!.name),
      'end': cut(to!.name),
      'km': math.min(300, road.km),
      'speed': speed,
      'city': city,
      'passenger': passenger,
      'profile': road.profile.isNotEmpty ? road.profile : [[0, 0], [road.km, 0]],
    }).then((t) {
      if (mounted && ride?.n == n) setState(() => _setRide(ride!.copy(id: (t['id'] as num).toInt(), state: 'waiting', began: _now())));
    }).catchError((_) {
      if (mounted && ride?.n == n) setState(() => _setRide(ride!.copy(state: 'error', msg: 'Could not reach the server. Check Settings and the internet.')));
    });
  }

  void stop() {
    if (ride?.mode == 'matlab' && riding) _api('/api/trip/stop', {}).catchError((_) => null);
    if (ride?.mode == 'saved') widget.tele.play(widget.tele.playing.id);
    setState(_endRide);
  }

  @override
  Widget build(BuildContext context) {
    final l = latest;
    final hardware = source == Source.live;
    final battery = widget.battery;
    final f = settings.fahrenheit;

    // stream_to_website plays one of the 8 fixed rides: it cannot ride a road picked here. ride_from_website and scooter_live can.
    final fixedRide = source == Source.matlab && ride == null && l != null && l.trip == null && l.ride != null && l.ride != _parked && !l.ride!.endsWith(_ready)
        ? l.ride
        : null;
    final usable = !hardware && battery != null;
    final liveSoc = usable ? l?.soc : null;
    final trip = RoadTrip(km: d?.km ?? manualKm.toDouble(), ascent: d?.ascent ?? 0, descent: d?.descent ?? 0, speed: speed.toDouble(), passenger: passenger, city: city);

    // Where the scooter is, and the charge now. A saved recording is not this road, so its charge is worked out from the distance.
    final kmNow = ride != null && d != null ? math.min(d!.km, share() * d!.km) : 0.0;
    final part = d != null ? kmNow / math.max(0.01, d!.km) : 0.0;
    final soc = ride?.mode == 'saved' ? math.max(0.0, ride!.soc0 - planRoad(trip.share(part), 0).used) : liveSoc ?? ride?.soc0;
    final charge = soc ?? 0;
    final plan = planRoad(trip, charge);
    final fastest = fastestSpeed(trip, charge);
    final rest = ride != null && d != null ? planRoad(trip.share(1 - part), charge) : null;
    final finished = ride?.state == 'done';
    final empty = ride?.state == 'empty' || (ride?.mode == 'matlab' && riding && liveSoc != null && liveSoc <= 0.5);

    final verdict = rest ?? plan;
    final tone = soc == null
        ? 'off'
        : finished
            ? 'normal'
            : empty || verdict.arriveSoc < 0
                ? 'critical'
                : verdict.arriveSoc < reserve
                    ? 'warning'
                    : 'normal';
    final kmToGo = d != null ? d!.km - kmNow : trip.km;
    final title = hardware
        ? 'Trips use the ${Names.scooter} or a saved ride'
        : soc == null
            ? 'Waiting for the battery'
            : finished
                ? 'Arrived'
                : empty
                    ? 'The battery ran out'
                    : tone == 'critical'
                        ? 'Not enough charge'
                        : tone == 'warning'
                            ? 'You will only just make it'
                            : 'Yes, you will make it';
    final line = hardware
        ? 'The ${Names.hardware} stays on the bench, so it cannot ride a road. Choose ${Names.scooter} or Saved rides at the top.'
        : soc == null
            ? (source == Source.matlab ? 'Waiting for the ${Names.model}. In MATLAB, run ride_from_website.' : 'Waiting for the saved ride to load.')
            : finished
                ? 'With ${charge.round()}% left'
                : empty
                    ? 'It stopped after ${kmNow.toStringAsFixed(1)} of ${trip.km.toStringAsFixed(1)} km.'
                    : verdict.arriveSoc < 0
                        ? 'You would stop about ${math.max(1, (kmToGo - verdict.range).round())} km short. Charge to ${math.min(100, verdict.needed.ceil())}% first.'
                        : 'You arrive with about ${verdict.arriveSoc.round()}% left';

    final minutes = ((trip.km / speed) * 60).round();
    var rideSec = ride == null
        ? 0.0
        : ride!.mode == 'saved'
            ? math.min((_now() - ride!.began) / 1000 * _pace, (trip.km / speed) * 3600)
            : l?.trip == ride!.id
                ? l?.t ?? 0
                : 0.0;
    if (ride?.endSec != null) {
      rideSec = ride!.endSec!;
    } else if (riding && rideSec > lastSec) {
      lastSec = rideSec;
    }
    final marks = [
      for (final e in events)
        if (e.mark && e.at != null && e.e.tone != 'normal') Mark(e.at!, e.e.tone, e.e.text)
    ];
    final nowKmh = ride?.mode == 'saved' ? (finished ? 0.0 : speed.toDouble()) : l?.trip == ride?.id ? l?.kmh ?? 0 : 0.0;
    final matlabHere = ride?.mode == 'matlab' && l?.trip == ride?.id;

    final statusCard = StatusCard(
      tone: toneOf(hardware ? 'off' : tone),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: head(22, height: 1.15)),
            const SizedBox(height: 4),
            Text(line, style: body(15, color: C.soft)),
            if (hardware) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, children: [
                SecondaryButton(label: 'Use the ${Names.scooter}', onPressed: () => widget.store.update((s) => s.copyWith(source: Source.matlab))),
                SecondaryButton(label: 'Use a saved ride', onPressed: () => widget.store.update((s) => s.copyWith(source: Source.sim))),
              ]),
            ],
          ]),
        ),
        if (soc != null && !hardware) ...[
          const SizedBox(width: 12),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${finished || empty ? charge.round() : math.max(0, verdict.arriveSoc.round())}', style: head(36, weight: FontWeight.w700, spacing: -1)),
            TextSpan(text: finished || empty ? '% left' : '% on arrival', style: body(15, color: C.soft)),
          ])),
        ],
      ]),
    );

    final placesCard = VCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('Where to'),
        const SizedBox(height: 16),
        _Disabled(
          disabled: riding,
          child: Column(children: [
            PlaceField(
                label: 'From',
                value: from,
                near: to?.at,
                mine: true,
                onPick: (p) {
                  from = p;
                  setState(_endRide);
                  _findRoad();
                }),
            const SizedBox(height: 16),
            PlaceField(
                label: 'To',
                value: to,
                near: from?.at,
                onPick: (p) {
                  to = p;
                  setState(_endRide);
                  _findRoad();
                }),
          ]),
        ),
        if (roadState == 'loading') ...[const SizedBox(height: 16), Text('Finding the road', style: body(15, color: C.soft))],
        if (roadState == 'error') ...[
          const SizedBox(height: 16),
          Text('Could not find a road between these places. Check the internet, or set the distance below.', style: body(15, color: C.amber)),
        ],
        if (d != null) ...[
          const SizedBox(height: 16),
          const Divider(height: 1, color: C.line),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Fact('Road distance', '${d!.km.toStringAsFixed(1)} km', size: 15)),
            Expanded(child: Fact('Hills', '+${d!.ascent.round()} m / −${d!.descent.round()} m', size: 15)),
            Expanded(child: Fact('Time at $speed km/h', _clock(minutes * 60.0), size: 15)),
          ]),
        ] else ...[
          const SizedBox(height: 16),
          _Slider(
              label: from != null && to != null ? 'Distance' : 'No places yet? Distance',
              value: manualKm,
              min: 1,
              max: 180,
              text: '$manualKm km',
              onChanged: (v) => setState(() => manualKm = v)),
        ],
      ]),
    );

    final ridingCard = VCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('How you will ride'),
        const SizedBox(height: 16),
        _Disabled(
          disabled: riding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Slider(label: 'Riding speed', value: speed, min: 20, max: 80, divisions: 12, text: '$speed km/h', onChanged: (v) => setState(() => speed = v)),
            if (soc != null && ride == null) ...[
              const SizedBox(height: 8),
              Text(
                fastest == null
                    ? 'Even at 20 km/h this needs more charge.'
                    : fastest < speed
                        ? 'Slow to $fastest km/h to arrive with ${reserve.round()}% left.'
                        : fastest == 80
                            ? 'Even at 80 km/h you keep ${reserve.round()}% or more.'
                            : 'Up to $fastest km/h still leaves ${reserve.round()}%.',
                style: body(14, color: fastest == null ? C.amber : C.muted),
              ),
            ],
            const SizedBox(height: 16),
            _pair(context, [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Road', style: body(15)),
                const SizedBox(height: 8),
                Choice<bool>(options: const [(true, 'City', false), (false, 'Open road', false)], value: city, onChanged: riding ? null : (v) => setState(() => city = v)),
              ]),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Riders', style: body(15)),
                const SizedBox(height: 8),
                Choice<bool>(
                    options: const [(false, 'Just me', false), (true, 'With passenger', false)],
                    value: passenger,
                    onChanged: riding ? null : (v) => setState(() => passenger = v)),
              ]),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        const Divider(height: 1, color: C.line),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text('Battery charge', style: body(15))),
          if (soc != null) ...[
            Text('${soc.round()}%', style: head(22, weight: FontWeight.w700)),
            const SizedBox(width: 10),
            dot(C.green),
            const SizedBox(width: 6),
            Text(battery ?? '', style: body(13, weight: FontWeight.w600, color: C.green)),
          ] else
            Text(hardware ? 'Not used for trips' : 'Not connected', style: body(13, color: C.muted)),
        ]),
      ]),
    );

    final r = ride;
    final trackCard = VCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('Ride it'),
        const SizedBox(height: 16),
        if (r == null) ...[
          Text(
            hardware
                ? 'Choose ${Names.scooter} or Saved rides at the top first.'
                : d == null
                    ? 'Pick From and To first. The scooter rides the real road.'
                    : fixedRide != null
                        ? 'MATLAB is playing the fixed ride "$fixedRide" (stream_to_website), which cannot ride this road. In MATLAB, press Ctrl+C, then run scooter_live: it plays the fixed ride and rides this road when you press Start.'
                        : source == Source.matlab
                            ? 'The ${Names.model} rides this road in MATLAB Simulink, with these hills, ${_pace.round()}× faster than real time. The battery numbers are live from the model.'
                            : 'A saved recording plays while the scooter rides this road, ${_pace.round()}× faster than real time. The charge is worked out from the distance.',
            style: body(15, color: C.soft),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: PrimaryButton(
                label: 'Start ride', icon: 'route', onPressed: d == null || soc == null || fixedRide != null ? null : () => start(charge)),
          ),
        ] else ...[
          Wrap(spacing: 24, runSpacing: 10, alignment: WrapAlignment.spaceBetween, children: [
            Fact('Speed', '${nowKmh.round()} km/h', size: 16),
            Fact('Ridden', '${kmNow.toStringAsFixed(1)} km', size: 16),
            Fact('Left', '${math.max(0, kmToGo).toStringAsFixed(1)} km', size: 16),
            Fact('Ride time', _clock(rideSec), size: 16),
          ]),
          const SizedBox(height: 16),
          if (liveSoc == null && r.mode == 'matlab')
            _BatteryOff('MATLAB is getting the ${Names.model} ready.')
          else
            _BatteryNow(latest: l, battery: battery, fahrenheit: f),
          const SizedBox(height: 16),
          Text(
            [
              r.state == 'sending'
                  ? 'Sending the trip to the server.'
                  : r.state == 'waiting' && r.msg.isEmpty
                      ? 'Waiting for the ${Names.model} to start the ride.'
                      : '',
              if (r.msg.isNotEmpty) r.msg,
              if (riding && r.state == 'riding')
                route?.miss == null
                    ? 'The path tracker checks its first guess after 10 ride-seconds.'
                    : "The path tracker's guess from 10 ride-seconds ago was off by ${route!.miss!.round()} m.",
              if (r.state == 'stopped' && r.msg.isEmpty) 'The ride was stopped.',
            ].where((s) => s.isNotEmpty).join(' '),
            style: body(14, color: C.muted),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (riding)
              SecondaryButton(label: 'Stop ride', onPressed: stop)
            else ...[
              PrimaryButton(label: 'Ride again', compact: true, onPressed: d == null || soc == null ? null : () => start(charge)),
              SecondaryButton(label: 'Done', onPressed: stop),
            ],
          ]),
        ],
      ]),
    );

    final desk = MediaQuery.sizeOf(context).width >= 1000;
    final mapHeight = desk ? math.max(560.0, MediaQuery.sizeOf(context).height - 150) : math.min(MediaQuery.sizeOf(context).height * 0.52, 460.0);
    final story = r == null
        ? null
        : RideStory(
            kmh: riding ? nowKmh : 0,
            planned: speed,
            action: matlabHere ? (readRide(l!.ride).$1.isNotEmpty ? readRide(l.ride).$1 : seen.action) : seen.action,
            tone: matlabHere ? l!.level.name : 'normal',
            temp: matlabHere ? l!.temp : null,
            peak: seen.peak,
            whatIf: seen.whatIf,
            events: [for (final e in events) e.e],
            fahrenheit: f,
          );
    final mapStatus = r != null && (route?.status ?? '').isNotEmpty
        ? route!.status
        : r == null && d == null
            ? 'Choose where you are going, and the road appears here.'
            : null;
    final mapCard = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: mapHeight,
          child: Stack(children: [
            Positioned.fill(child: RouteMap(route: route, plan: d?.path, from: from?.at, to: to?.at, marks: r != null ? marks : const [])),
            if (mapStatus != null)
              Positioned(
                top: 14,
                left: 14,
                right: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(color: const Color(0xE0090D11), borderRadius: BorderRadius.circular(14)),
                  child: Text(mapStatus, style: body(15)),
                ),
              ),
            if (story != null && desk) Positioned(left: 14, bottom: 40, width: 270, child: story),
          ]),
        ),
        if (story != null && !desk) Padding(padding: const EdgeInsets.all(12), child: story),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Wrap(spacing: 18, runSpacing: 6, children: [
            const _Legend('Planned road', C.muted),
            if (r != null) ...const [_Legend('Simulated GPS', C.soft, dot: true), _Legend('Cleaned path', C.green), _Legend('Next 10 seconds', C.blue, dotted: true)],
          ]),
        ),
      ]),
    );

    const gap = SizedBox(height: 16);
    final header = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Trip', style: head(28, spacing: -0.5)),
      const SizedBox(height: 4),
      Text('Pick where you are going. We check the road, the hills and your charge, then ride it.', style: body(15, color: C.soft)),
    ]);
    final note = Text(
      'The two places go to free OpenStreetMap services to find the road and the hills. Nothing uses your live position: the ride is simulated. '
      'The estimate is for the ${Names.model}: a 3.98 kWh battery laid out like the real scooter\'s, with our own estimates for weight, drag and cooling.',
      style: body(14, color: C.muted),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      header,
      gap,
      if (desk)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 420, child: Column(children: [statusCard, gap, placesCard, gap, ridingCard, gap, trackCard])),
          const SizedBox(width: 16),
          Expanded(child: mapCard),
        ])
      else ...[statusCard, gap, placesCard, gap, mapCard, gap, ridingCard, gap, trackCard],
      gap,
      note,
    ]);
  }

  Widget _pair(BuildContext context, List<Widget> items) => LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 520
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: items[0]), const SizedBox(width: 18), Expanded(child: items[1])])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [items[0], const SizedBox(height: 18), items[1]]));
}

String _clock(double sec) {
  final m = (sec / 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

class _Disabled extends StatelessWidget {
  final bool disabled;
  final Widget child;
  const _Disabled({required this.disabled, required this.child});
  @override
  Widget build(BuildContext context) => IgnorePointer(ignoring: disabled, child: Opacity(opacity: disabled ? 0.6 : 1, child: child));
}

class _Slider extends StatelessWidget {
  final String label, text;
  final int value, min, max;
  final int? divisions;
  final ValueChanged<int> onChanged;
  const _Slider({required this.label, required this.value, required this.min, required this.max, this.divisions, required this.text, required this.onChanged});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(label, style: body(15))), Text(text, style: head(16))]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(overlayShape: SliderComponentShape.noOverlay),
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Slider(
              value: value.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: divisions ?? (max - min),
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ),
      ]);
}

class _Legend extends StatelessWidget {
  final String text;
  final Color color;
  final bool dot, dotted;
  const _Legend(this.text, this.color, {this.dot = false, this.dotted = false});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot)
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle))
        else if (dotted)
          Row(children: [for (var i = 0; i < 3; i++) Container(width: 4, height: 4, margin: const EdgeInsets.only(right: 3), color: color)])
        else
          Container(width: 18, height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 8),
        Text(text, style: body(14, color: C.soft)),
      ]);
}

class _BatteryOff extends StatelessWidget {
  final String text;
  const _BatteryOff(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: Color.alphaBlend(C.muted.withValues(alpha: 0.09), C.bg), borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: body(15, color: C.muted)),
      );
}

/// Live battery while riding: the same data as the Home screen.
class _BatteryNow extends StatelessWidget {
  final Sample? latest;
  final String? battery;
  final bool fahrenheit;
  const _BatteryNow({required this.latest, required this.battery, required this.fahrenheit});
  @override
  Widget build(BuildContext context) {
    final l = latest;
    if (battery == null || l == null) return const _BatteryOff('No live battery yet.');
    final tone = toneOf(l.level.name);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: Color.alphaBlend(tone.withValues(alpha: 0.09), C.bg), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Battery', style: body(13, color: C.muted)),
            Row(children: [dot(tone), const SizedBox(width: 6), Flexible(child: Text(copy[l.reason]!.title, style: head(15)))]),
          ]),
        ),
        Expanded(child: Fact('Temperature', '${showTemp(l.temp, fahrenheit)} ${fahrenheit ? '°F' : '°C'}', size: 15)),
        Expanded(child: Fact('From', battery!, size: 15)),
      ]),
    );
  }
}

/// A place box: type, press Enter or the search button, pick from the list. From also has "my location".
class PlaceField extends StatefulWidget {
  final String label;
  final Place? value;
  final ValueChanged<Place?> onPick;
  final LatLng? near;
  final bool mine;
  const PlaceField({super.key, required this.label, required this.value, required this.onPick, this.near, this.mine = false});
  @override
  State<PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends State<PlaceField> {
  late final text = TextEditingController(text: widget.value?.name ?? '');
  List<Place> found = [];
  String msg = '';
  int ask = 0;

  @override
  void didUpdateWidget(PlaceField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) text.text = widget.value?.name ?? '';
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void search() {
    final q = text.text.trim();
    if (q.length < 3 || q == widget.value?.name) return;
    final me = ++ask;
    setState(() {
      msg = 'Searching';
      found = [];
    });
    searchPlaces(q, widget.near).then((p) {
      if (me != ask || !mounted) return;
      setState(() {
        found = p;
        msg = p.isNotEmpty ? '' : 'Nothing found. Try a shorter name, or add the city.';
      });
    }).catchError((_) {
      if (me == ask && mounted) setState(() => msg = 'No search service answered. Check the internet and try again.');
    });
  }

  void pick(Place p) {
    widget.onPick(p);
    setState(() {
      found = [];
      msg = '';
    });
  }

  Future<void> locate() async {
    setState(() => msg = 'Finding you');
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        setState(() => msg = 'Location is blocked. Allow it in the settings.');
        return;
      }
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
      pick(Place('My location', 'From this device', LatLng(p.latitude, p.longitude)));
    } catch (_) {
      if (mounted) setState(() => msg = 'Could not find your location.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.label, style: body(13, color: C.muted)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: TextField(
              controller: text,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => search(),
              onChanged: (v) {
                if (found.isNotEmpty) setState(() => found = []);
                if (v.isEmpty) widget.onPick(null);
              },
              decoration: InputDecoration(hintText: widget.label == 'From' ? 'Start, then press Enter' : 'Destination, then press Enter'),
            ),
          ),
          const SizedBox(width: 8),
          SecondaryButton(icon: 'search', tooltip: 'Search ${widget.label}', onPressed: search),
          if (widget.mine) ...[const SizedBox(width: 8), SecondaryButton(icon: 'target', tooltip: 'Use my location', onPressed: locate)],
        ]),
        if (found.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: C.line),
              boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 36, offset: Offset(0, 16))],
            ),
            child: Column(children: [
              for (final p in found)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => pick(p),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.name, style: body(15, weight: FontWeight.w700)),
                      if (p.detail.isNotEmpty) Text(p.detail, style: body(13, color: C.muted)),
                    ]),
                  ),
                ),
            ]),
          ),
        if (msg.isNotEmpty) ...[const SizedBox(height: 6), Text(msg, style: body(14, color: C.muted))],
      ]);
}
