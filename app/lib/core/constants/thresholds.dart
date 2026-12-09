/// Single source of truth for every threshold in the brief (section 6).
class Thresholds {
  Thresholds._();

  static const double riskWarning = 0.40;
  static const double riskCritical = 0.70;
  static const double tempWarning = 45.0;
  static const double tempCritical = 60.0;

  /// Gradient (°C/s) above which the "Rising fast" label is shown.
  static const double gradientFast = 0.30;

  /// No data for this long => Disconnected.
  static const Duration disconnectAfter = Duration(seconds: 4);

  /// Alerts fire once per event, then stay quiet for this long.
  static const Duration alertCooldown = Duration(seconds: 30);

  /// AI warm-up window after the server starts.
  static const Duration calibrationReal = Duration(seconds: 30);
  static const Duration calibrationDemo = Duration(seconds: 4);
}

class ApiConfig {
  ApiConfig._();

  /// Align these with the FastAPI routes (main.py).
  static const String livePath =
      String.fromEnvironment('LIVE_PATH', defaultValue: '/api/latest');

  /// Set when the website is built. Empty = open in demo mode.
  static const String serverUrl = String.fromEnvironment('SERVER_URL');
  static const Duration pollEvery = Duration(seconds: 1);
  static const Duration timeout = Duration(seconds: 3);
}
