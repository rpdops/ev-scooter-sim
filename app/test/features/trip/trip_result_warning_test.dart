import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:voltra/core/theme/voltra_colors.dart';
import 'package:voltra/features/settings/domain/entities/app_settings.dart';
import 'package:voltra/features/settings/domain/repositories/settings_repository.dart';
import 'package:voltra/features/settings/presentation/providers/settings_provider.dart';
import 'package:voltra/features/telemetry/domain/entities/telemetry.dart';
import 'package:voltra/features/telemetry/domain/repositories/telemetry_repository.dart';
import 'package:voltra/features/telemetry/domain/usecases/telemetry_usecases.dart';
import 'package:voltra/features/trip/domain/entities/trip.dart';
import 'package:voltra/features/trip/domain/repositories/trip_repository.dart';
import 'package:voltra/features/trip/domain/usecases/plan_trip.dart';
import 'package:voltra/features/trip/presentation/pages/trip_result_page.dart';
import 'package:voltra/features/trip/presentation/providers/trip_provider.dart';

void main() {
  testWidgets(
      'shows the thermal warning above the route when forecast exceeds threshold',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = SettingsProvider(
      _FakeSettingsRepository(),
      TestConnection(_FakeTelemetryRepository()),
      const AppSettings(),
    );
    final trips = TripProvider(PlanTrip(_FakeTripRepository()))
      ..result = const TripResult(
        destination: 'Test destination',
        distanceKm: 20,
        duration: Duration(minutes: 40),
        energyPercent: 30,
        arrivalSoc: 40,
        startSoc: 70,
        verdict: TripVerdict.reachable,
        route: [RoutePoint(28.6139, 77.2090, 32), RoutePoint(28.6350, 77.2250, 51)],
        thermalForecast: [32, 44, 51],
        peakTemp: 51,
        warningMessage: 'A long uphill section may raise battery temperature.',
      );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<TripProvider>.value(value: trips),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: const [VoltraColors.dark]),
          builder: (context, child) => Overlay(
            initialEntries: [
              OverlayEntry(builder: (_) => child ?? const SizedBox.shrink()),
            ],
          ),
          home: const TripResultPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thermal warning on this route'), findsOneWidget);
    expect(find.text('Forecast peak: 51.0°C'), findsOneWidget);
    expect(find.text('A long uphill section may raise battery temperature.'),
        findsOneWidget);

    trips.result = const TripResult(
      destination: 'Test destination',
      distanceKm: 20,
      duration: Duration(minutes: 40),
      energyPercent: 30,
      arrivalSoc: 40,
      startSoc: 70,
      verdict: TripVerdict.reachable,
      route: [RoutePoint(28.6139, 77.2090, 32), RoutePoint(28.6350, 77.2250, 44)],
      thermalForecast: [32, 40, 44],
      peakTemp: 44,
      warningMessage: null,
    );
    trips.notifyListeners();
    await tester.pumpAndSettle();

    expect(find.text('Thermal warning on this route'), findsNothing);
    expect(find.text('Forecast peak: 51.0°C'), findsNothing);
    expect(find.text('A long uphill section may raise battery temperature.'),
        findsNothing);

    settings.dispose();
    trips.dispose();
  });
}

class _FakeSettingsRepository implements SettingsRepository {
  @override
  AppSettings load() => const AppSettings();

  @override
  Future<void> save(AppSettings settings) async {}
}

class _FakeTelemetryRepository implements TelemetryRepository {
  @override
  Stream<Telemetry> watch({required bool simulate, required String address}) =>
      const Stream<Telemetry>.empty();

  @override
  Future<bool> testConnection(String address) async => false;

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
