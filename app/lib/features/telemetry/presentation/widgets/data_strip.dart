import 'package:flutter/material.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/skeleton.dart';
import '../../../../shared/widgets/v_card.dart';

class StripItem {
  const StripItem(this.label, this.value, {this.sub});
  final String label;
  final String value;
  final String? sub;
}

/// Compact secondary readouts (voltage, current, power) in recessed neumorphic cells.
class DataStrip extends StatelessWidget {
  const DataStrip({super.key, required this.items, this.loading = false, this.faded = false});

  final List<StripItem> items;
  final bool loading;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      padding: const EdgeInsets.all(10),
      child: Opacity(
        opacity: faded ? 0.45 : 1,
        child: IntrinsicHeight(
          child: Row(children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: NeuWell(
                  radius: 14,
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                      items[i].label.toUpperCase(),
                      style: captionStyle(c.textSecondary, size: 10.5, weight: FontWeight.w700, letterSpacing: 0.8),
                    ),
                    const SizedBox(height: 6),
                    if (loading)
                      const Skeleton(width: 56, height: 20)
                    else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(items[i].value, style: numStyle(20, c.text)),
                      ),
                    if (items[i].sub != null && !loading)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(items[i].sub!, style: captionStyle(c.textSecondary, size: 11)),
                      ),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
