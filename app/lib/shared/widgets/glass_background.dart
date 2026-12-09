import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/voltra_colors.dart';

/// Soft ambient gradient canvas with responsive radial glow orbs.
/// Scales cleanly from smartwatch (< 320px) to 4K (>= 1600px) so glass
/// and neumorphic surfaces always have gentle depth behind them.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final shortest = math.min(size.width, size.height);
    final orbScale = (shortest / 420.0).clamp(0.45, 2.2);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light
              ? const [Color(0xFFCFD8E3), Color(0xFFD8E0EA), Color(0xFFCCD9D8)]
              : const [Color(0xFF0A101A), Color(0xFF0F1826), Color(0xFF0B171B)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -80 * orbScale,
            left: -40 * orbScale,
            child: _Blob(
              size: 280 * orbScale,
              color: VoltraColors.accent.withOpacity(light ? 0.16 : 0.20),
            ),
          ),
          Positioned(
            top: 160 * orbScale,
            right: -60 * orbScale,
            child: _Blob(
              size: 240 * orbScale,
              color: VoltraColors.normal.withOpacity(light ? 0.10 : 0.12),
            ),
          ),
          Positioned(
            bottom: -70 * orbScale,
            left: 30 * orbScale,
            child: _Blob(
              size: 220 * orbScale,
              color: const Color(0xFF6366F1).withOpacity(light ? 0.08 : 0.14),
            ),
          ),
          if (child != null) Positioned.fill(child: child!),
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withOpacity(0)]),
        ),
      ),
    );
  }
}
