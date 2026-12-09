import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/thresholds.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/adaptive_grid.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/skeleton.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/threshold_line_chart.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/charging_session.dart';
import '../providers/history_provider.dart';

class SessionDetailPage extends StatefulWidget {
  const SessionDetailPage({super.key, required this.id});
  final String id;

  @override
  State<SessionDetailPage> createState() => _SessionDetailPageState();
}

class _SessionDetailPageState extends State<SessionDetailPage> {
  // Fetched once, so theme / unit changes do not trigger a reload.
  late final Future<ChargingSession?> _future = context.read<HistoryProvider>().find(widget.id);

  @override
  Widget build(BuildContext context) {
    final r = context.r;
    final st = context.watch<SettingsProvider>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/history'),
        ),
        title: const Text('Session detail'),
      ),
      body: SafeArea(
        child: FutureBuilder<ChargingSession?>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return ListView(
                padding: EdgeInsets.all(r.pad),
                children: const [Skeleton(height: 90, radius: 16), SizedBox(height: 12), Skeleton(height: 240, radius: 16)],
              );
            }
            final s = snap.data;
            if (s == null) {
              return const StateView(
                icon: Icons.search_off_rounded,
                title: 'Session not found',
                message: 'This charging session is no longer available.',
              );
            }
            return _Body(s: s, st: st);
          },
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.s, required this.st});
  final ChargingSession s;
  final SettingsProvider st;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final n = s.socSeries.length;
    final step = n > 1 ? s.duration.inSeconds / (n - 1) : 0.0;
    final times = List.generate(n, (i) => s.start.add(Duration(seconds: (step * i).round())));
    final incidentColor = s.hadCritical ? VoltraColors.critical : VoltraColors.warning;

    return LayoutBuilder(builder: (context, cons) {
      final pad = cons.maxWidth >= 600 ? 24.0 : r.pad;
      return PageBody(
        maxWidth: 1000,
        child: ListView(padding: EdgeInsets.fromLTRB(pad, 4, pad, 24), children: [
          VCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Fmt.date(s.start), style: captionStyle(c.text, size: 18, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              Wrap(spacing: 18, runSpacing: 8, children: [
                _Chip(Icons.schedule_rounded, Fmt.duration(s.duration)),
                _Chip(Icons.favorite_border_rounded, 'Battery health ${s.healthPercent.round()}%'),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          if (s.hadIncident) ...[
            VCard(
              borderColor: incidentColor,
              color: Color.alphaBlend(incidentColor.withOpacity(0.12), c.card),
              child: Row(children: [
                Icon(s.hadCritical ? Icons.local_fire_department_rounded : Icons.warning_amber_rounded,
                    color: incidentColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Incident: the battery entered ${s.hadCritical ? 'CRITICAL' : 'WARNING'} status '
                    'during this session (peak ${st.formatTemp(s.peakTemp, digits: 1)}).',
                    style: captionStyle(c.text, size: 14, weight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          AdaptiveRow(
            breakpoint: 720,
            children: [
              VCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('State of charge', style: captionStyle(c.text, size: 16, weight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ThresholdLineChart(
                    values: s.socSeries,
                    times: times,
                    color: VoltraColors.accent,
                    minY: 0,
                    maxY: 100,
                    format: (v) => '${v.toStringAsFixed(0)}%',
                    height: 160,
                  ),
                ]),
              ),
              VCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Temperature', style: captionStyle(c.text, size: 16, weight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ThresholdLineChart(
                    values: s.tempSeries.map(st.toDisplay).toList(),
                    times: times,
                    color: VoltraColors.accent,
                    minY: st.toDisplay(20),
                    maxY: st.toDisplay(60),
                    format: (v) => '${v.toStringAsFixed(1)}${st.unit}',
                    thresholds: [
                      ChartThreshold(
                        st.toDisplay(Thresholds.tempWarning),
                        VoltraColors.warning,
                        '${st.toDisplay(45).round()}${st.unit}',
                      ),
                    ],
                    height: 160,
                  ),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AdaptiveGrid(
            minTileWidth: 140,
            maxColumns: 4,
            children: [
              _Stat('Starting SOC', '${s.startSoc.round()}%'),
              _Stat('Ending SOC', '${s.endSoc.round()}%'),
              _Stat('Peak temperature', st.formatTemp(s.peakTemp, digits: 1)),
              _Stat('Average current', '${Fmt.n1(s.avgCurrent)} A'),
            ],
          ),
        ]),
      );
    });
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: c.textSecondary),
      const SizedBox(width: 6),
      Text(text, style: captionStyle(c.textSecondary, size: 14, weight: FontWeight.w600)),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: numStyle(24, c.text))),
      ]),
    );
  }
}
