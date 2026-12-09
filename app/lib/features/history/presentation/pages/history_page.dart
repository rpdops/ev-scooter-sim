import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/adaptive_grid.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/skeleton.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../providers/history_provider.dart';
import '../widgets/session_card.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final hp = context.watch<HistoryProvider>();
    final st = context.watch<SettingsProvider>();

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(builder: (context, cons) {
        final pad = r.pad;
        final maxCols = r.isUltraWide ? 4 : 3;

        Widget body;
        switch (hp.state) {
          case HistoryState.loading:
            body = ListView(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
              children: [
                AdaptiveGrid(
                  minTileWidth: 300,
                  maxColumns: maxCols,
                  spacing: r.gap,
                  children: const [
                    Skeleton(height: 150, radius: 16),
                    Skeleton(height: 150, radius: 16),
                    Skeleton(height: 150, radius: 16),
                  ],
                ),
              ],
            );
          case HistoryState.error:
            body = StateView(
              icon: Icons.error_outline_rounded,
              title: "Couldn't load sessions",
              message: 'Something went wrong while loading your charging history.',
              actionLabel: 'Retry',
              onAction: hp.load,
            );
          case HistoryState.ready:
            body = hp.sessions.isEmpty
                ? const StateView(
                    icon: Icons.battery_charging_full_rounded,
                    title: 'No charging sessions recorded yet',
                    message: 'Sessions are saved automatically after the battery has been charged.',
                  )
                : RefreshIndicator(
                    onRefresh: hp.load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(pad, 4, pad, 24),
                      children: [
                        AdaptiveGrid(
                          minTileWidth: 300,
                          maxColumns: maxCols,
                          spacing: r.gap,
                          children: [
                            for (final s in hp.sessions)
                              SessionCard(
                                session: s,
                                settings: st,
                                onTap: () => context.push('/history/${s.id}'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
        }

        return PageBody(
          maxWidth: r.maxContentWidth,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Charging history', style: captionStyle(c.text, size: 24, weight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  hp.state == HistoryState.ready
                      ? '${hp.sessions.length} sessions recorded'
                          '${hp.sessions.isEmpty ? '' : ' · avg ${Fmt.duration(hp.averageDuration)}'}'
                      : ' ',
                  style: captionStyle(c.textSecondary, size: 14, weight: FontWeight.w400),
                ),
              ]),
            ),
            Expanded(child: body),
          ]),
        );
      }),
    );
  }
}
