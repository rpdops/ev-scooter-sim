import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/voltra_colors.dart';

/// Responsive breakpoints covering Mobile (< 600) through 4K (>= 1600).
enum ScreenSize { compact, medium, expanded, ultraWide }

/// Window-size helper.
/// - compact:   < 600     (mobile phones)
/// - medium:    600–1023  (tablets, foldables)
/// - expanded:  1024–1599 (laptops, desktops)
/// - ultraWide: ≥ 1600    (2K / 4K / ultrawide monitors)
class Responsive {
  const Responsive(this.width, this.height);

  final double width;
  final double height;

  factory Responsive.of(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    return Responsive(s.width, s.height);
  }

  ScreenSize get size {
    if (width < 600) return ScreenSize.compact;
    if (width < 1024) return ScreenSize.medium;
    if (width < 1600) return ScreenSize.expanded;
    return ScreenSize.ultraWide;
  }

  bool get isUltraWide => width >= 1600;

  /// Small phones: narrow or short.
  bool get compact => width < 380 || height < 700;
  bool get landscape => width > height;

  /// Side navigation rail instead of floating bottom dock.
  bool get useRail => width >= 720;

  /// Extended sidebar with full labels on large desktop / 4K.
  bool get useExtendedRail => width >= 1440;

  double get pad => switch (size) {
        ScreenSize.compact => compact ? 16.0 : 20.0,
        ScreenSize.medium => 24.0,
        ScreenSize.expanded => 32.0,
        ScreenSize.ultraWide => 44.0,
      };

  double get gap => switch (size) {
        ScreenSize.compact => 14.0,
        ScreenSize.medium => 16.0,
        ScreenSize.expanded => 20.0,
        ScreenSize.ultraWide => 24.0,
      };

  double get radius => switch (size) {
        ScreenSize.compact => 22.0,
        ScreenSize.medium => 24.0,
        ScreenSize.expanded => 26.0,
        ScreenSize.ultraWide => 28.0,
      };

  double get maxContentWidth => switch (size) {
        ScreenSize.compact => double.infinity,
        ScreenSize.medium => 920.0,
        ScreenSize.expanded => 1320.0,
        ScreenSize.ultraWide => 1880.0,
      };

  /// Smooth scale factor from mobile (0.88) through 4K (1.18).
  double get scale {
    if (width < 1024) {
      return (math.min(width, 520.0) / 390.0).clamp(0.88, 1.15).toDouble();
    }
    if (width < 1920) {
      return 1.08;
    }
    return 1.18;
  }

  double s(double v) => v * scale;
}

extension ContextX on BuildContext {
  Responsive get r => Responsive.of(this);
  VoltraColors get vc => Theme.of(this).extension<VoltraColors>()!;
}
