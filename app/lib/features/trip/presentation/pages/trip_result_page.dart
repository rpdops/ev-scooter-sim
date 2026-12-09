import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/thresholds.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/adaptive_grid.dart';
import '../../../../shared/widgets/battery_bar.dart';
import '../../../../shared/widgets/glass_background.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/threshold_line_chart.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/trip.dart';
import '../providers/trip_provider.dart';
import '../widgets/route_map.dart';

class TripResultPage extends StatelessWidget {
  const TripResultPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final res = context.watch<TripProvider>().result;
    final st = context.watch<SettingsProvider>();
    final wide = r.width >= 960;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/trip'),
        ),
        title: const Text('Trip result'),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: res == null
              ? const StateView(
                  icon: Icons.route_rounded,
                  title: 'No trip planned',
                  message: 'Plan a trip to see the route, range and thermal forecast.',
                )
              : PageBody(
                  maxWidth: wide ? 1280 : 900,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(r.pad, 4, r.pad, 24),
                    children: [
                      _Verdict(res.verdict),
                      SizedBox(height: r.gap),
                      if (wide)
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                            flex: 5,
                            child: Column(children: [
                              RouteMap(route: res.route, height: 280),
                              const SizedBox(height: 8),
                              const Wrap(alignment: WrapAlignment.center, children: [
                                _Legend(VoltraColors.normal, 'Normal'),
                                _Legend(VoltraColors.warning, '45°C+'),
                                _Legend(VoltraColors.critical, '60°C+'),
                              ]),
                              SizedBox(height: r.gap),
                              AdaptiveGrid(
                                minTileWidth: 100,
                                maxColumns: 3,
                                children: [
                                  _Stat('Distance', '${Fmt.n1(res.distanceKm)} km', Icons.straighten_rounded),
                                  _Stat('Time', Fmt.duration(res.duration), Icons.schedule_rounded),
                                  _Stat('Energy', '${res.energyPercent.round()}%', Icons.bolt_rounded),
                                ],
                              ),
                            ]),
                          ),
                          SizedBox(width: r.gap),
                          Expanded(
                            flex: 5,
                            child: Column(children: [
                              _ArrivalCard(res: res),
                              SizedBox(height: r.gap),
                              _ThermalForecastCard(res: res, st: st),
                            ]),
                          ),
                        ])
                      else ...[
                        RouteMap(route: res.route, height: r.compact ? 170 : 220),
                        const SizedBox(height: 6),
                        const Wrap(alignment: WrapAlignment.center, children: [
                          _Legend(VoltraColors.normal, 'Normal'),
                          _Legend(VoltraColors.warning, '45°C+'),
                          _Legend(VoltraColors.critical, '60°C+'),
                        ]),
                        SizedBox(height: r.gap),
                        AdaptiveGrid(
                          minTileWidth: 100,
                          maxColumns: 3,
                          children: [
                            _Stat('Distance', '${Fmt.n1(res.distanceKm)} km', Icons.straighten_rounded),
                            _Stat('Time', Fmt.duration(res.duration), Icons.schedule_rounded),
                            _Stat('Energy', '${res.energyPercent.round()}%', Icons.bolt_rounded),
                          ],
                        ),
                        SizedBox(height: r.gap),
                        _ArrivalCard(res: res),
                        SizedBox(height: r.gap),
                        _ThermalForecastCard(res: res, st: st),
                      ],
                      SizedBox(height: r.gap),
                      Text(
                        'Estimates are based on current charge and conditions.',
                        textAlign: TextAlign.center,
                        style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w400),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _ArrivalCard extends StatelessWidget {
  const _ArrivalCard({required this.res});
  final TripResult res;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Charge on arrival', style: captionStyle(c.textSecondary, size: 13, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('${res.startSoc.round()}% → ${res.arrivalSoc.round()}%', style: numStyle(26, c.text)),
        ),
        const SizedBox(height: 10),
        BatteryBar(percent: res.arrivalSoc, height: 12),
      ]),
    );
  }
}

class _ThermalForecastCard extends StatelessWidget {
  const _ThermalForecastCard({required this.res, required this.st});
  final TripResult res;
  final SettingsProvider st;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Thermal forecast', style: captionStyle(c.text, size: 16, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        ThresholdLineChart(
          values: res.thermalForecast.map(st.toDisplay).toList(),
          times: const [],
          showTime: false,
          color: VoltraColors.accent,
          minY: st.toDisplay(20),
          maxY: st.toDisplay(70),
          format: (v) => '${v.toStringAsFixed(0)}${st.unit}',
          thresholds: [
            ChartThreshold(st.toDisplay(Thresholds.tempWarning), VoltraColors.warning, '${st.toDisplay(45).round()}${st.unit}'),
            ChartThreshold(st.toDisplay(Thresholds.tempCritical), VoltraColors.critical, '${st.toDisplay(60).round()}${st.unit}'),
          ],
          height: 150,
        ),
        if (res.warningMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: VoltraColors.warning.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: VoltraColors.warning.withOpacity(0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.warning_amber_rounded, size: 18, color: VoltraColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Thermal warning on this route',
                      style: captionStyle(c.text, size: 14, weight: FontWeight.w700),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(
                  'Forecast peak: ${st.toDisplay(res.peakTemp).toStringAsFixed(1)}${st.unit}',
                  style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  res.warningMessage!,
                  style: captionStyle(c.text, size: 13, weight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ]),
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict(this.v);
  final TripVerdict v;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final (color, icon, text) = switch (v) {
      TripVerdict.reachable => (VoltraColors.normal, Icons.check_circle_rounded, 'You can reach it'),
      TripVerdict.tight => (VoltraColors.warning, Icons.warning_amber_rounded, 'Tight — charge first'),
      TripVerdict.notReachable => (VoltraColors.critical, Icons.cancel_rounded, 'Not reachable on this charge'),
    };
    return VCard(
      borderColor: color,
      color: Color.alphaBlend(color.withOpacity(0.18), c.glassFill),
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: captionStyle(c.text, size: 17, weight: FontWeight.w800))),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(text, style: captionStyle(c.textSecondary, size: 12)),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Row(children: [
          Icon(icon, size: 15, color: c.textSecondary),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: numStyle(22, c.text))),
      ]),
    );
  }
}
