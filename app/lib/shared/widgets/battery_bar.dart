import 'package:flutter/material.dart';

import '../../core/theme/voltra_colors.dart';
import 'v_card.dart';

/// Neumorphic recessed charge bar. Blue (green is reserved for safety status).
/// Built without LayoutBuilder so it is safe inside IntrinsicHeight.
class BatteryBar extends StatelessWidget {
  const BatteryBar({super.key, required this.percent, this.charging = false, this.height = 10, this.faded = false});

  final double percent;
  final bool charging;
  final double height;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final f = (percent / 100).clamp(0.0, 1.0).toDouble();
    return Opacity(
      opacity: faded ? 0.45 : 1,
      child: NeuWell(
        radius: height,
        child: SizedBox(
          height: height,
          child: Align(
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: f),
              duration: const Duration(milliseconds: 400),
              builder: (_, v, __) => FractionallySizedBox(
                widthFactor: v,
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(height),
                    gradient: LinearGradient(
                      colors: charging
                          ? const [Color(0xFF60A5FA), Color(0xFF93C5FD)]
                          : const [VoltraColors.accent, Color(0xFF60A5FA)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: VoltraColors.accent.withOpacity(0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
