// Real places and roads, from free OpenStreetMap services that work straight from the browser:
//   Photon (komoot)   place search
//   OSRM              the road route between two places
//   Open-Meteo        ground height along the route, for the hills
// Only the two places are sent, never the battery data.
import type { LatLng } from './useRoute'

export type Place = { name: string; detail: string; at: LatLng }
export type RoadRoute = { km: number; path: LatLng[]; ascent: number; descent: number; carKmh: number }

const NAYA_RAIPUR: LatLng = [21.16, 81.79]   // search is biased here when nothing else is chosen

export async function searchPlaces(text: string, near: LatLng | null, signal: AbortSignal): Promise<Place[]> {
  const [lat, lon] = near ?? NAYA_RAIPUR
  const url = `https://photon.komoot.io/api/?q=${encodeURIComponent(text)}&limit=6&lang=en&lat=${lat}&lon=${lon}`
  const r = await fetch(url, { signal })
  if (!r.ok) throw new Error('search')
  const j = await r.json() as { features: { geometry: { coordinates: [number, number] }; properties: Record<string, string> }[] }
  return j.features.map(({ geometry, properties: p }) => ({
    name: p.name ?? p.street ?? 'Unnamed place',
    detail: [p.city ?? p.county, p.state, p.country].filter((s, i, all) => s && s !== p.name && all.indexOf(s) === i).join(', '),
    at: [geometry.coordinates[1], geometry.coordinates[0]],
  }))
}

export async function roadRoute(from: LatLng, to: LatLng, signal: AbortSignal): Promise<RoadRoute> {
  const url = `https://router.project-osrm.org/route/v1/driving/${from[1]},${from[0]};${to[1]},${to[0]}?overview=full&geometries=geojson`
  const r = await fetch(url, { signal })
  const j = await r.json() as { code: string; routes?: { distance: number; duration: number; geometry: { coordinates: [number, number][] } }[] }
  const best = j.routes?.[0]
  if (j.code !== 'Ok' || !best) throw new Error('route')
  const path = best.geometry.coordinates.map(([lng, lat]): LatLng => [lat, lng])
  const { ascent, descent } = await hills(path, signal).catch(() => ({ ascent: 0, descent: 0 }))
  return { km: best.distance / 1000, path, ascent, descent, carKmh: best.distance / Math.max(1, best.duration) * 3.6 }
}

/** Metres up and down along the route, from up to 100 evenly spaced heights. */
async function hills(path: LatLng[], signal: AbortSignal) {
  const n = Math.min(100, path.length)
  const pick = Array.from({ length: n }, (_, i) => path[Math.round((i * (path.length - 1)) / Math.max(1, n - 1))])
  const url = `https://api.open-meteo.com/v1/elevation?latitude=${pick.map((p) => p[0].toFixed(5)).join(',')}&longitude=${pick.map((p) => p[1].toFixed(5)).join(',')}`
  const r = await fetch(url, { signal })
  if (!r.ok) throw new Error('heights')
  const h = (await r.json() as { elevation: number[] }).elevation
  const smooth = h.map((_, i) => (h[Math.max(0, i - 1)] + h[i] + h[Math.min(h.length - 1, i + 1)]) / 3)   // map heights are a little noisy
  let ascent = 0, descent = 0
  for (let i = 1; i < smooth.length; i++) {
    const d = smooth[i] - smooth[i - 1]
    if (d > 0) ascent += d; else descent -= d
  }
  return { ascent, descent }
}

/** Distance in metres between two points (fine for the few km we need). */
export function metres(a: LatLng, b: LatLng) {
  const k = Math.cos(((a[0] + b[0]) / 2) * Math.PI / 180)
  return Math.hypot((b[0] - a[0]) * 110_540, (b[1] - a[1]) * 111_320 * k)
}

/** km still to go along the route from where you are now. */
export function kmLeft(path: LatLng[], here: LatLng) {
  let best = 0, bestD = Infinity
  path.forEach((p, i) => { const d = metres(p, here); if (d < bestD) { bestD = d; best = i } })
  let m = bestD
  for (let i = best; i < path.length - 1; i++) m += metres(path[i], path[i + 1])
  return { km: m / 1000, offRoute: bestD > 150 }
}
