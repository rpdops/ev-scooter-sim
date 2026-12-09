import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/constants/thresholds.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/skeleton.dart';
import '../../../../shared/widgets/v_card.dart';

/// Semicircle 0–100 % inside a soft glass-neumorphic card:
/// green 0–40, amber 40–70, red 70–100, animated needle & recessed neumorphic dial.
class RiskGauge extends StatelessWidget {
  const RiskGauge({
    super.key,
    required this.risk,
    this.calibrating = false,
    this.loading = false,
    this.faded = false,
  });

  /// 0..1; null when unknown.
  final double? risk;
  final bool calibrating;
  final bool loading;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return LayoutBuilder(builder: (context, cons) {
      final avail = cons.maxWidth.isFinite ? cons.maxWidth : 340.0;
      final innerW = math.min(avail - 32, 400.0).clamp(200.0, 400.0).toDouble();
      final h = innerW / 2 + 10;
      final k = (innerW / 320).clamp(0.75, 1.3).toDouble();

      if (loading) {
        return VCard(
          padding: const EdgeInsets.all(16),
          child: Center(child: Skeleton(width: innerW, height: h, radius: 16)),
        );
      }

      final v = (risk ?? 0).clamp(0.0, 1.0).toDouble();
      return VCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Center(
          child: Opacity(
            opacity: faded ? 0.45 : 1,
            child: SizedBox(
              width: innerW,
              height: h,
              child: Stack(alignment: Alignment.bottomCenter, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: calibrating ? 0 : v),
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                  builder: (_, anim, __) => CustomPaint(
                    size: Size(innerW, h),
                    painter: _GaugePainter(
                      value: anim,
                      hub: c.text,
                      track: c.cardElevated,
                      showNeedle: !calibrating,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(bottom: 10 * k),
                  child: calibrating
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('Calibrating…', style: captionStyle(c.text, size: 20 * k, weight: FontWeight.w700)),
                          Text('AI is warming up', style: captionStyle(c.textSecondary, size: 11 * k.clamp(0.85, 1.2))),
                        ])
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(risk == null ? '--' : '${(v * 100).round()}%', style: numStyle(44 * k, c.text)),
                          Text(
                            'RISK',
                            style: captionStyle(c.textSecondary,
                                size: 12 * k.clamp(0.85, 1.2), weight: FontWeight.w700, letterSpacing: 1.4),
                          ),
                        ]),
                ),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.hub,
    required this.track,
    required this.showNeedle,
  });

  final double value;
  final Color hub;
  final Color track;
  final bool showNeedle;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.082;
    final radius = size.width / 2 - stroke / 2;
    final center = Offset(size.width / 2, size.height - 6);
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Recessed neumorphic backing track
    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = track.withOpacity(0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 6
        ..strokeCap = StrokeCap.round,
    );

    void arc(double from, double to, Color color) {
      const gap = 0.014;
      canvas.drawArc(
        rect,
        math.pi + math.pi * (from + gap),
        math.pi * (to - from - gap * 2),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt,
      );
    }

    arc(0, Thresholds.riskWarning, VoltraColors.normal);
    arc(Thresholds.riskWarning, Thresholds.riskCritical, VoltraColors.warning);
    arc(Thresholds.riskCritical, 1, VoltraColors.critical);

    if (!showNeedle) return;
    final angle = math.pi + math.pi * value;
    final dir = Offset(math.cos(angle), math.sin(angle));
    final tip = center + dir * (radius + stroke * 0.52);
    final base = center + dir * (radius - stroke * 1.7);
    canvas.drawLine(
      base,
      tip,
      Paint()
        ..color = hub
        ..strokeWidth = (size.width * 0.013).clamp(3.0, 4.5)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(tip, (size.width * 0.016).clamp(3.5, 5.5), Paint()..color = hub);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.value != value || old.showNeedle != showNeedle || old.track != track;
}
