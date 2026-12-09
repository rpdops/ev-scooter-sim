import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

import 'features/alerts/presentation/alert_layer.dart';
import 'features/history/domain/usecases/history_usecases.dart';
import 'features/history/presentation/providers/history_provider.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'features/telemetry/domain/usecases/telemetry_usecases.dart';
import 'features/telemetry/presentation/providers/telemetry_provider.dart';
import 'features/trip/domain/usecases/plan_trip.dart';
import 'features/trip/presentation/providers/trip_provider.dart';
import 'injection.dart';

class VoltraApp extends StatefulWidget {
  const VoltraApp({super.key, required this.deps});
  final Dependencies deps;

  @override
  State<VoltraApp> createState() => _VoltraAppState();
}

class _VoltraAppState extends State<VoltraApp> {
  late final GoRouter _router = AppRouter.create();
  late final SettingsProvider _settings = SettingsProvider(
    widget.deps.settings,
    TestConnection(widget.deps.telemetry),
    widget.deps.initialSettings,
  );

  @override
  Widget build(BuildContext context) {
    final d = widget.deps;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: _settings),
        ChangeNotifierProvider<TelemetryProvider>(
          create: (_) => TelemetryProvider(
            watch: WatchTelemetry(d.telemetry),
            runDemo: RunDemo(d.telemetry),
            settings: _settings,
          ),
        ),
        ChangeNotifierProvider<HistoryProvider>(
          create: (_) => HistoryProvider(GetChargingSessions(d.history), GetChargingSession(d.history))..load(),
        ),
        ChangeNotifierProvider<TripProvider>(create: (_) => TripProvider(PlanTrip(d.trip))),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, s, _) => MaterialApp.router(
          title: 'VOLTRA',
          debugShowCheckedModeBanner: false,
          routerConfig: _router,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: s.themeMode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              // Support larger system text, but cap so critical readings never clip.
              data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.35)),
              // Full width: each page adapts (bottom bar / rail, 1 or 2 columns).
              child: AlertLayer(router: _router, child: child ?? const SizedBox.shrink()),
            );
          },
        ),
      ),
    );
  }
}
