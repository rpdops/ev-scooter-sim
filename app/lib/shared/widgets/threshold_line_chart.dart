import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';

class ChartThreshold {
  const ChartThreshold(this.value, this.color, this.label);
  final double value;
  final Color color;
  final String label;
}

/// Line chart with dashed threshold lines, optional zero line (charging
/// region below zero) and touch/drag inspection of value + timestamp.
class ThresholdLineChart extends StatefulWidget {
  const ThresholdLineChart({
    super.key,
    required this.values,
    required this.times,
    required this.color,
    required this.minY,
    required this.maxY,
    required this.format,
    this.thresholds = const [],
    this.zeroLine = false,
    this.height = 200,
    this.showTime = true,
  });

  final List<double> values;
  final List<DateTime> times;
  final Color color;
  final double minY;
  final double maxY;
  final String Function(double) format;
  final List<ChartThreshold> thresholds;
  final bool zeroLine;
  final double height;
  final bool showTime;

  @override
  State<ThresholdLineChart> createState() => _ThresholdLineChartState();
}

class _ThresholdLineChartState extends State<ThresholdLineChart> {
  int? _touch;

  void _setTouch(double dx, double width) {
    final n = widget.values.length;
    if (n < 2) return;
    const left = _ChartPainter.leftPad;
    final plotW = width - left - _ChartPainter.rightPad;
    final idx = (((dx - left) / plotW) * (n - 1)).round().clamp(0, n - 1).toInt();
    setState(() => _touch = idx);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final n = widget.values.length;
    if (n < 2) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text('Collecting data…', style: captionStyle(c.textSecondary, size: 14)),
        ),
      );
    }
    final idx = (_touch ?? n - 1).clamp(0, n - 1).toInt();
    final inspecting = _touch != null;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(widget.format(widget.values[idx]), style: numStyle(24, widget.color == Colors.transparent ? c.text : c.text)),
        const SizedBox(width: 10),
        if (widget.showTime && idx < widget.times.length)
          Text(inspecting ? Fmt.clock(widget.times[idx]) : 'now',
              style: captionStyle(c.textSecondary, size: 13)),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: widget.height,
        child: LayoutBuilder(builder: (context, cons) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _setTouch(d.localPosition.dx, cons.maxWidth),
            onTapUp: (_) => setState(() => _touch = null),
            onHorizontalDragStart: (d) => _setTouch(d.localPosition.dx, cons.maxWidth),
            onHorizontalDragUpdate: (d) => _setTouch(d.localPosition.dx, cons.maxWidth),
            onHorizontalDragEnd: (_) => setState(() => _touch = null),
            onHorizontalDragCancel: () => setState(() => _touch = null),
            child: CustomPaint(
              size: Size(cons.maxWidth, widget.height),
              painter: _ChartPainter(
                values: widget.values,
                color: widget.color,
                minY: widget.minY,
                maxY: widget.maxY,
                thresholds: widget.thresholds,
                zeroLine: widget.zeroLine,
                grid: c.border,
                label: c.textSecondary,
                textColor: c.text,
                touch: _touch,
                format: widget.format,
              ),
            ),
          );
        }),
      ),
    ]);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.values,
    required this.color,
    required this.minY,
    required this.maxY,
    required this.thresholds,
    required this.zeroLine,
    required this.grid,
    required this.label,
    required this.textColor,
    required this.touch,
    required this.format,
  });

  static const double leftPad = 40;
  static const double rightPad = 8;
  static const double vPad = 8;

  final List<double> values;
  final Color color;
  final double minY;
  final double maxY;
  final List<ChartThreshold> thresholds;
  final bool zeroLine;
  final Color grid;
  final Color label;
  final Color textColor;
  final int? touch;
  final String Function(double) format;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(leftPad, vPad, size.width - rightPad, size.height - vPad);
    double y(double v) => plot.bottom - ((v - minY) / (maxY - minY)).clamp(0.0, 1.0).toDouble() * plot.height;
    double x(int i) => plot.left + plot.width * i / (values.length - 1);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;

    // grid + y labels
    for (var i = 0; i <= 4; i++) {
      final v = minY + (maxY - minY) * i / 4;
      final yy = y(v);
      canvas.drawLine(Offset(plot.left, yy), Offset(plot.right, yy), gridPaint..color = grid.withOpacity(0.6));
      _text(canvas, v.toStringAsFixed(0), Offset(0, yy - 7), label, 11, width: leftPad - 6, align: TextAlign.right);
    }

    // charging region (below zero)
    if (zeroLine && minY < 0) {
      final zy = y(0);
      canvas.drawRect(
        Rect.fromLTRB(plot.left, zy, plot.right, plot.bottom),
        Paint()..color = const Color(0xFF3B82F6).withOpacity(0.08),
      );
      canvas.drawLine(Offset(plot.left, zy), Offset(plot.right, zy),
          Paint()
            ..color = label
            ..strokeWidth = 1.5);
      _text(canvas, 'Charging', Offset(plot.left + 6, plot.bottom - 16), label, 11);
    }

    // thresholds
    for (final t in thresholds) {
      if (t.value < minY || t.value > maxY) continue;
      final yy = y(t.value);
      _dashed(canvas, Offset(plot.left, yy), Offset(plot.right, yy),
          Paint()
            ..color = t.color
            ..strokeWidth = 1.5);
      _text(canvas, t.label, Offset(plot.right - 70, yy - 15), t.color, 11, width: 70, align: TextAlign.right);
    }

    // line
    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    final fill = Path.from(path)
      ..lineTo(x(values.length - 1), plot.bottom)
      ..lineTo(x(0), plot.bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withOpacity(0.22), color.withOpacity(0.0)],
        ).createShader(plot),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // touch crosshair
    if (touch != null) {
      final tx = x(touch!);
      canvas.drawLine(Offset(tx, plot.top), Offset(tx, plot.bottom),
          Paint()
            ..color = textColor.withOpacity(0.5)
            ..strokeWidth = 1);
      canvas.drawCircle(Offset(tx, y(values[touch!])), 5, Paint()..color = color);
      canvas.drawCircle(
          Offset(tx, y(values[touch!])),
          5,
          Paint()
            ..color = textColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  void _dashed(Canvas c, Offset a, Offset b, Paint p) {
    const dash = 6.0, gap = 4.0;
    final total = (b - a).distance;
    final dir = (b - a) / total;
    var d = 0.0;
    while (d < total) {
      c.drawLine(a + dir * d, a + dir * math.min(d + dash, total), p);
      d += dash + gap;
    }
  }

  void _text(Canvas c, String s, Offset o, Color col, double size,
      {double? width, TextAlign align = TextAlign.left}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: col, fontSize: size, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(minWidth: width ?? 0, maxWidth: width ?? 200);
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => true;
}
