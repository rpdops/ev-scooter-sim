import 'package:shared_preferences/shared_preferences.dart';

import 'features/history/data/history_repository_impl.dart';
import 'features/history/domain/repositories/history_repository.dart';
import 'features/settings/data/settings_repository_impl.dart';
import 'features/settings/domain/entities/app_settings.dart';
import 'features/settings/domain/repositories/settings_repository.dart';
import 'features/telemetry/data/repositories/telemetry_repository_impl.dart';
import 'features/telemetry/domain/repositories/telemetry_repository.dart';
import 'features/trip/data/trip_repository_impl.dart';
import 'features/trip/domain/repositories/trip_repository.dart';

/// Composition root: the only place that knows concrete implementations.
class Dependencies {
  const Dependencies({
    required this.settings,
    required this.initialSettings,
    required this.telemetry,
    required this.history,
    required this.trip,
  });

  final SettingsRepository settings;
  final AppSettings initialSettings;
  final TelemetryRepository telemetry;
  final HistoryRepository history;
  final TripRepository trip;
}

class Injection {
  Injection._();

  static Future<Dependencies> create() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsRepositoryImpl(prefs);
    return Dependencies(
      settings: settings,
      initialSettings: settings.load(),
      telemetry: TelemetryRepositoryImpl(),
      history: HistoryRepositoryImpl(),
      trip: TripRepositoryImpl(),
    );
  }
}
