import '../../domain/entities/telemetry.dart';

abstract class TelemetrySource {
  Stream<Telemetry> stream();
  void dispose();
}
