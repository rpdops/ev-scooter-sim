import '../entities/telemetry.dart';
import '../repositories/telemetry_repository.dart';

class WatchTelemetry {
  const WatchTelemetry(this._repo);
  final TelemetryRepository _repo;

  Stream<Telemetry> call({required bool simulate, required String address}) =>
      _repo.watch(simulate: simulate, address: address);
}

class RunDemo {
  const RunDemo(this._repo);
  final TelemetryRepository _repo;

  void call() => _repo.runDemo();
}

class TestConnection {
  const TestConnection(this._repo);
  final TelemetryRepository _repo;

  Future<bool> call(String address) => _repo.testConnection(address);
}

class DisconnectTelemetry {
  const DisconnectTelemetry(this._repo);
  final TelemetryRepository _repo;

  void call() => _repo.disconnect();
}
