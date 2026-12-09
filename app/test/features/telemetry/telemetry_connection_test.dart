import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voltra/features/settings/domain/entities/app_settings.dart';
import 'package:voltra/features/settings/domain/repositories/settings_repository.dart';
import 'package:voltra/features/settings/presentation/providers/settings_provider.dart';
import 'package:voltra/features/telemetry/data/datasources/http_telemetry_source.dart';
import 'package:voltra/features/telemetry/domain/entities/telemetry.dart';
import 'package:voltra/features/telemetry/domain/repositories/telemetry_repository.dart';
import 'package:voltra/features/telemetry/domain/usecases/telemetry_usecases.dart';
import 'package:voltra/features/telemetry/presentation/providers/telemetry_provider.dart';

void main() {
  group('HTTP telemetry connection', () {
    late HttpServer server;
    late Set<String> requestedPaths;

    setUp(() async {
      requestedPaths = {};
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requestedPaths.add(request.uri.path);
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'soc': 75,
          'voltage': 15.2,
          'current': 2.1,
          'temperature': 32.5,
          'risk': 0.1,
          'status': 'normal',
        }));
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    String host() => '127.0.0.1:${server.port}';

    test('accepts host-only and full base URLs', () async {
      expect(await HttpTelemetrySource.ping(host()), isTrue);
      expect(await HttpTelemetrySource.ping('http://${host()}/base/'), isTrue);
      expect(requestedPaths, containsAll(['/api/latest', '/base/api/latest']));
    });

    test('decodes telemetry from the configured API path', () async {
      final source = HttpTelemetrySource('http://${host()}/base');
      try {
        final sample =
            await source.stream().first.timeout(const Duration(seconds: 2));
        expect(sample.soc, 75);
        expect(sample.temperature, 32.5);
        expect(requestedPaths, contains('/base/api/latest'));
      } finally {
        source.dispose();
      }
    });
  });

  test('never shows demo telemetry when the configured backend is unavailable',
      () async {
    final repository = _FakeTelemetryRepository();
    final settings = SettingsProvider(
      _FakeSettingsRepository(),
      TestConnection(repository),
      const AppSettings(simulate: false, serverAddress: '127.0.0.1:1'),
    );
    final provider = TelemetryProvider(
      watch: WatchTelemetry(repository),
      runDemo: RunDemo(repository),
      settings: settings,
    );

    try {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(provider.latest, isNull);
      expect(provider.hasError, isTrue);
      expect(provider.isDemoAvailable, isFalse);
    } finally {
      provider.dispose();
      settings.dispose();
    }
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
  Stream<Telemetry> watch({required bool simulate, required String address}) {
    if (!simulate) {
      return Stream<Telemetry>.error(StateError('Backend unavailable'));
    }
    return Stream<Telemetry>.value(Telemetry(
      soc: 70,
      voltage: 15,
      current: 2,
      temperature: 32,
      risk: 0.1,
      timeToCritical: null,
      status: SafetyStatus.normal,
      charging: false,
      ambient: 27,
      powerW: 30,
      gradient: 0,
      heatGeneration: 4,
      timestamp: DateTime.now(),
    ));
  }

  @override
  Future<bool> testConnection(String address) async => false;

  @override
  void runDemo() {}

  @override
  void disconnect() {}
}
