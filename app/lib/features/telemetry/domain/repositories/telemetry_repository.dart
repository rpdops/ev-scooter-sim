import '../entities/telemetry.dart';

abstract class TelemetryRepository {
  /// Starts (or restarts) the live feed. Any previous feed is closed.
  Stream<Telemetry> watch({required bool simulate, required String address});

  Future<bool> testConnection(String address);

  /// Scripted Normal → Warning → Critical → Recovered run (simulation only).
  void runDemo();

  void disconnect();
}
