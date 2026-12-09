import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/utils/responsive.dart';

/// Hybrid Glassmorphism + Neumorphism surface used across VOLTRA.
/// Features tactile dual-directional neumorphic shadows (top-left highlight,
/// bottom-right depth) paired with a frosted translucent glass interior.
class VCard extends StatelessWidget {
  const VCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.color,
    this.onTap,
    this.radius = 22,
    this.blur = 14,
    this.neumorphic = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? color;
  final VoidCallback? onTap;
  final double radius;
  final double blur;
  final bool neumorphic;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final light = Theme.of(context).brightness == Brightness.light;
    final br = BorderRadius.circular(radius);

    final fill = color ?? c.glassFill;
    final stroke = borderColor ?? c.glassBorder;

    final shadows = neumorphic
        ? [
            BoxShadow(
              color: c.neuLight.withOpacity(light ? 0.90 : 0.48),
              blurRadius: 16,
              spreadRadius: 0.5,
              offset: const Offset(-6, -6),
            ),
            BoxShadow(
              color: c.neuDark.withOpacity(light ? 0.65 : 0.80),
              blurRadius: 18,
              spreadRadius: 0.5,
              offset: const Offset(7, 7),
            ),
          ]
        : <BoxShadow>[];

    final inner = Container(
      decoration: BoxDecoration(
        borderRadius: br,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              Colors.white.withOpacity(light ? 0.10 : 0.06),
              fill,
            ),
            Color.alphaBlend(
              Colors.black.withOpacity(light ? 0.02 : 0.12),
              fill,
            ),
          ],
        ),
        border: Border.all(
          color: stroke,
          width: borderColor != null ? 1.5 : 1.1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(borderRadius: br, boxShadow: shadows),
      child: ClipRRect(
        borderRadius: br,
        child: blur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: inner,
              )
            : inner,
      ),
    );
  }
}

/// Recessed / inset neumorphic container for tracks, wells, icon badges, and secondary cells.
class NeuWell extends StatelessWidget {
  const NeuWell({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 14,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final light = Theme.of(context).brightness == Brightness.light;
    final br = BorderRadius.circular(radius);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: br,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light
              ? [const Color(0xFFC4D0DD), const Color(0xFFD8E1EB)]
              : [const Color(0xFF0C121B), const Color(0xFF172130)],
        ),
        border: Border.all(
          color: light ? Colors.white.withOpacity(0.75) : Colors.white.withOpacity(0.06),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Tactile extruded neumorphic pill for badges, status chips, and compact controls.
class NeuPill extends StatelessWidget {
  const NeuPill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.borderColor,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final light = Theme.of(context).brightness == Brightness.light;
    final br = BorderRadius.circular(999);

    return Container(
      decoration: BoxDecoration(
        borderRadius: br,
        color: color ?? c.card,
        border: Border.all(color: borderColor ?? c.glassBorder, width: borderColor != null ? 1.3 : 1.0),
        boxShadow: [
          BoxShadow(
            color: c.neuLight.withOpacity(light ? 0.90 : 0.42),
            blurRadius: 10,
            offset: const Offset(-3, -3),
          ),
          BoxShadow(
            color: c.neuDark.withOpacity(light ? 0.60 : 0.72),
            blurRadius: 12,
            offset: const Offset(4, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
