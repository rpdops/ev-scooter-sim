// Range estimate. Same constants as matlab/scooter_params.m.
const _mass = 200.0, _g = 9.81, _crr = 0.015, _cda = 0.5, _rho = 1.15, _drive = 0.85, _regen = 0.4, _aux = 60.0, packWh = 3978.0;

const reserve = 10.0; // % we want left on arrival

class RoadTrip {
  final double km, speed, ascent, descent;
  final bool passenger, city;
  const RoadTrip({required this.km, required this.speed, required this.passenger, required this.city, this.ascent = 0, this.descent = 0});
  RoadTrip copyWith({double? km, double? speed, double? ascent, double? descent}) => RoadTrip(
      km: km ?? this.km, speed: speed ?? this.speed, passenger: passenger, city: city, ascent: ascent ?? this.ascent, descent: descent ?? this.descent);
  RoadTrip share(double k) => copyWith(km: km * k, ascent: ascent * k, descent: descent * k);
}

/// Battery energy per km on the flat. climb = metres gained over the whole trip.
double whPerKm(double km, double speed, bool passenger, double climb, bool city) {
  final m = _mass + (passenger ? 70 : 0);
  final v = speed / 3.6;
  final force = _crr * m * _g + 0.5 * _rho * _cda * v * v + m * _g * (climb / (km * 1000));
  final wheel = force * 1000; // joules per km
  final road = wheel > 0 ? wheel / _drive : wheel * _regen;
  final stops = city ? 1.6 * 0.525 * m * v * v * (1 / _drive - _regen) : 0;
  final lights = (_aux / v) * 1000 + (city ? _aux * 45 : 0);
  final wh = (road + stops + lights) / 3600;
  return wh < 5 ? 5 : wh;
}

class Plan {
  final double total, whKm, used, arriveSoc, range, needed;
  const Plan(this.total, this.whKm, this.used, this.arriveSoc, this.range, this.needed);
}

/// A real route: riding energy on the flat, plus the hills (some energy comes back going down).
Plan planRoad(RoadTrip t, double soc) {
  final m = _mass + (t.passenger ? 70 : 0);
  final km = t.km <= 0 ? 0.001 : t.km;
  final flat = whPerKm(km, t.speed, t.passenger, 0, t.city) * t.km;
  final hills = (m * _g * (t.ascent / _drive - t.descent * _regen)) / 3600;
  final total = (flat + hills) < 0 ? 0.0 : flat + hills;
  final used = (total / packWh) * 100;
  final whKm = total / (t.km < 0.1 ? 0.1 : t.km);
  return Plan(total, whKm, used, soc - used, ((packWh * soc) / 100) / (whKm < 5 ? 5 : whKm), used + reserve);
}

/// The fastest speed, in steps of 5 km/h, that still arrives with the reserve. null = not even at 20.
int? fastestSpeed(RoadTrip t, double soc) {
  for (var s = 80; s >= 20; s -= 5) {
    if (planRoad(t.copyWith(speed: s.toDouble()), soc).arriveSoc >= reserve) return s;
  }
  return null;
}
