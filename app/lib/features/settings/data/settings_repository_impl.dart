import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/thresholds.dart';
import '../domain/entities/app_settings.dart';
import '../domain/repositories/settings_repository.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(this._prefs);
  final SharedPreferences _prefs;

  @override
  AppSettings load() {
    const d = AppSettings();
    // A link such as ...?server=http://192.168.1.5:8000 wins, then saved
    // settings, then the address the website was built with.
    final link = Uri.base.queryParameters['server']?.trim() ?? '';
    const built = ApiConfig.serverUrl;
    return AppSettings(
      alertsEnabled: _prefs.getBool('alerts') ?? d.alertsEnabled,
      sound: _prefs.getBool('sound') ?? d.sound,
      vibration: _prefs.getBool('vibration') ?? d.vibration,
      fahrenheit: _prefs.getBool('fahrenheit') ?? d.fahrenheit,
      simulate: link.isNotEmpty ? false : _prefs.getBool('simulate') ?? (built.isEmpty && d.simulate),
      themeMode: AppThemeMode.values.firstWhere(
        (e) => e.name == _prefs.getString('theme'),
        orElse: () => d.themeMode,
      ),
      serverAddress: link.isNotEmpty
          ? link
          : _prefs.getString('server') ?? (built.isEmpty ? d.serverAddress : built),
    );
  }

  @override
  Future<void> save(AppSettings s) async {
    await _prefs.setBool('alerts', s.alertsEnabled);
    await _prefs.setBool('sound', s.sound);
    await _prefs.setBool('vibration', s.vibration);
    await _prefs.setBool('fahrenheit', s.fahrenheit);
    await _prefs.setBool('simulate', s.simulate);
    await _prefs.setString('theme', s.themeMode.name);
    await _prefs.setString('server', s.serverAddress);
  }
}
