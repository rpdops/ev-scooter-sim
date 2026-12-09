import 'package:flutter/foundation.dart';

import '../../domain/entities/trip.dart';
import '../../domain/usecases/plan_trip.dart';

enum TripState { idle, planning, done, error }

class TripProvider extends ChangeNotifier {
  TripProvider(this._plan);
  final PlanTrip _plan;

  String destination = '';
  TripLoad load = TripLoad.riderOnly;
  TripState state = TripState.idle;
  TripResult? result;

  void setDestination(String v) {
    destination = v;
    notifyListeners();
  }

  void setLoad(TripLoad l) {
    load = l;
    notifyListeners();
  }

  bool get canPlan => destination.trim().isNotEmpty && state != TripState.planning;

  Future<bool> plan(double socPercent) async {
    if (!canPlan) return false;
    state = TripState.planning;
    notifyListeners();
    try {
      result = await _plan(TripRequest(destination: destination.trim(), load: load, socPercent: socPercent));
      state = TripState.done;
    } catch (_) {
      state = TripState.error;
    }
    notifyListeners();
    return state == TripState.done;
  }
}
