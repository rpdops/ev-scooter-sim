import 'package:flutter/material.dart';

import '../../../telemetry/domain/usecases/telemetry_usecases.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/settings_repository.dart';

enum ConnectionTest { idle, testing, success, failure }

class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._repo, this._testConnection, AppSettings initial) : _s = initial;

  final SettingsRepository _repo;
  final TestConnection _testConnection;
  AppSettings _s;

  ConnectionTest testState = ConnectionTest.idle;

  AppSettings get settings => _s;

  ThemeMode get themeMode => switch (_s.themeMode) {
        AppThemeMode.dark => ThemeMode.dark,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.system => ThemeMode.system,
      };

  void update(AppSettings Function(AppSettings) change) {
    _s = change(_s);
    _repo.save(_s);
    notifyListeners();
  }

  // ---- temperature unit helpers (data is always °C internally) ----
  String get unit => _s.fahrenheit ? '°F' : '°C';
  double toDisplay(double c) => _s.fahrenheit ? c * 9 / 5 + 32 : c;
  double deltaToDisplay(double c) => _s.fahrenheit ? c * 9 / 5 : c;
  String formatTemp(double c, {int digits = 0}) => '${toDisplay(c).toStringAsFixed(digits)}$unit';

  Future<void> testConnection() async {
    testState = ConnectionTest.testing;
    notifyListeners();
    final ok = await _testConnection(_s.serverAddress);
    testState = ok ? ConnectionTest.success : ConnectionTest.failure;
    notifyListeners();
  }

  void resetTest() {
    testState = ConnectionTest.idle;
    notifyListeners();
  }
}
