import 'package:flutter/material.dart';

import '../settings.dart';
import '../telemetry.dart';
import '../theme.dart';
import '../widgets/chart.dart';
import '../widgets/scooter.dart';
import '../widgets/ui.dart';

// Each demo starts shortly before the AI's warning.
const _demos = [('fault', 'Cell fault', 225), ('hard', 'Hard riding', 5), ('blocked', 'Blocked cooling', 30)];

/// toStringAsFixed, but never "-0.0"
String _plain(double v, int digits) {
  final s = v.toStringAsFixed(digits);
  return double.parse(s) == 0 ? (0.0).toStringAsFixed(digits) : s;
}

class HomeScreen extends StatefulWidget {
  final Telemetry tele;
  final Settings settings;
  final VoidCallback onSimulate;
  final VoidCallback toTop;
  const HomeScreen({super.key, required this.tele, required this.settings, required this.onSimulate, required this.toTop});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int minutes = 5;

  @override
  Widget build(BuildContext context) {
    final tele = widget.tele, settings = widget.settings;
    final s = tele.latest, link = tele.link;
    final off = link == Link.offline || link == Link.connecting;
    final level = s?.level ?? Level.normal;
    final tone = off ? C.muted : toneOf(level.name);
    final cp = copy[s?.reason ?? Reason.ok]!;
    final unit = settings.unit, f = settings.fahrenheit;
    String temp(double c, [int d = 1]) => showTemp(c, f, d);
    final rateScale = f ? 1.8 : 1.0;
    final demoOn = link == Link.sim && _demos.any((d) => d.$1 == tele.playing.id);
    final heading = link == Link.connecting ? 'Connecting' : link == Link.offline ? 'Not connected' : cp.title;
    final detail = link == Link.offline ? tele.problem : link == Link.connecting ? 'Looking for battery data' : cp.detail;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final desk = MediaQuery.sizeOf(context).width >= 1000;

    final status = StatusCard(
      tone: tone,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(14)),
          child: VIcon(off ? 'offline' : level == Level.normal ? 'bolt' : 'alert', size: 24, color: const Color(0xFF07140C)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(heading, style: head(24, height: 1.15)),
            const SizedBox(height: 4),
            Text(detail, style: body(15, color: C.soft)),
            if (!off && !wide) ...[const SizedBox(height: 4), Text(cp.action, style: body(15, weight: FontWeight.w600, color: tone))],
          ]),
        ),
        if (!off && wide) Text(cp.action, style: body(17, weight: FontWeight.w600, color: tone)),
      ]),
    );

    final hero = VCard(
      gradient: const LinearGradient(colors: [Color(0xFF131C24), Color(0xFF080C10)], stops: [0, 0.75], begin: Alignment.topLeft, end: Alignment.bottomRight),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: s?.soc == null ? '--' : '${s!.soc!.round()}', style: head(52, weight: FontWeight.w700, spacing: -2, height: 1)),
          if (s?.soc != null) TextSpan(text: '%', style: head(22, color: C.muted)),
        ])),
        const SizedBox(height: 2),
        Text(s != null && s.soc == null ? 'No battery connected' : 'Battery charge', style: body(15, color: C.soft)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            width: 130,
            height: 5,
            child: LinearProgressIndicator(value: ((s?.soc ?? 0) / 100).clamp(0, 1), color: C.green, backgroundColor: C.surface3),
          ),
        ),
        Center(child: Scooter(tone: tone, pulse: !off && level == Level.critical)),
        const Divider(color: C.line, height: 1),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Fact('Voltage', s == null ? '--' : '${s.volts.toStringAsFixed(1)} V')),
          Expanded(child: Fact('Current', s == null ? '--' : '${_plain(s.amps, 1)} A')),
          Expanded(child: Fact('Power', s == null ? '--' : '${_plain(s.watts, 0)} W')),
        ]),
      ]),
    );

    final risk = VCard(
      child: Column(children: [
        Row(children: [
          Expanded(child: Text('Fire risk', style: head(15))),
          Text(s?.riskFrom ?? '', style: body(13, color: C.muted)),
        ]),
        const SizedBox(height: 10),
        RiskGauge(risk: s?.risk ?? 0, empty: s == null),
      ]),
    );

    Widget tile(String title, String value, String small, String note, Color? warn) => VCard(
          padding: const EdgeInsets.all(16),
          border: warn?.withValues(alpha: 0.45),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: head(14, color: C.muted)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(TextSpan(children: [
                TextSpan(text: value, style: head(32, weight: FontWeight.w700, color: warn ?? C.text, spacing: -0.6)),
                if (small.isNotEmpty) TextSpan(text: ' $small', style: head(15, color: C.muted)),
              ])),
            ),
            const SizedBox(height: 2),
            Text(note, style: body(13, color: C.muted)),
          ]),
        );

    final t1 = tile('Cell temperature', s == null ? '--' : temp(s.temp), unit,
        s?.ambient != null ? 'Air is ${temp(s!.ambient!, 0)} $unit' : 'Limit ${temp(Limits.critical, 0)} $unit',
        s != null && s.temp >= Limits.warm ? toneOf(level.name) : null);
    final t2 = tile('Rate of rise', s == null ? '--' : _plain(s.rate * rateScale, 2), '$unit/s',
        'Alert at ${(Limits.rate * rateScale).toStringAsFixed(2)}', s != null && s.rate >= Limits.rate ? C.amber : null);
    final t3 = tile(
        'Time to ${temp(Limits.critical, 0)} $unit',
        s == null ? '--' : formatLeft(s.toCritical),
        '',
        s == null
            ? 'No readings yet'
            : s.toCritical == null
                ? 'No danger expected'
                : s.toCritical == 0
                    ? 'Act immediately'
                    : 'At this rate',
        s?.toCritical != null ? toneOf(level.name) : null);
    final tiles = desk || !wide
        ? Column(children: [
            IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: t1), const SizedBox(width: 12), Expanded(child: t2)])),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: t3),
          ])
        : IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: t1),
              const SizedBox(width: 12),
              Expanded(child: t2),
              const SizedBox(width: 12),
              Expanded(child: t3),
            ]),
          );

    final samples = tele.samples;
    final c1 = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Cell temperature, $unit', style: body(14, color: C.soft)),
      const SizedBox(height: 4),
      LiveChart(
        label: 'Cell temperature',
        seconds: minutes * 60.0,
        min: toUnit(20, f),
        max: toUnit(70, f),
        format: (v) => v.toStringAsFixed(0),
        points: [for (final p in samples) Offset(p.x, toUnit(p.temp, f))],
        lines: [ChartLine(toUnit(Limits.warm, f), 'Warning', C.amber), ChartLine(toUnit(Limits.critical, f), 'Critical', C.red)],
      ),
    ]);
    final c2 = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Rate of rise, $unit per second', style: body(14, color: C.soft)),
      const SizedBox(height: 4),
      LiveChart(
        label: 'Rate of rise',
        seconds: minutes * 60.0,
        min: 0,
        max: 0.2 * rateScale,
        format: (v) => v.toStringAsFixed(2),
        points: [for (final p in samples) Offset(p.x, p.rate * rateScale)],
        lines: [ChartLine(Limits.rate * rateScale, 'Early warning', C.amber)],
      ),
    ]);
    final trend = VCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Live trend', style: head(15))),
          SizedBox(
            width: 230,
            child: Choice<int>(
              options: const [(1, '1 min', false), (5, '5 min', false), (10, '10 min', false)],
              value: minutes,
              onChanged: (m) => setState(() => minutes = m),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: c1), const SizedBox(width: 20), Expanded(child: c2)])
        else ...[c1, const SizedBox(height: 20), c2],
      ]),
    );

    final demos = link == Link.sim
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(demoOn ? 'Simulated problem' : 'Simulate a problem', style: head(15)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (id, name, from) in _demos)
                SecondaryButton(
                  label: name,
                  pressed: demoOn && tele.playing.id == id,
                  onPressed: () {
                    tele.play(id, speed: 5, from: from);
                    widget.toTop();
                  },
                ),
              if (demoOn) PrimaryButton(label: 'Back to the normal ride', compact: true, onPressed: () => tele.play('city')),
            ]),
          ])
        : null;

    final lead = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      status,
      if (link == Link.offline && settings.source != Source.sim) ...[
        const SizedBox(height: 12),
        Align(
          alignment: desk ? Alignment.centerLeft : Alignment.center,
          child: SizedBox(
            width: desk ? null : double.infinity,
            child: PrimaryButton(label: 'Play a saved ride', icon: 'play', onPressed: widget.onSimulate),
          ),
        ),
      ],
      if (!off && s?.check != null) ...[const SizedBox(height: 12), CheckCard(check: s!.check!, rateScale: rateScale, unit: unit)],
    ]);

    Widget faded(Widget w) => AnimatedOpacity(opacity: off ? 0.5 : 1, duration: const Duration(milliseconds: 300), child: w);
    final gap = SizedBox(height: desk ? 16 : 12);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      lead,
      gap,
      if (desk)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 135, child: faded(hero)),
          const SizedBox(width: 16),
          Expanded(flex: 100, child: Column(children: [faded(risk), gap, faded(tiles)])),
        ])
      else ...[faded(hero), gap, faded(risk), gap, faded(tiles)],
      gap,
      faded(trend),
      if (demos != null) ...[gap, demos],
    ]);
  }
}

/// The two steps of the battery check-up, and what they found.
class CheckCard extends StatelessWidget {
  final Check check;
  final double rateScale;
  final String unit;
  const CheckCard({super.key, required this.check, required this.rateScale, required this.unit});

  static const _tone = {'none': 'normal', 'cell_fault': 'critical', 'hard_use': 'normal', 'blocked': 'warning', 'unsure': 'warning'};
  static const _result = {'none': '', 'cell_fault': 'Cell fault', 'hard_use': 'No cell fault', 'blocked': 'Cooling blocked', 'unsure': 'Test did not work'};

  @override
  Widget build(BuildContext context) {
    final c = check;
    final tone = toneOf(_tone[c.verdict] ?? 'warning');
    final first = c.phase == 'load_off' ? 'now' : 'done';
    final second = c.phase == 'load_off'
        ? 'wait'
        : c.phase == 'fan_on'
            ? 'now'
            : c.verdict == 'hard_use' || c.verdict == 'blocked'
                ? 'done'
                : 'wait';
    final heat = c.heating == null
        ? 'Not finished'
        : c.heating! > 0.012
            ? 'Yes, ${(c.heating! * rateScale).toStringAsFixed(2)} $unit per second'
            : 'No';
    final cool = c.verdict == 'blocked' ? 'No' : 'Yes';
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final s1 = _Step(1, first, 'Load off', 'Is it still heating?', heat, c.left, c.verdict == 'cell_fault', false, tone);
    final s2 = _Step(2, second, 'Fan on', 'Is it cooling down?', cool, c.left, c.verdict == 'blocked', c.phase == 'done' && second == 'wait', tone);
    return VCard(
      border: c.verdict == 'blocked' || c.verdict == 'unsure' || c.verdict == 'cell_fault' ? tone.withValues(alpha: 0.45) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Battery check-up', style: head(15))),
          if (c.phase == 'done') Text(_result[c.verdict] ?? '', style: body(15, weight: FontWeight.w700, color: tone)),
        ]),
        const SizedBox(height: 14),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: s1), const SizedBox(width: 28), Expanded(child: s2)])
        else ...[s1, const SizedBox(height: 16), s2],
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  final int n, left;
  final String state, title, question, answer;
  final bool bad, skipped;
  final Color tone;
  const _Step(this.n, this.state, this.title, this.question, this.answer, this.left, this.bad, this.skipped, this.tone);

  @override
  Widget build(BuildContext context) {
    final done = state == 'done';
    final circle = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bad ? tone : done ? C.green : C.surface3,
        border: state == 'now' ? Border.all(color: C.blue, width: 2) : null,
      ),
      child: Text('$n', style: head(15, color: done || bad ? const Color(0xFF07140C) : C.soft)),
    );
    return Opacity(
      opacity: state == 'wait' ? 0.55 : 1,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          circle,
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: head(16)),
              Text.rich(TextSpan(children: [
                TextSpan(text: '$question ', style: body(15, color: C.soft)),
                TextSpan(
                    text: done ? answer : state == 'now' ? '$left s left' : skipped ? 'Not needed' : '',
                    style: body(15, weight: FontWeight.w600)),
              ])),
            ]),
          ),
        ]),
        if (state == 'now') ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: (1 - left / 60).clamp(0, 1), minHeight: 4, color: C.blue, backgroundColor: C.surface3),
          ),
        ],
      ]),
    );
  }
}
