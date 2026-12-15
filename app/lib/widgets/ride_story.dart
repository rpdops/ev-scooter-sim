import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings.dart';
import '../telemetry.dart';
import '../theme.dart';

/// Something that happened on the ride: the battery's level went up, or the rider acted on it.
class RideEvent {
  final double km;
  final String tone, text;
  const RideEvent(this.km, this.tone, this.text);
}

/// What the planned speed would have done, worked out in MATLAB when the rider slowed down.
class WhatIf {
  final bool hits;
  final double value; // km where it hits 60 C, or the peak temperature
  const WhatIf(this.hits, this.value);
}

const advised = 25; // km/h the rider slows to after a warning (SLOW in matlab/scooter_live.m)

/// Reads the endings scooter_live adds to the ride name: "slowed", "pulled over", "else 60 C at 3.4 km".
(String, WhatIf?) readRide(String? name) {
  final parts = (name ?? '').split(' · ');
  final action = parts.contains('pulled over') ? 'pulled' : parts.contains('slowed') ? 'slowed' : '';
  WhatIf? whatIf;
  for (final p in parts) {
    final hit = RegExp(r'^else 60 C at ([\d.]+) km$').firstMatch(p);
    final miss = RegExp(r'^else peak ([\d.]+) C$').firstMatch(p);
    if (hit != null) whatIf = WhatIf(true, double.parse(hit[1]!));
    if (miss != null) whatIf = WhatIf(false, double.parse(miss[1]!));
  }
  return (action, whatIf);
}

/// On the map during a ride: how fast, why, how close to critical, and what the planned speed would have done.
class RideStory extends StatelessWidget {
  final double kmh;
  final int planned;
  final String action, tone;
  final double? temp, peak;
  final WhatIf? whatIf;
  final List<RideEvent> events;
  final bool fahrenheit;
  const RideStory(
      {super.key,
      required this.kmh,
      required this.planned,
      required this.action,
      required this.tone,
      this.temp,
      this.peak,
      this.whatIf,
      required this.events,
      required this.fahrenheit});

  @override
  Widget build(BuildContext context) {
    final unit = fahrenheit ? '°F' : '°C';
    String deg(double c) => '${showTemp(c, fahrenheit)} $unit';
    final gap = temp == null ? null : (Limits.critical - temp!) * (fahrenheit ? 1.8 : 1);
    final doing = action == 'pulled'
        ? 'Pulled over: the battery is critical'
        : action == 'slowed'
            ? 'Slowed to $advised km/h: the battery warned'
            : tone == 'critical'
                ? 'Battery critical'
                : tone == 'warning'
                    ? 'Battery warning'
                    : 'Riding at the planned speed';
    final doingTone = action == 'pulled' ? 'critical' : action == 'slowed' ? 'warning' : tone;
    final kept = action == 'slowed' && (whatIf?.hits ?? false) && tone != 'critical';
    final barTone = temp == null ? C.green : temp! >= Limits.critical ? C.red : temp! >= Limits.warm ? C.amber : C.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: const Color(0xEB090D11), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230),
            child: AspectRatio(
              aspectRatio: 200 / 112,
              child: Semantics(
                label: '${kmh.round()} km/h, planned $planned${action == 'slowed' ? ', slowed to $advised' : ''}',
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: kmh),
                  duration: const Duration(milliseconds: 600),
                  builder: (_, v, __) => CustomPaint(painter: _SpeedPainter(v, planned, action == 'slowed' ? advised : null, toneOf(tone))),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(doing, style: head(15, color: toneOf(doingTone), height: 1.3)),
        if (temp != null && gap != null) ...[
          const SizedBox(height: 10),
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
            Text(deg(temp!), style: head(18)),
            Text('${gap > 0 ? '${gap.toStringAsFixed(1)} $unit below critical' : 'Above the critical limit'}${peak != null ? ' · peak ${deg(peak!)}' : ''}',
                style: body(13, color: C.soft)),
          ]),
          const SizedBox(height: 4),
          Tooltip(
            message: '25 to 60 °C. Amber mark: 45 °C warning. Red end: 60 °C critical.',
            child: SizedBox(
              height: 12,
              child: CustomPaint(painter: _HeatBar(((temp! - 25) / (Limits.critical - 25)).clamp(0.0, 1.0), barTone)),
            ),
          ),
        ],
        if (whatIf != null) ...[
          const SizedBox(height: 10),
          Text(
            'At the planned $planned km/h: ${whatIf!.hits ? 'critical, ${showTemp(Limits.critical, fahrenheit, 0)} $unit, at ${whatIf!.value.toStringAsFixed(1)} km' : 'peak ${deg(whatIf!.value)}, never critical'}',
            style: body(13.5, color: whatIf!.hits ? C.red : C.soft),
          ),
        ],
        if (kept) ...[const SizedBox(height: 10), Text('Slowing down is keeping it out of critical.', style: body(13.5, color: C.green))],
        if (events.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Divider(height: 1, color: C.line),
          const SizedBox(height: 8),
          for (final e in events.sublist(math.max(0, events.length - 4)))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                SizedBox(width: 58, child: Text('${e.km.toStringAsFixed(1)} km', style: body(13, color: C.muted))),
                Expanded(child: Text(e.text, style: body(13, color: e.tone == 'normal' ? C.soft : toneOf(e.tone)))),
              ]),
            ),
        ],
      ]),
    );
  }
}

class _HeatBar extends CustomPainter {
  final double to;
  final Color color;
  _HeatBar(this.to, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final track = RRect.fromLTRBR(0, y - 3, size.width, y + 3, const Radius.circular(3));
    canvas.drawRRect(track, Paint()..color = C.surface3);
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawRect(Rect.fromLTRB(0, y - 3, size.width * to, y + 3), Paint()..color = color);
    canvas.restore();
    final mark = Paint()..strokeWidth = 2;
    canvas.drawLine(Offset(size.width * 0.57, 0), Offset(size.width * 0.57, size.height), mark..color = C.amber);
    canvas.drawLine(Offset(size.width - 1, 0), Offset(size.width - 1, size.height), mark..color = C.red);
  }

  @override
  bool shouldRepaint(covariant _HeatBar old) => old.to != to || old.color != color;
}

/// Half-circle speedometer. White tick: the speed picked on the Trip page. Amber tick: the speed the warning asked for.
class _SpeedPainter extends CustomPainter {
  final double kmh;
  final int planned;
  final int? advisedKmh;
  final Color tone;
  _SpeedPainter(this.kmh, this.planned, this.advisedKmh, this.tone);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    final top = math.max(60, ((planned + 10) / 10).ceil() * 10).toDouble();
    const r = 80.0, cx = 100.0, cy = 96.0;
    Offset at(double v, [double radius = r]) {
      final a = math.pi * (1 - (v / top).clamp(0.0, 1.0));
      return Offset(cx + radius * math.cos(a), cy - radius * math.sin(a));
    }

    final rect = Rect.fromCircle(center: const Offset(cx, cy), radius: r);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, stroke(C.surface3, 12));
    if (kmh > 0.5) canvas.drawArc(rect, math.pi, math.pi * (kmh / top).clamp(0.0, 1.0), false, stroke(tone, 12));
    void tick(double v, Color c) => canvas.drawLine(at(v, r - 13), at(v, r + 9), stroke(c, 3));
    tick(planned.toDouble(), C.text);
    if (advisedKmh != null) tick(advisedKmh!.toDouble(), C.amber);

    void text(String s, TextStyle style, double y) {
      final tp = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, y - tp.height * 0.8));
    }

    text('${kmh.round()}', head(34), cy - 14);
    text('km/h · planned $planned${advisedKmh != null ? ' · now $advisedKmh max' : ''}', body(10.5, color: C.soft), cy + 6);
  }

  @override
  bool shouldRepaint(covariant _SpeedPainter old) => true;
}
