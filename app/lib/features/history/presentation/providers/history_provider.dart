import 'package:flutter/foundation.dart';

import '../../domain/entities/charging_session.dart';
import '../../domain/usecases/history_usecases.dart';

enum HistoryState { loading, ready, error }

class HistoryProvider extends ChangeNotifier {
  HistoryProvider(this._getAll, this._getOne);

  final GetChargingSessions _getAll;
  final GetChargingSession _getOne;

  HistoryState state = HistoryState.loading;
  List<ChargingSession> sessions = const [];

  Duration get averageDuration {
    if (sessions.isEmpty) return Duration.zero;
    final total = sessions.fold<int>(0, (a, s) => a + s.duration.inMinutes);
    return Duration(minutes: (total / sessions.length).round());
  }

  Future<void> load() async {
    state = HistoryState.loading;
    notifyListeners();
    try {
      sessions = await _getAll();
      state = HistoryState.ready;
    } catch (_) {
      state = HistoryState.error;
    }
    notifyListeners();
  }

  Future<ChargingSession?> find(String id) => _getOne(id);
}
