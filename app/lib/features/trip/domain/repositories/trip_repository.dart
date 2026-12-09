import '../entities/trip.dart';

abstract class TripRepository {
  Future<TripResult> plan(TripRequest request);
}
