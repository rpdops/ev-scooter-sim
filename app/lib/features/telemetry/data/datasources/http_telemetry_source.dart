import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/constants/thresholds.dart';
import '../../domain/entities/telemetry.dart';
import 'telemetry_source.dart';

/// Polls the FastAPI server about once per second.
class HttpTelemetrySource implements TelemetrySource {
  HttpTelemetrySource(this.address);

  final String address;
  final _controller = StreamController<Telemetry>.broadcast();
  Timer? _timer;
  bool _busy = false;
  Object? _lastStamp;

  @override
  Stream<Telemetry> stream() {
    _timer ??= Timer.periodic(ApiConfig.pollEvery, (_) => _poll());
    Future<void>.delayed(Duration.zero, _poll);
    return _controller.stream;
  }

  static Uri _liveUri(String address) {
    var raw = address.trim();
    if (!raw.contains('://')) raw = 'http://$raw';
    final base = Uri.parse(raw);
    var basePath = base.path;
    while (basePath.endsWith('/')) {
      basePath = basePath.substring(0, basePath.length - 1);
    }
    final livePath = ApiConfig.livePath.startsWith('/')
        ? ApiConfig.livePath
        : '/${ApiConfig.livePath}';
    final path =
        basePath.isEmpty || basePath == '/' ? livePath : '$basePath$livePath';
    return base.replace(path: path, query: null, fragment: null);
  }

  Future<void> _poll() async {
    if (_busy || _controller.isClosed) return;
    _busy = true;
    try {
      final res = await http.get(_liveUri(address)).timeout(ApiConfig.timeout);
      if (res.statusCode != 200) {
        throw http.ClientException('HTTP ${res.statusCode}');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (json.isEmpty) throw const FormatException('No readings yet');
      // The server keeps answering with its last reading after the hardware
      // stops. Skip repeats, so the app shows "Offline" and not old data.
      final stamp = json['timestamp'];
      if (stamp != null && stamp == _lastStamp) return;
      _lastStamp = stamp;
      if (!_controller.isClosed) _controller.add(Telemetry.fromJson(json));
    } catch (e) {
      if (!_controller.isClosed) _controller.addError(e);
    } finally {
      _busy = false;
    }
  }

  static Future<bool> ping(String address) async {
    try {
      final res = await http
          .get(_liveUri(address))
          .timeout(const Duration(seconds: 3));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}
