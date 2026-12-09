import '../entities/trip.dart';
import '../repositories/trip_repository.dart';

class PlanTrip {
  const PlanTrip(this._repo);
  final TripRepository _repo;
  Future<TripResult> call(TripRequest r) => _repo.plan(r);
}
