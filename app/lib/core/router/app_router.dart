import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/history/presentation/pages/history_page.dart';
import '../../features/history/presentation/pages/session_detail_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/telemetry/presentation/pages/details_page.dart';
import '../../features/telemetry/presentation/pages/home_page.dart';
import '../../features/telemetry/presentation/pages/splash_page.dart';
import '../../features/trip/presentation/pages/trip_planner_page.dart';
import '../../features/trip/presentation/pages/trip_result_page.dart';
import '../../shared/widgets/main_shell.dart';

class AppRouter {
  AppRouter._();

  static CustomTransitionPage<void> _fade(GoRouterState state, Widget child) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: child,
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
      );

  static GoRouter create() => GoRouter(
        initialLocation: '/splash',
        routes: [
          GoRoute(path: '/splash', pageBuilder: (c, s) => _fade(s, const SplashPage())),

          // Tabs (state preserved per branch)
          StatefulShellRoute.indexedStack(
            pageBuilder: (c, s, shell) => _fade(s, MainShell(shell: shell)),
            branches: [
              StatefulShellBranch(routes: [
                GoRoute(path: '/home', builder: (c, s) => const HomePage()),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(
                  path: '/trip',
                  builder: (c, s) => const TripPlannerPage(),
                  routes: [GoRoute(path: 'result', builder: (c, s) => const TripResultPage())],
                ),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(
                  path: '/history',
                  builder: (c, s) => const HistoryPage(),
                  routes: [
                    GoRoute(path: ':id', builder: (c, s) => SessionDetailPage(id: s.pathParameters['id']!)),
                  ],
                ),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/settings', builder: (c, s) => const SettingsPage()),
              ]),
            ],
          ),

          // Opened from a Home metric card or an alert; focused on one metric.
          GoRoute(
            path: '/details/:metric',
            builder: (c, s) => DetailsPage(
              key: ValueKey(s.pathParameters['metric']),
              initial: MetricKind.parse(s.pathParameters['metric']),
            ),
          ),
        ],
      );
}
