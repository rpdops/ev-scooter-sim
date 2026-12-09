import 'package:flutter/material.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../shared/widgets/skeleton.dart';
import '../../../../shared/widgets/status_ui.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../domain/entities/telemetry.dart';

/// Glassmorphic + Neumorphic Hero card: 3D scooty mirrored to travel left→right.
/// Battery hotspot glows in the status color. Scales cleanly from mobile to 4K.
class VehicleHero extends StatelessWidget {
  const VehicleHero({
    super.key,
    required this.status,
    required this.soc,
    required this.charging,
    this.loading = false,
    this.faded = false,
  });

  final SafetyStatus status;
  final double? soc;
  final bool charging;
  final bool loading;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<VoltraColors>()!;
    final glow = status.color;
    final light = Theme.of(context).brightness == Brightness.light;
    final ink = c.text;
    final inkSoft = c.textSecondary;

    return LayoutBuilder(builder: (context, cons) {
      final w = cons.maxWidth.isFinite ? cons.maxWidth : 360.0;
      final h = (w * 0.52).clamp(175.0, 310.0).toDouble();
      final k = (w / 390).clamp(0.82, 1.35).toDouble();
      final narrow = w < 340;

      return VCard(
        padding: EdgeInsets.zero,
        radius: 24,
        child: SizedBox(
          height: h,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            // subtle glass gradient sheen
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: light
                        ? [const Color(0xFFE3EAF2).withOpacity(0.50), const Color(0xFFCAD6E4).withOpacity(0.50)]
                        : [const Color(0xFF1F2D3E).withOpacity(0.55), const Color(0xFF0E1621).withOpacity(0.65)],
                  ),
                ),
              ),
            ),
            // status glow around the battery hotspot
            Positioned(
              left: w * 0.02,
              bottom: h * 0.02,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                width: w * 0.55,
                height: h * 0.8,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [glow.withOpacity(faded ? 0.06 : (light ? 0.22 : 0.34)), Colors.transparent],
                  ),
                ),
              ),
            ),
            // scooty: rear half pushed off the left edge, mirrored to face right
            Positioned(
              left: -w * 0.30,
              bottom: -h * 0.02,
              width: w * 1.05,
              height: h * 0.88,
              child: Opacity(
                opacity: faded ? 0.5 : 1,
                child: Transform.flip(
                  flipX: true,
                  child: Image.asset(
                    'assets/images/scooty.png',
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomCenter,
                    errorBuilder: (_, __, ___) => Image.asset(
                      'assets/images/car.png',
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomCenter,
                      errorBuilder: (_, __, ___) => const _ScootyFallback(),
                    ),
                  ),
                ),
              ),
            ),
            // battery hotspot marker
            Positioned(
              left: w * 0.28,
              bottom: h * 0.18,
              child: NeuPill(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                borderColor: glow.withOpacity(0.8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.battery_charging_full_rounded, size: 14, color: glow),
                  const SizedBox(width: 4),
                  Text('Battery', style: captionStyle(ink, size: 11, weight: FontWeight.w700)),
                ]),
              ),
            ),
            // SOC readout (right) inside soft recessed well
            Positioned(
              right: 16,
              top: 14,
              child: loading
                  ? const Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Skeleton(width: 120, height: 12),
                      SizedBox(height: 10),
                      Skeleton(width: 96, height: 44, radius: 10),
                    ])
                  : Opacity(
                      opacity: faded ? 0.5 : 1,
                      child: NeuWell(
                        radius: 18,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(
                            'STATE OF CHARGE',
                            style: captionStyle(inkSoft,
                                size: narrow ? 9.5 : 10.5, weight: FontWeight.w700, letterSpacing: 1.0),
                          ),
                          const SizedBox(height: 4),
                          Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                            if (charging) ...[
                              Icon(Icons.bolt_rounded, size: 34 * k, color: VoltraColors.accent),
                              const SizedBox(width: 2),
                            ],
                            Text(soc == null ? '--' : '${soc!.round()}%', style: numStyle(48 * k, ink, height: 1)),
                          ]),
                          if (charging)
                            Text('Charging',
                                style: captionStyle(VoltraColors.accent, size: 11.5, weight: FontWeight.w700)),
                        ]),
                      ),
                    ),
            ),
          ]),
        ),
      );
    });
  }
}

/// Vector silhouette used when no scooty image asset is present.
class _ScootyFallback extends StatelessWidget {
  const _ScootyFallback();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand(
      child: CustomPaint(painter: _ScootyPainter()),
    );
  }
}

class _ScootyPainter extends CustomPainter {
  const _ScootyPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final body = Paint()..color = const Color(0xFF121C28);
    final accent = Paint()..color = const Color(0xFF24384D);
    final edge = Paint()
      ..color = const Color(0xFF5B7693)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final deck = Path()
      ..moveTo(w * 0.18, h * 0.72)
      ..lineTo(w * 0.72, h * 0.72)
      ..quadraticBezierTo(w * 0.77, h * 0.72, w * 0.80, h * 0.66)
      ..lineTo(w * 0.70, h * 0.63)
      ..lineTo(w * 0.24, h * 0.63)
      ..quadraticBezierTo(w * 0.18, h * 0.64, w * 0.16, h * 0.69)
      ..close();
    canvas.drawPath(deck, body);
    canvas.drawPath(deck, edge);

    final front = Path()
      ..moveTo(w * 0.56, h * 0.63)
      ..quadraticBezierTo(w * 0.60, h * 0.36, w * 0.70, h * 0.28)
      ..quadraticBezierTo(w * 0.78, h * 0.24, w * 0.84, h * 0.30)
      ..quadraticBezierTo(w * 0.86, h * 0.36, w * 0.83, h * 0.45)
      ..lineTo(w * 0.76, h * 0.63)
      ..close();
    canvas.drawPath(front, body);
    canvas.drawPath(front, edge);

    final seat = Path()
      ..moveTo(w * 0.20, h * 0.52)
      ..quadraticBezierTo(w * 0.28, h * 0.42, w * 0.48, h * 0.43)
      ..quadraticBezierTo(w * 0.60, h * 0.44, w * 0.64, h * 0.54)
      ..quadraticBezierTo(w * 0.56, h * 0.58, w * 0.44, h * 0.60)
      ..lineTo(w * 0.24, h * 0.61)
      ..quadraticBezierTo(w * 0.17, h * 0.59, w * 0.20, h * 0.52)
      ..close();
    canvas.drawPath(seat, accent);
    canvas.drawPath(seat, edge);

    final stem = Paint()
      ..color = const Color(0xFF5B7693)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.77, h * 0.30), Offset(w * 0.70, h * 0.66), stem);
    canvas.drawLine(Offset(w * 0.74, h * 0.29), Offset(w * 0.84, h * 0.26), stem);

    final wheel = Paint()..color = const Color(0xFF070B10);
    final hub = Paint()..color = const Color(0xFF7A8794);
    for (final c in [Offset(w * 0.24, h * 0.76), Offset(w * 0.74, h * 0.76)]) {
      canvas.drawCircle(c, h * 0.12, wheel);
      canvas.drawCircle(c, h * 0.12, edge);
      canvas.drawCircle(c, h * 0.045, hub);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
