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


export const RESERVE = 10   // % we want left on arrival

export type RoadTrip = { km: number; speed: number; passenger: boolean; city: boolean; ascent: number; descent: number }

/** A real route: riding energy on the flat, plus the hills (some energy comes back going down). */
export function planRoad(t: RoadTrip, soc: number) {
  const m = P.mass + (t.passenger ? 70 : 0)
  const flat = whPerKm({ ...t, climb: 0 }) * t.km
  const hills = (m * P.g * (t.ascent / P.drive - t.descent * P.regen)) / 3600
  const total = Math.max(0, flat + hills)
  const used = (total / P.packWh) * 100
  const whKm = total / Math.max(0.1, t.km)
  return { total, whKm, used, arriveSoc: soc - used, range: ((P.packWh * soc) / 100) / Math.max(5, whKm), needed: used + RESERVE }
}

/** The fastest speed, in steps of 5 km/h, that still arrives with the reserve. null = not even at 20. */
export function fastestSpeed(t: RoadTrip, soc: number) {
  for (let s = 80; s >= 20; s -= 5) if (planRoad({ ...t, speed: s }, soc).arriveSoc >= RESERVE) return s
  return null
}
