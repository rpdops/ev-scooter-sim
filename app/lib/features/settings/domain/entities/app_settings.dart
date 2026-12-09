enum AppThemeMode { dark, light, system }

class AppSettings {
  const AppSettings({
    this.alertsEnabled = true,
    this.sound = true,
    this.vibration = true,
    this.fahrenheit = false,
    this.simulate = true,
    this.themeMode = AppThemeMode.light,
    this.serverAddress = '192.168.1.10:8000',
  });

  final bool alertsEnabled;
  final bool sound;
  final bool vibration;
  final bool fahrenheit;

  /// true = built-in demo feed, false = real FastAPI server.
  final bool simulate;
  final AppThemeMode themeMode;
  final String serverAddress;

  AppSettings copyWith({
    bool? alertsEnabled,
    bool? sound,
    bool? vibration,
    bool? fahrenheit,
    bool? simulate,
    AppThemeMode? themeMode,
    String? serverAddress,
  }) =>
      AppSettings(
        alertsEnabled: alertsEnabled ?? this.alertsEnabled,
        sound: sound ?? this.sound,
        vibration: vibration ?? this.vibration,
        fahrenheit: fahrenheit ?? this.fahrenheit,
        simulate: simulate ?? this.simulate,
        themeMode: themeMode ?? this.themeMode,
        serverAddress: serverAddress ?? this.serverAddress,
      );
}
