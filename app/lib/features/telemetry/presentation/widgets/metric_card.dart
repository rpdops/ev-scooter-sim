import 'package:flutter/material.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/skeleton.dart';
import '../../../../shared/widgets/v_card.dart';

/// Home metric card (temperature / charge / time to critical).
/// Uses a recessed neumorphic icon well + extruded glass-neumorphic card body.
class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    this.valueColor,
    this.footer,
    this.onTap,
    this.loading = false,
    this.faded = false,
    this.borderColor,
  });

  final String title;
  final IconData icon;
  final String value;
  final Color? valueColor;
  final Widget? footer;
  final VoidCallback? onTap;
  final bool loading;
  final bool faded;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    return VCard(
      onTap: loading ? null : onTap,
      borderColor: borderColor,
      padding: EdgeInsets.all(r.compact ? 12 : 15),
      child: Opacity(
        opacity: faded ? 0.45 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            NeuWell(
              radius: 9,
              padding: const EdgeInsets.all(5),
              child: Icon(icon, size: 14, color: valueColor ?? c.textSecondary),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (loading) ...[
            const Skeleton(height: 28, width: 70),
            const SizedBox(height: 10),
            const Skeleton(height: 12),
          ] else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: numStyle(r.s(28), valueColor ?? c.text)),
            ),
            if (footer != null) ...[const SizedBox(height: 8), footer!],
          ],
        ]),
      ),
    );
  }
}
