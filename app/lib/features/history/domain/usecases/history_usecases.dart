import '../entities/charging_session.dart';
import '../repositories/history_repository.dart';

class GetChargingSessions {
  const GetChargingSessions(this._repo);
  final HistoryRepository _repo;
  Future<List<ChargingSession>> call() => _repo.sessions();
}

class GetChargingSession {
  const GetChargingSession(this._repo);
  final HistoryRepository _repo;
  Future<ChargingSession?> call(String id) => _repo.byId(id);
}
