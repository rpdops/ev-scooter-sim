import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/text_styles.dart';
import '../../core/theme/voltra_colors.dart';
import '../../core/utils/responsive.dart';
import '../../features/telemetry/presentation/providers/telemetry_provider.dart';
import 'v_card.dart';

/// Tactile neumorphic pill with status dot + word (Live / Calibrating / Offline).
class ConnectionIndicator extends StatelessWidget {
  const ConnectionIndicator({super.key, this.showUpdated = true});
  final bool showUpdated;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final tp = context.watch<TelemetryProvider>();
    final (label, color) = switch (tp.link) {
      LinkState.live when tp.isDemoAvailable => ('Demo', VoltraColors.accent),
      LinkState.live => ('Live', VoltraColors.normal),
      LinkState.calibrating => ('Calibrating', VoltraColors.accent),
      LinkState.loading => ('Connecting', VoltraColors.offline),
      _ => ('Offline', VoltraColors.offline),
    };
    String updated = '';
    final t = tp.latest;
    if (t != null) {
      final s = DateTime.now().difference(t.timestamp).inSeconds;
      updated = s < 3 ? 'Updated just now' : 'Updated ${s}s ago';
    }

    final pill = NeuPill(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withOpacity(0.55), blurRadius: 6)],
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: captionStyle(c.text, size: 12, weight: FontWeight.w700)),
      ]),
    );

    if (!showUpdated || updated.isEmpty) {
      return pill;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      pill,
      const SizedBox(height: 4),
      Text(updated, style: captionStyle(c.textSecondary, size: 10.5)),
    ]);
  }
}
