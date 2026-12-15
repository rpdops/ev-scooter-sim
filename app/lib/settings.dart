import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// live = the ESP32 (4S pack). matlab = Simulink, streaming now. sim = rides saved in the app.
enum Source { live, matlab, sim }

class Settings {
  final Source source;
  final String server;
  final bool sound;
  final bool vibration;
  final bool fahrenheit;

  const Settings({required this.source, required this.server, this.sound = true, this.vibration = true, this.fahrenheit = false});

  Settings copyWith({Source? source, String? server, bool? sound, bool? vibration, bool? fahrenheit}) => Settings(
        source: source ?? this.source,
        server: server ?? this.server,
        sound: sound ?? this.sound,
        vibration: vibration ?? this.vibration,
        fahrenheit: fahrenheit ?? this.fahrenheit,
      );

  Map<String, Object> toJson() =>
      {'source': source.name, 'server': server, 'sound': sound, 'vibration': vibration, 'fahrenheit': fahrenheit};

  String get unit => fahrenheit ? '°F' : '°C';
}

/// The server address built in with --dart-define=SERVER_URL=https://... (the Render address).
const builtServer = String.fromEnvironment('SERVER_URL');

/// Holds the settings and saves them on the device.
class SettingsStore extends ChangeNotifier {
  static const _key = 'voltra-settings';
  Settings _value;
  SettingsStore(this._value);
  Settings get value => _value;

  /// A ?server= or ?source= link wins (website only), then saved settings, then the built-in address.
  static Future<SettingsStore> load() async {
    final built = builtServer.trim();
    var s = Settings(source: built.isNotEmpty ? Source.live : Source.sim, server: built);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
      s = Settings(
        source: Source.values.firstWhere((v) => v.name == saved['source'], orElse: () => s.source),
        server: saved['server'] as String? ?? s.server,
        sound: saved['sound'] as bool? ?? s.sound,
        vibration: saved['vibration'] as bool? ?? s.vibration,
        fahrenheit: saved['fahrenheit'] as bool? ?? s.fahrenheit,
      );
    } catch (_) {/* keep defaults */}
    if (kIsWeb) {
      final q = Uri.base.queryParameters;
      final link = q['server']?.trim();
      if (link != null && link.isNotEmpty) s = s.copyWith(source: Source.live, server: link);
      final asked = Source.values.where((v) => v.name == q['source']);
      if (asked.isNotEmpty) s = s.copyWith(source: asked.first);
    }
    return SettingsStore(s);
  }

  void update(Settings Function(Settings) change) {
    _value = change(_value);
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setString(_key, jsonEncode(_value.toJson()))).catchError((_) => false);
  }
}

String serverUrl(String address) {
  final a = address.trim().replaceAll(RegExp(r'/+$'), '');
  return RegExp(r'^https?://').hasMatch(a) ? a : 'http://$a';
}

/// Browsers block a secure page from reading an insecure server.
bool isBlocked(String address) {
  if (!kIsWeb) return false;
  final url = serverUrl(address);
  return Uri.base.scheme == 'https' && url.startsWith('http://') && !RegExp(r'^http://(localhost|127\.0\.0\.1)').hasMatch(url);
}

double toUnit(double c, bool f) => f ? c * 1.8 + 32 : c;
String showTemp(double c, bool f, [int digits = 1]) => toUnit(c, f).toStringAsFixed(digits);
