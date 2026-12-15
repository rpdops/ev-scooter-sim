import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme.dart';
import 'ui.dart';

/// Side view of the scooter, from the website. The glowing block is the battery, under the seat.
class Scooter extends StatefulWidget {
  final Color tone;
  final bool pulse;
  const Scooter({super.key, required this.tone, this.pulse = false});
  @override
  State<Scooter> createState() => _ScooterState();
}

class _ScooterState extends State<Scooter> with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void initState() {
    super.initState();
    if (widget.pulse) _beat.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Scooter old) {
    super.didUpdateWidget(old);
    if (widget.pulse && !_beat.isAnimating) _beat.repeat(reverse: true);
    if (!widget.pulse) _beat.value = 0;
    if (!widget.pulse) _beat.stop();
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Scooter with its battery under the seat',
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 330),
          child: AspectRatio(
            aspectRatio: 560 / 370,
            child: AnimatedBuilder(
              animation: _beat,
              builder: (context, _) => SvgPicture.string(_svg(widget.tone, 1 - _beat.value * 0.35), fit: BoxFit.contain),
            ),
          ),
        ),
      );
}

String _svg(Color tone, double packOpacity) {
  final c = hex(tone);
  final wheels = [
    for (final x in [152, 506])
      '<circle cx="$x" cy="312" r="60" fill="#06090c"/><circle cx="$x" cy="312" r="59" fill="none" stroke="#2a3640" stroke-width="2"/>'
          '<circle cx="$x" cy="312" r="39" fill="#131b22" stroke="#34424d" stroke-width="2"/>'
          '${[0, 72, 144, 216, 288].map((a) => '<path d="M$x 300V275" stroke="#46555f" stroke-width="5" stroke-linecap="round" transform="rotate($a $x 312)"/>').join()}'
          '<circle cx="$x" cy="312" r="${x < 300 ? 17 : 10}" fill="#2b3842" stroke="#51616c" stroke-width="2"/>'
  ].join();
  final cells = [
    for (var col = 0; col < 4; col++)
      for (var r = 0; r < 3; r++) '<circle cx="${227 + col * 20}" cy="${220.5 + r * 17.5}" r="6" fill="$c"/>'
  ].join();
  final o = math.max(0.0, math.min(1.0, packOpacity)).toStringAsFixed(2);
  return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="40 20 560 370">
<defs>
<linearGradient id="body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3a4955"/><stop offset=".45" stop-color="#222e38"/><stop offset="1" stop-color="#141c23"/></linearGradient>
<linearGradient id="apron" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#4a5b68"/><stop offset=".5" stop-color="#26333d"/><stop offset="1" stop-color="#151d24"/></linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="$c" stop-opacity=".5"/><stop offset="1" stop-color="$c" stop-opacity="0"/></radialGradient>
</defs>
<ellipse cx="322" cy="374" rx="250" ry="9" fill="#000" opacity=".45"/>
$wheels
<path d="M152 312 L246 292" stroke="#2b3842" stroke-width="14" stroke-linecap="round"/>
<path d="M506 312 L470 196" stroke="#3b4a55" stroke-width="11" stroke-linecap="round"/>
<path d="M462 130 L444 84" stroke="#2b3842" stroke-width="11" stroke-linecap="round"/>
<path d="M236 290 C262 286 300 288 330 288 L414 288 C426 288 432 282 436 272 L452 284 C446 306 434 318 414 318 L256 318 C240 318 230 302 236 290Z" fill="url(#body)" stroke="#42525e" stroke-width="1.5"/>
<path d="M78 226 C84 196 120 180 172 178 L308 180 C326 181 334 194 328 212 L308 270 C302 288 290 304 268 308 L232 308 C226 262 194 236 154 236 C130 236 112 244 98 258 C84 254 74 244 78 226Z" fill="url(#body)" stroke="#4b5c68" stroke-width="1.5"/>
<path d="M98 182 C110 158 150 148 196 154 C232 158 262 150 296 156 C318 160 326 174 314 184 L172 180Z" fill="#0c1217" stroke="#33414c" stroke-width="1.5" stroke-linejoin="round"/>
<path d="M80 222 C82 210 90 202 100 198 L104 214 C96 218 88 224 84 234Z" fill="#ff5d62" opacity=".85"/>
<path d="M414 290 C420 226 430 164 446 124 C452 108 474 104 484 120 C500 146 508 184 508 222 C486 222 468 234 458 256 C452 270 450 292 436 306Z" fill="url(#apron)" stroke="#4b5c68" stroke-width="1.5"/>
<path d="M488 146 C496 162 501 178 503 194 L490 186 C488 172 486 160 480 148Z" fill="#eef7f1" opacity=".92"/>
<path d="M444 286 C452 250 484 238 514 244 C546 250 566 270 572 296 C554 276 534 264 508 262 C480 260 460 270 444 286Z" fill="url(#body)" stroke="#4b5c68" stroke-width="1.5"/>
<path d="M452 88 C436 78 418 80 404 92" fill="none" stroke="#33414c" stroke-width="10" stroke-linecap="round"/>
<path d="M436 82 L428 52" stroke="#33414c" stroke-width="4"/><ellipse cx="424" cy="44" rx="17" ry="11" fill="#1c262e" stroke="#4b5c68" stroke-width="1.5" transform="rotate(-14 424 44)"/>
<ellipse cx="256" cy="238" rx="120" ry="88" fill="url(#glow)"/>
<g opacity="$o"><rect x="212" y="206" width="90" height="64" rx="10" fill="#0a1014" stroke="$c" stroke-width="2.5"/>$cells</g>
</svg>''';
}

/// The fire-risk dial: green, amber and red bands, and a needle.
class RiskGauge extends StatelessWidget {
  final double risk;
  final bool empty;
  const RiskGauge({super.key, required this.risk, required this.empty});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Fire risk ${(risk * 100).round()} percent',
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 330),
          child: AspectRatio(
            aspectRatio: 240 / 132,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: risk),
              duration: const Duration(milliseconds: 500),
              curve: Curves.ease,
              builder: (context, r, _) => CustomPaint(
                painter: _RiskPainter(r),
                child: Align(
                  alignment: const Alignment(0, 0.62),
                  child: Text(empty ? '--' : '${(risk * 100).round()}%', style: head(42, weight: FontWeight.w700, spacing: -1.2)),
                ),
              ),
            ),
          ),
        ),
      );
}

class _RiskPainter extends CustomPainter {
  final double risk;
  _RiskPainter(this.risk);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 240);
    const center = Offset(120, 118);
    final rect = Rect.fromCircle(center: center, radius: 98);
    for (final (a, b, color) in [(0.0, 0.392, C.green), (0.408, 0.692, C.amber), (0.708, 1.0, C.red)]) {
      canvas.drawArc(
          rect,
          math.pi + a * math.pi,
          (b - a) * math.pi,
          false,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 15);
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(risk * math.pi);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawPath(Path()..addPolygon(const [Offset(14, 118), Offset(38, 112.5), Offset(38, 123.5)], true), Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RiskPainter old) => old.risk != risk;
}
