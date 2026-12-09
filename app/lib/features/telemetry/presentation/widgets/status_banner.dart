import 'package:flutter/material.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/status_ui.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../domain/entities/telemetry.dart';

/// Glassmorphic + Neumorphic full-width status card: extruded icon orb + status + line.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.status,
    this.charging = false,
    this.calibrating = false,
  });

  final SafetyStatus status;
  final bool charging;
  final bool calibrating;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final color = status.color;
    final strong = status == SafetyStatus.warning || status == SafetyStatus.critical;
    final orbSize = r.s(46);

    return VCard(
      radius: 20,
      borderColor: color.withOpacity(strong ? 0.9 : 0.55),
      color: Color.alphaBlend(color.withOpacity(strong ? 0.18 : 0.08), c.glassFill),
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: r.compact ? 12 : 15),
      child: Row(children: [
        NeuPill(
          padding: EdgeInsets.zero,
          borderColor: color.withOpacity(0.5),
          child: SizedBox(
            width: orbSize,
            height: orbSize,
            child: Icon(status.icon, color: color, size: r.s(25)),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: captionStyle(c.text, size: r.s(22), weight: FontWeight.w800, letterSpacing: 0.6),
            ),
            const SizedBox(height: 2),
            Text(
              status.line(charging: charging, calibrating: calibrating),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: captionStyle(c.text.withOpacity(0.85), size: 13.5, weight: FontWeight.w500),
            ),
          ]),
        ),
      ]),
    );
  }
}
