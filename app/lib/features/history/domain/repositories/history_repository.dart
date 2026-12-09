import '../entities/charging_session.dart';

abstract class HistoryRepository {
  /// Newest first.
  Future<List<ChargingSession>> sessions();
  Future<ChargingSession?> byId(String id);
}
