import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/adaptive_grid.dart';
import '../../../../shared/widgets/battery_bar.dart';
import '../../../../shared/widgets/connection_indicator.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/status_ui.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/telemetry.dart';
import '../providers/telemetry_provider.dart';
import '../widgets/data_strip.dart';
import '../widgets/metric_card.dart';
import '../widgets/risk_gauge.dart';
import '../widgets/status_banner.dart';
import '../widgets/vehicle_hero.dart';

/// Adaptive dashboard:
/// - Mobile (< 760): single column
/// - Tablet / Desktop (760–1499): 2-column bento layout
/// - Ultra-wide / 4K (>= 1500): 3-column bento layout
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final tp = context.watch<TelemetryProvider>();
    final st = context.watch<SettingsProvider>();
    final t = tp.latest;

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(builder: (context, cons) {
        final w = cons.maxWidth;
        final threeCol = w >= 1500;
        final twoCol = w >= 760 && !threeCol;
        final pad = r.pad;
        final gap = r.gap;

        if (tp.hasError) {
          return PageBody(
            maxWidth: 640,
            child: Column(children: [
              Padding(padding: EdgeInsets.fromLTRB(pad, 8, pad, 0), child: const _Header()),
              Expanded(
                child: StateView(
                  icon: Icons.cloud_off_rounded,
                  title: 'No live battery data',
                  message: 'Check that the server is running and the hardware is plugged in. The server address is in Settings.',
                  actionLabel: 'Retry',
                  onAction: tp.retry,
                ),
              ),
            ]),
          );
        }

        final banner = StatusBanner(
          status: tp.status,
          charging: t?.charging ?? false,
          calibrating: tp.isCalibrating,
        );
        final hero = VehicleHero(
          status: tp.status,
          soc: t?.soc,
          charging: t?.charging ?? false,
          loading: tp.isLoading,
          faded: tp.isStale,
        );
        final gauge = RiskGauge(
          risk: t?.risk,
          calibrating: tp.isCalibrating,
          loading: tp.isLoading,
          faded: tp.isStale,
        );
        final metrics = _MetricGrid(tp: tp, st: st);
        final strip = DataStrip(
          loading: tp.isLoading,
          faded: tp.isStale,
          items: [
            StripItem('Voltage', t == null ? '--' : '${Fmt.n1(t.voltage)} V'),
            StripItem(
              'Current',
              t == null ? '--' : (t.charging ? '${Fmt.n1(t.current.abs())} A' : '${Fmt.signed1(t.current)} A'),
              sub: t == null ? null : (t.charging ? 'Charging' : (t.current > 0.1 ? 'Discharging' : 'Idle')),
            ),
            StripItem('Power', t == null ? '--' : '${Fmt.n0(t.powerW)} W'),
          ],
        );
        final extras = <Widget>[
          if (tp.isDemoAvailable)
            Padding(
              padding: EdgeInsets.only(top: gap),
              child: OutlinedButton.icon(
                onPressed: tp.isStale ? null : tp.runDemo,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Run live safety demo'),
              ),
            ),
          if (tp.isStale && t != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Last known values are shown faded. Reconnecting…',
                textAlign: TextAlign.center,
                style: captionStyle(c.textSecondary, size: 12),
              ),
            ),
        ];

        final List<Widget> children;
        if (threeCol) {
          children = [
            const _Header(),
            SizedBox(height: gap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 10,
                child: Column(children: [
                  banner,
                  SizedBox(height: gap),
                  hero,
                ]),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 9,
                child: Column(children: [
                  gauge,
                  ...extras,
                ]),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 10,
                child: Column(children: [
                  metrics,
                  SizedBox(height: gap),
                  strip,
                ]),
              ),
            ]),
          ];
        } else if (twoCol) {
          children = [
            const _Header(),
            SizedBox(height: gap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 11,
                child: Column(children: [
                  banner,
                  SizedBox(height: gap),
                  hero,
                  SizedBox(height: gap),
                  gauge,
                ]),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 10,
                child: Column(children: [
                  metrics,
                  SizedBox(height: gap),
                  strip,
                  ...extras,
                ]),
              ),
            ]),
          ];
        } else {
          children = [
            const _Header(),
            SizedBox(height: gap),
            banner,
            SizedBox(height: gap),
            hero,
            SizedBox(height: gap),
            gauge,
            SizedBox(height: gap),
            metrics,
            SizedBox(height: gap),
            strip,
            ...extras,
          ];
        }

        return PageBody(
          maxWidth: threeCol ? 1880 : (twoCol ? 1200 : 640),
          child: ListView(
            padding: EdgeInsets.fromLTRB(pad, 10, pad, 24),
            children: children,
          ),
        );
      }),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Row(children: [
      Image.asset(
        'assets/images/logo.png',
        width: 30,
        height: 30,
        errorBuilder: (_, __, ___) => const Icon(Icons.bolt_rounded, color: VoltraColors.accent, size: 30),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          'VOLTRA',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: captionStyle(c.text, size: 22, weight: FontWeight.w800, letterSpacing: 3),
        ),
      ),
      const SizedBox(width: 8),
      const ConnectionIndicator(),
    ]);
  }
}

/// Temperature · Charge · Time to critical.
class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.tp, required this.st});
  final TelemetryProvider tp;
  final SettingsProvider st;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final t = tp.latest;
    final loading = tp.isLoading;
    final faded = tp.isStale;

    final trend = t?.trend ?? Trend.steady;
    final (trendIcon, trendLabel) = switch (trend) {
      Trend.rising => (Icons.trending_up_rounded, 'Rising'),
      Trend.falling => (Icons.trending_down_rounded, 'Falling'),
      Trend.steady => (Icons.trending_flat_rounded, 'Steady'),
    };
    final Color? tempBorder =
        (t == null || tp.isCalibrating || t.status == SafetyStatus.normal) ? null : t.status.color;

    final ttc = t?.timeToCritical;
    final String ttcValue;
    final String ttcFooter;
    Color? ttcColor;
    IconData ttcIcon = Icons.timer_outlined;
    if (t == null) {
      ttcValue = '--';
      ttcFooter = '';
    } else if (ttc == null) {
      ttcValue = 'Safe';
      ttcFooter = 'No danger expected';
      ttcIcon = Icons.check_circle_outline_rounded;
    } else if (ttc == 0) {
      ttcValue = 'NOW';
      ttcFooter = 'Critical now';
      ttcColor = VoltraColors.critical;
      ttcIcon = Icons.error_outline_rounded;
    } else {
      ttcValue = '$ttc min';
      ttcFooter = 'until critical';
      ttcColor = VoltraColors.warning;
    }

    Widget footerText(String s, {Color? color, IconData? icon}) => Row(children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color ?? c.textSecondary), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              s,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: captionStyle(color ?? c.textSecondary, size: 12, weight: FontWeight.w600),
            ),
          ),
        ]);

    return AdaptiveGrid(
      minTileWidth: 110,
      maxColumns: 3,
      spacing: 12,
      children: [
        MetricCard(
          title: 'Temperature',
          icon: Icons.thermostat_rounded,
          value: t == null ? '--' : st.formatTemp(t.temperature),
          loading: loading,
          faded: faded,
          borderColor: tempBorder,
          onTap: () => context.push('/details/temperature'),
          footer: footerText(trendLabel, icon: trendIcon),
        ),
        MetricCard(
          title: 'Charge',
          icon: (t?.charging ?? false) ? Icons.bolt_rounded : Icons.battery_5_bar_rounded,
          value: t == null ? '--' : '${t.soc.round()}%',
          loading: loading,
          faded: faded,
          onTap: () => context.push('/details/charge'),
          footer: t == null
              ? null
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BatteryBar(percent: t.soc, charging: t.charging),
                  if (t.charging) ...[
                    const SizedBox(height: 4),
                    footerText('Charging', color: const Color(0xFF93C5FD), icon: Icons.bolt_rounded),
                  ],
                ]),
        ),
        MetricCard(
          title: 'Time to critical',
          icon: ttcIcon,
          value: ttcValue,
          valueColor: ttcColor,
          loading: loading,
          faded: faded,
          borderColor: ttc == 0 ? VoltraColors.critical : null,
          onTap: () => context.push('/details/risk'),
          footer: ttcFooter.isEmpty ? null : footerText(ttcFooter, color: ttcColor),
        ),
      ],
    );
  }
}
