import '../../domain/entities/telemetry.dart';
import '../../domain/repositories/telemetry_repository.dart';
import '../datasources/http_telemetry_source.dart';
import '../datasources/simulated_telemetry_source.dart';
import '../datasources/telemetry_source.dart';

class TelemetryRepositoryImpl implements TelemetryRepository {
  TelemetrySource? _source;

  @override
  Stream<Telemetry> watch({required bool simulate, required String address}) {
    _source?.dispose();
    _source = simulate ? SimulatedTelemetrySource() : HttpTelemetrySource(address);
    return _source!.stream();
  }

  @override
  Future<bool> testConnection(String address) => HttpTelemetrySource.ping(address);

  @override
  void runDemo() {
    final s = _source;
    if (s is SimulatedTelemetrySource) s.runDemo();
  }

  @override
  void disconnect() {
    _source?.dispose();
    _source = null;
  }
}
