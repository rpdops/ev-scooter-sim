import 'package:flutter/material.dart';

import '../settings.dart';
import '../telemetry.dart';
import '../theme.dart';
import '../widgets/ui.dart';

String _clock(DateTime t) => [t.hour, t.minute, t.second].map((v) => v.toString().padLeft(2, '0')).join(':');

class HistoryScreen extends StatelessWidget {
  final Telemetry tele;
  final Settings settings;
  final ValueChanged<String> onPlay;
  const HistoryScreen({super.key, required this.tele, required this.settings, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    String temp(double c) => '${showTemp(c, settings.fahrenheit)} ${settings.unit}';
    final alerts = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Alerts since you opened the app'),
      const SizedBox(height: 10),
      if (tele.events.isEmpty) VCard(child: Text('No alerts yet.', style: body(15, color: C.muted))),
      for (final e in tele.events) ...[
        VCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            dot(toneOf(e.level.name), 10),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.level == Level.normal ? 'Back to normal' : copy[e.reason]!.title, style: body(15, weight: FontWeight.w700)),
                Text(
                    '${temp(e.temp)}${e.level == Level.normal ? '' : ', changing ${e.rate.toStringAsFixed(2)} °C/s'}${e.simulated ? ' (simulated)' : ''}',
                    style: body(14, color: C.muted)),
              ]),
            ),
            const SizedBox(width: 14),
            Text(_clock(e.clock), style: body(14, color: C.soft)),
          ]),
        ),
        const SizedBox(height: 8),
      ],
    ]);
    final saved = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Saved rides'),
      const SizedBox(height: 10),
      for (final r in tele.rides) ...[
        Material(
          color: C.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: C.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            hoverColor: C.surface2,
            onTap: () => onPlay(r.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                Builder(builder: (_) {
                  final tone = toneOf(r.peak >= Limits.critical ? 'critical' : r.peak >= Limits.warm ? 'warning' : 'normal');
                  return Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                    child: VIcon('play', size: 16, color: tone),
                  );
                }),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.name, style: body(15, weight: FontWeight.w700)),
                    Text(r.note, style: body(14, color: C.muted)),
                  ]),
                ),
                const SizedBox(width: 14),
                Text('Peak ${temp(r.peak)}', style: body(14, color: C.soft)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    ]);
    final desk = MediaQuery.sizeOf(context).width >= 1000;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('History', style: head(28, spacing: -0.5)),
      const SizedBox(height: 16),
      if (desk)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: alerts), const SizedBox(width: 28), Expanded(child: saved)])
      else ...[alerts, const SizedBox(height: 28), saved],
    ]);
  }
}
