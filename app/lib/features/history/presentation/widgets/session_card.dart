import 'package:flutter/material.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/charging_session.dart';

class SessionCard extends StatelessWidget {
  const SessionCard({super.key, required this.session, required this.settings, required this.onTap});

  final ChargingSession session;
  final SettingsProvider settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final s = session;
    return VCard(
      onTap: onTap,
      borderColor: s.hadCritical ? VoltraColors.critical : (s.hadWarning ? VoltraColors.warning : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(Fmt.dateTime(s.start), style: captionStyle(c.text, size: 15, weight: FontWeight.w700))),
          if (s.hadIncident)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(s.hadCritical ? Icons.local_fire_department_rounded : Icons.warning_amber_rounded,
                  size: 16, color: s.hadCritical ? VoltraColors.critical : VoltraColors.warning),
              const SizedBox(width: 4),
              Text(s.hadCritical ? 'Critical' : 'Warning',
                  style: captionStyle(c.text, size: 12, weight: FontWeight.w700)),
            ])
          else
            Icon(Icons.chevron_right_rounded, color: c.textSecondary),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Text('${s.startSoc.round()}%', style: numStyle(22, c.text)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.arrow_forward_rounded, size: 18, color: c.textSecondary),
          ),
          Text('${s.endSoc.round()}%', style: numStyle(22, c.text)),
        ]),
        const SizedBox(height: 10),
        _RangeBar(from: s.startSoc, to: s.endSoc),
        const SizedBox(height: 12),
        Wrap(spacing: 16, runSpacing: 6, children: [
          _Meta(Icons.schedule_rounded, Fmt.duration(s.duration)),
          _Meta(Icons.favorite_border_rounded, 'Health ${s.healthPercent.round()}%'),
          _Meta(Icons.thermostat_rounded, 'Peak ${settings.formatTemp(s.peakTemp)}'),
        ]),
      ]),
    );
  }
}

class _RangeBar extends StatelessWidget {
  const _RangeBar({required this.from, required this.to});
  final double from;
  final double to;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    // Flex-based (no LayoutBuilder) so it is safe inside IntrinsicHeight rows.
    final lo = from.clamp(0.0, 100.0).toDouble();
    final hi = to.clamp(0.0, 100.0).toDouble();
    final before = (lo * 10).round();
    final span = ((hi - lo) * 10).round() < 1 ? 1 : ((hi - lo) * 10).round();
    final after = ((100 - hi) * 10).round();
    return Container(
      height: 8,
      decoration: BoxDecoration(color: c.cardElevated, borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        if (before > 0) Spacer(flex: before),
        Expanded(
          flex: span,
          child: Container(
            decoration: BoxDecoration(color: VoltraColors.accent, borderRadius: BorderRadius.circular(8)),
          ),
        ),
        if (after > 0) Spacer(flex: after),
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: c.textSecondary),
      const SizedBox(width: 5),
      Text(text, style: captionStyle(c.textSecondary, size: 13, weight: FontWeight.w600)),
    ]);
  }
}
