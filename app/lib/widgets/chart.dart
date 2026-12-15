import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

class ChartLine {
  final double y;
  final String label;
  final Color tone;
  const ChartLine(this.y, this.label, this.tone);
}

/// A live line chart of the last few minutes, with limit lines. Touch or hover to read a value.
class LiveChart extends StatefulWidget {
  final List<Offset> points; // x = seconds, y = value
  final List<ChartLine> lines;
  final double seconds, min, max;
  final String Function(double) format;
  final String label;
  const LiveChart({super.key, required this.points, required this.lines, required this.seconds, required this.min, required this.max, required this.format, required this.label});

  @override
  State<LiveChart> createState() => _LiveChartState();
}

class _LiveChartState extends State<LiveChart> {
  double? hover;

  @override
  Widget build(BuildContext context) {
    final end = widget.points.isEmpty ? 0.0 : widget.points.last.dx;
    final seen = widget.points.where((p) => p.dx >= end - widget.seconds).toList();
    return LayoutBuilder(builder: (context, box) {
      final w = math.max(220.0, box.maxWidth);
      final g = _Geometry(w, seen, widget, end);
      Offset? near;
      if (hover != null && seen.isNotEmpty) {
        near = seen.reduce((a, b) => (g.x(b.dx) - hover!).abs() < (g.x(a.dx) - hover!).abs() ? b : a);
      }
      final ago = near == null ? 0 : (end - near.dx).round();
      String time(int s) => s < 60 ? '$s s ago' : '${s ~/ 60} min ${s % 60 > 0 ? '${s % 60} s ' : ''}ago';
      return Semantics(
        label: '${widget.label}, now ${seen.isEmpty ? 'no data' : widget.format(seen.last.dy)}',
        child: MouseRegion(
          onHover: (e) => setState(() => hover = e.localPosition.dx),
          onExit: (_) => setState(() => hover = null),
          child: GestureDetector(
            onHorizontalDragUpdate: (e) => setState(() => hover = e.localPosition.dx),
            onHorizontalDragEnd: (_) => setState(() => hover = null),
            onTapDown: (e) => setState(() => hover = e.localPosition.dx),
            onTapUp: (_) => Future.delayed(const Duration(seconds: 2), () {
              if (mounted) setState(() => hover = null);
            }),
            child: Stack(children: [
              CustomPaint(size: Size(w, _Geometry.h), painter: _ChartPainter(g, seen, widget, near)),
              if (near != null)
                Positioned(
                  top: 4,
                  left: math.min(w - 130, math.max(_Geometry.l, g.x(near.dx) + 10)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(9)),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: widget.format(near.dy), style: body(13, weight: FontWeight.w700)),
                      TextSpan(text: ' ${ago > 0 ? time(ago) : 'now'}', style: body(13, color: C.soft)),
                    ])),
                  ),
                ),
            ]),
          ),
        ),
      );
    });
  }
}

class _Geometry {
  static const h = 210.0, l = 44.0, r = 14.0, t = 14.0, b = 26.0;
  final double w, end, top, low, seconds;
  _Geometry(this.w, List<Offset> seen, LiveChart c, this.end)
      : seconds = c.seconds,
        top = seen.fold(c.max, (m, p) => math.max(m, p.dy)),
        low = seen.fold(c.min, (m, p) => math.min(m, p.dy));
  double x(double v) => l + ((v - end + seconds) / seconds) * (w - l - r);
  double y(double v) => t + (1 - (v - low) / (top - low)) * (h - t - b);
}

class _ChartPainter extends CustomPainter {
  final _Geometry g;
  final List<Offset> seen;
  final LiveChart c;
  final Offset? near;
  _ChartPainter(this.g, this.seen, this.c, this.near);

  void _text(Canvas canvas, String s, Offset at, {Color color = C.muted, TextAlign align = TextAlign.left}) {
    final tp = TextPainter(text: TextSpan(text: s, style: body(12, color: color)), textDirection: TextDirection.ltr)..layout();
    final dx = align == TextAlign.right ? at.dx - tp.width : at.dx;
    tp.paint(canvas, Offset(dx, at.dy - tp.height + 3));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = C.line;
    for (final t in [g.low, (g.low + g.top) / 2, g.top]) {
      canvas.drawLine(Offset(_Geometry.l, g.y(t)), Offset(g.w - _Geometry.r, g.y(t)), grid);
      _text(canvas, c.format(t), Offset(_Geometry.l - 8, g.y(t) + 4), align: TextAlign.right);
    }
    for (final line in c.lines.where((l) => l.y <= g.top)) {
      final p = Paint()
        ..color = line.tone.withValues(alpha: 0.8)
        ..strokeWidth = 1;
      for (var x = _Geometry.l; x < g.w - _Geometry.r; x += 10) {
        canvas.drawLine(Offset(x, g.y(line.y)), Offset(math.min(x + 5, g.w - _Geometry.r), g.y(line.y)), p);
      }
      _text(canvas, line.label, Offset(_Geometry.l + 6, g.y(line.y) - 5), color: line.tone);
    }
    if (seen.isNotEmpty) {
      final path = Path()..moveTo(g.x(seen.first.dx), g.y(seen.first.dy));
      for (final p in seen.skip(1)) {
        path.lineTo(g.x(p.dx), g.y(p.dy));
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = C.blue
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round);
      final dot = near ?? seen.last;
      if (near != null) {
        canvas.drawLine(Offset(g.x(dot.dx), _Geometry.t), Offset(g.x(dot.dx), _Geometry.h - _Geometry.b), Paint()..color = const Color(0x4DFFFFFF));
      }
      canvas.drawCircle(Offset(g.x(dot.dx), g.y(dot.dy)), 6, Paint()..color = C.surface);
      canvas.drawCircle(Offset(g.x(dot.dx), g.y(dot.dy)), 5, Paint()..color = C.blue);
    }
    final mins = c.seconds / 60;
    _text(canvas, '${mins == mins.roundToDouble() ? mins.round() : mins} min ago', Offset(_Geometry.l, _Geometry.h - 6));
    _text(canvas, 'Now', Offset(g.w - _Geometry.r, _Geometry.h - 6), align: TextAlign.right);
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => true;
}
