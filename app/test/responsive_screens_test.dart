import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:voltra/core/theme/app_theme.dart';
import 'package:voltra/features/settings/domain/entities/app_settings.dart';
import 'package:voltra/features/settings/domain/repositories/settings_repository.dart';
import 'package:voltra/features/settings/presentation/pages/settings_page.dart';
import 'package:voltra/features/settings/presentation/providers/settings_provider.dart';
import 'package:voltra/features/telemetry/domain/entities/telemetry.dart';
import 'package:voltra/features/telemetry/domain/repositories/telemetry_repository.dart';
import 'package:voltra/features/telemetry/domain/usecases/telemetry_usecases.dart';
import 'package:voltra/features/telemetry/presentation/pages/details_page.dart';
import 'package:voltra/features/telemetry/presentation/pages/home_page.dart';
import 'package:voltra/features/telemetry/presentation/providers/telemetry_provider.dart';
import 'package:voltra/features/trip/domain/entities/trip.dart';
import 'package:voltra/features/trip/domain/repositories/trip_repository.dart';
import 'package:voltra/features/trip/domain/usecases/plan_trip.dart';
import 'package:voltra/features/trip/presentation/pages/trip_planner_page.dart';
import 'package:voltra/features/trip/presentation/providers/trip_provider.dart';

void main() {
  final viewports = <String, Size>{
    'mobile (390x844)': const Size(390, 844),
    'tablet (800x1024)': const Size(800, 1024),
    'desktop (1440x900)': const Size(1440, 900),
    '4K (3840x2160)': const Size(3840, 2160),
  };

  for (final entry in viewports.entries) {
    testWidgets('renders core pages cleanly on ${entry.key}', (tester) async {
      tester.view.physicalSize = entry.value;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeTelemetryRepository();
      final settings = SettingsProvider(
        _FakeSettingsRepository(),
        TestConnection(repo),
        const AppSettings(),
      );
      final telemetry = TelemetryProvider(
        WatchTelemetry(repo),
        TriggerDemo(repo),
        settings,
      );
      final trip = TripProvider(PlanTrip(_FakeTripRepository()));

      Widget wrap(Widget child) => MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<TelemetryProvider>.value(value: telemetry),
              ChangeNotifierProvider<TripProvider>.value(value: trip),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              home: Scaffold(body: child),
            ),
          );

      for (final page in [
        const HomePage(),
        const TripPlannerPage(),
        const SettingsPage(),
        const DetailsPage(initial: MetricKind.temperature),
      ]) {
        await tester.pumpWidget(wrap(page));
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
      }

      telemetry.dispose();
      settings.dispose();
      trip.dispose();
    });
  }
}

class _FakeSettingsRepository implements SettingsRepository {
  @override
  AppSettings load() => const AppSettings();

  @override
  Future<void> save(AppSettings settings) async {}
}

class _FakeTelemetryRepository implements TelemetryRepository {
  @override
  Stream<Telemetry> watch({required bool simulate, required String address}) => Stream.value(
        Telemetry(
          timestamp: DateTime(2026, 12, 2, 12, 0),
          temperature: 34.5,
          ambient: 27.0,
          voltage: 51.4,
          current: -2.5,
          soc: 78.0,
          risk: 0.18,
          calibrating: false,
          status: SafetyStatus.normal,
          trend: Trend.steady,
          gradient: 0.0,
          heatGeneration: 12.0,
          timeToCritical: null,
        ),
      );

  @override
  Future<bool> testConnection(String address) async => true;

  @override
  void runDemo() {}

  @override
  void disconnect() {}
}

class _FakeTripRepository implements TripRepository {
  @override
  Future<TripResult> plan(TripRequest request) async {
    throw UnimplementedError();
  }
}
