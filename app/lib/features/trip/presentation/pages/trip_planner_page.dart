import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/battery_bar.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../../telemetry/presentation/providers/telemetry_provider.dart';
import '../../domain/entities/trip.dart';
import '../providers/trip_provider.dart';
import '../widgets/route_map.dart';

/// Phase 2 — fully designed, backend not connected yet (mock estimates).
class TripPlannerPage extends StatefulWidget {
  const TripPlannerPage({super.key});

  @override
  State<TripPlannerPage> createState() => _TripPlannerPageState();
}

class _TripPlannerPageState extends State<TripPlannerPage> {
  late final TextEditingController _dest =
      TextEditingController(text: context.read<TripProvider>().destination);

  @override
  void dispose() {
    _dest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final trip = context.watch<TripProvider>();
    final tp = context.watch<TelemetryProvider>();
    final soc = tp.latest?.soc;
    final wide = r.width >= 960;

    final header = Row(children: [
      Expanded(
        child: Text(
          'Trip planner',
          style: captionStyle(c.text, size: 24, weight: FontWeight.w800),
        ),
      ),
      NeuPill(
        borderColor: VoltraColors.normal.withOpacity(0.6),
        child: Text(
          'LIVE GPS ROUTING',
          style: captionStyle(c.text, size: 10.5, weight: FontWeight.w700, letterSpacing: 0.8),
        ),
      ),
    ]);

    final searchAndMap = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _dest,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(hintText: 'Search destination', prefixIcon: Icon(Icons.search_rounded)),
        onChanged: trip.setDestination,
      ),
      SizedBox(height: r.gap),
      RouteMap(height: wide ? 280 : (r.compact ? 160 : 210)),
    ]);

    final controls = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Load', style: captionStyle(c.textSecondary, size: 13, weight: FontWeight.w600)),
      const SizedBox(height: 8),
      SegmentedButton<TripLoad>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: TripLoad.riderOnly, label: Text('Rider only'), icon: Icon(Icons.person_outline_rounded)),
          ButtonSegment(
              value: TripLoad.riderAndPassenger, label: Text('Rider + passenger'), icon: Icon(Icons.people_outline_rounded)),
        ],
        selected: {trip.load},
        onSelectionChanged: (v) => trip.setLoad(v.first),
        style: ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(48, 48))),
      ),
      SizedBox(height: r.gap),
      VCard(
        child: Row(children: [
          const NeuWell(
            radius: 10,
            padding: EdgeInsets.all(8),
            child: Icon(Icons.battery_5_bar_rounded, color: VoltraColors.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Current battery', style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600)),
              const SizedBox(height: 6),
              BatteryBar(percent: soc ?? 0, faded: soc == null),
            ]),
          ),
          const SizedBox(width: 12),
          Text(soc == null ? '--' : '${soc.round()}%', style: numStyle(24, c.text)),
        ]),
      ),
      SizedBox(height: r.gap),
      FilledButton.icon(
        onPressed: trip.canPlan && soc != null
            ? () async {
                final ok = await trip.plan(soc);
                if (ok && context.mounted) context.push('/trip/result');
              }
            : null,
        icon: trip.state == TripState.planning
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.route_rounded),
        label: const Text('Plan trip'),
      ),
      if (soc == null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Waiting for battery data…',
              textAlign: TextAlign.center, style: captionStyle(c.textSecondary, size: 12)),
        ),
      if (trip.state == TripState.error)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text("Couldn't plan this trip. Try again.",
              textAlign: TextAlign.center, style: captionStyle(VoltraColors.critical, size: 13, weight: FontWeight.w600)),
        ),
    ]);

    return SafeArea(
      bottom: false,
      child: PageBody(
        maxWidth: wide ? 1200 : 720,
        child: ListView(
          padding: EdgeInsets.fromLTRB(r.pad, 12, r.pad, 24),
          children: [
            header,
            SizedBox(height: r.gap),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 6, child: searchAndMap),
                SizedBox(width: r.gap),
                Expanded(flex: 5, child: controls),
              ])
            else ...[
              searchAndMap,
              SizedBox(height: r.gap),
              controls,
            ],
          ],
        ),
      ),
    );
  }
}
