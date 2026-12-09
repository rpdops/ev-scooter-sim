// Range estimate. Same constants as matlab/scooter_params.m.
const P = { mass: 200, g: 9.81, crr: 0.015, cda: 0.5, rho: 1.15, drive: 0.85, regen: 0.4, aux: 60, packWh: 3978 }

export type Trip = { km: number; speed: number; passenger: boolean; climb: number; city: boolean }

/** Battery energy per km. climb = metres gained over the whole trip. */
export function whPerKm({ km, speed, passenger, climb, city }: Trip) {
  const m = P.mass + (passenger ? 70 : 0)
  const v = speed / 3.6
  const force = P.crr * m * P.g + 0.5 * P.rho * P.cda * v * v + m * P.g * (climb / (km * 1000))
  const wheel = force * 1000                         // joules per km
  const road = wheel > 0 ? wheel / P.drive : wheel * P.regen
  const stops = city ? 1.6 * 0.525 * m * v * v * (1 / P.drive - P.regen) : 0
  const lights = (P.aux / v) * 1000 + (city ? P.aux * 45 : 0)
  return Math.max(5, (road + stops + lights) / 3600)
}

export function planTrip(trip: Trip, soc: number) {
  const wh = whPerKm(trip)
  const available = (P.packWh * soc) / 100
  return { wh, range: available / wh, arriveSoc: soc - ((wh * trip.km) / P.packWh) * 100 }
}
