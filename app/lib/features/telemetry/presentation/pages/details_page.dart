import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/thresholds.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/adaptive_grid.dart';
import '../../../../shared/widgets/connection_indicator.dart';
import '../../../../shared/widgets/glass_background.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/threshold_line_chart.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../providers/telemetry_provider.dart';

enum MetricKind {
  temperature('Temperature'),
  risk('Risk'),
  voltage('Voltage'),
  current('Current'),
  charge('Charge');

  const MetricKind(this.label);
  final String label;

  static MetricKind parse(String? s) =>
      MetricKind.values.firstWhere((e) => e.name == s, orElse: () => MetricKind.temperature);
}

class DetailsPage extends StatefulWidget {
  const DetailsPage({super.key, required this.initial});
  final MetricKind initial;

  @override
  State<DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends State<DetailsPage> {
  late MetricKind _kind = widget.initial;
  Duration _range = const Duration(minutes: 5);

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final tp = context.watch<TelemetryProvider>();
    final st = context.watch<SettingsProvider>();
    final data = tp.window(_range);
    final t = tp.latest;
    final times = data.map((e) => e.timestamp).toList();

    var values = <double>[];
    var minY = 0.0;
    var maxY = 1.0;
    String Function(double) fmt = (v) => v.toStringAsFixed(1);
    var thresholds = <ChartThreshold>[];
    var zero = false;

    switch (_kind) {
      case MetricKind.temperature:
        values = data.map((e) => st.toDisplay(e.temperature)).toList();
        minY = st.toDisplay(20);
        maxY = math.max(st.toDisplay(70), (values.isEmpty ? 0.0 : values.reduce(math.max)) + 3.0);
        fmt = (v) => '${v.toStringAsFixed(1)}${st.unit}';
        thresholds = [
          ChartThreshold(st.toDisplay(Thresholds.tempWarning), VoltraColors.warning, '${st.toDisplay(45).round()}${st.unit}'),
          ChartThreshold(st.toDisplay(Thresholds.tempCritical), VoltraColors.critical, '${st.toDisplay(60).round()}${st.unit}'),
        ];
      case MetricKind.risk:
        values = data.map((e) => e.risk * 100).toList();
        minY = 0;
        maxY = 100;
        fmt = (v) => '${v.toStringAsFixed(0)}%';
        thresholds = const [
          ChartThreshold(40, VoltraColors.warning, '40%'),
          ChartThreshold(70, VoltraColors.critical, '70%'),
        ];
      case MetricKind.voltage:
        values = data.map((e) => e.voltage).toList();
        (minY, maxY) = _extent(values, 13, 18);
        fmt = (v) => '${v.toStringAsFixed(2)} V';
      case MetricKind.current:
        values = data.map((e) => e.current).toList();
        (minY, maxY) = _extent(values, -6, 8, includeZero: true);
        fmt = (v) => v < 0 ? '${v.abs().toStringAsFixed(1)} A charging' : '${v.toStringAsFixed(1)} A';
        zero = true;
      case MetricKind.charge:
        values = data.map((e) => e.soc).toList();
        minY = 0;
        maxY = 100;
        fmt = (v) => '${v.toStringAsFixed(1)}%';
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const Text('Live Details'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Center(child: ConnectionIndicator(showUpdated: false)),
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: LayoutBuilder(builder: (context, cons) {
            final w = cons.maxWidth;
            final wide = w >= 900;
            final pad = r.pad;
            final chartHeight = r.isUltraWide ? 380.0 : (wide ? 300.0 : (r.compact ? 180.0 : 220.0));

            final controls = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SegmentedButton<Duration>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: Duration(minutes: 1), label: Text('1 min')),
                  ButtonSegment(value: Duration(minutes: 5), label: Text('5 min')),
                  ButtonSegment(value: Duration(minutes: 15), label: Text('15 min')),
                ],
                selected: {_range},
                onSelectionChanged: (s) => setState(() => _range = s.first),
                style: ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(48, 48))),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in MetricKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  ),
              ]),
            ]);

            final chartCard = VCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(_kind.label, style: captionStyle(c.text, size: 18, weight: FontWeight.w700)),
                  ),
                  TextButton.icon(
                    onPressed: tp.togglePause,
                    icon: Icon(tp.paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                    label: Text(tp.paused ? 'Resume' : 'Pause'),
                  ),
                ]),
                ThresholdLineChart(
                  values: values,
                  times: times,
                  color: VoltraColors.accent,
                  minY: minY,
                  maxY: maxY,
                  format: fmt,
                  thresholds: thresholds,
                  zeroLine: zero,
                  height: chartHeight,
                ),
                const SizedBox(height: 6),
                Text(
                  'Touch and drag on the chart to inspect values.',
                  style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w400),
                ),
              ]),
            );

            final tiles = t == null
                ? const SizedBox.shrink()
                : AdaptiveGrid(
                    minTileWidth: 150,
                    maxColumns: 2,
                    children: [
                      _Tile('Ambient temperature', st.formatTemp(t.ambient, digits: 1), Icons.wb_sunny_outlined),
                      _Tile('Power', '${Fmt.n0(t.powerW)} W', Icons.flash_on_rounded),
                      _Tile(
                        'Temperature gradient',
                        '${Fmt.signed1(st.deltaToDisplay(t.gradient))} ${st.unit}/s',
                        Icons.show_chart_rounded,
                        badge: t.gradientFast ? 'Rising fast' : null,
                      ),
                      _Tile('Heat generation', '${Fmt.n1(t.heatGeneration)} W', Icons.local_fire_department_outlined),
                    ],
                  );

            return PageBody(
              maxWidth: r.maxContentWidth,
              child: ListView(
                padding: EdgeInsets.fromLTRB(pad, 4, pad, 24),
                children: [
                  controls,
                  SizedBox(height: r.gap),
                  if (wide)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 3, child: chartCard),
                      SizedBox(width: r.gap),
                      Expanded(flex: 2, child: tiles),
                    ])
                  else ...[
                    chartCard,
                    SizedBox(height: r.gap),
                    tiles,
                  ],
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  (double, double) _extent(List<double> v, double defMin, double defMax, {bool includeZero = false}) {
    if (v.isEmpty) return (defMin, defMax);
    var lo = math.min(v.reduce(math.min), defMin);
    var hi = math.max(v.reduce(math.max), defMax);
    if (includeZero) {
      lo = math.min(lo, -1.0);
      hi = math.max(hi, 1.0);
    }
    return (lo.floorToDouble(), hi.ceilToDouble());
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, this.icon, {this.badge});
  final String label;
  final String value;
  final IconData icon;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      borderColor: badge != null ? VoltraColors.warning : null,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Row(children: [
          NeuWell(radius: 8, padding: const EdgeInsets.all(4), child: Icon(icon, size: 15, color: c.textSecondary)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: numStyle(22, c.text))),
        if (badge != null) ...[
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.warning_amber_rounded, size: 14, color: VoltraColors.warning),
            const SizedBox(width: 4),
            Text(badge!, style: captionStyle(VoltraColors.warning, size: 12, weight: FontWeight.w700)),
          ]),
        ],
      ]),
    );
  }
}
