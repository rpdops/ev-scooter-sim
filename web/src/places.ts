// Real places and roads, from free OpenStreetMap services that work straight from the browser:
//   Nominatim, then Photon, then Open-Meteo   place search
//   OSRM              the road route between two places (the public demo server, then the
//                     FOSSGIS one that openstreetmap.org uses, if the first is busy or down)
//   Open-Meteo        ground height along the route, for the hills
// Only the two places are sent, never the battery data.
import type { LatLng } from './useRoute'

export type Place = { name: string; detail: string; at: LatLng }
export type RoadRoute = { km: number; path: LatLng[]; ascent: number; descent: number; profile: [number, number][]; carKmh: number }

const NAYA_RAIPUR: LatLng = [21.16, 81.79]   // search is biased here when nothing else is chosen

/** Tries each free search in turn, 7 s each, and keeps the first that finds something.
 *  Free servers sometimes refuse or stall a website, so one is not enough. */
export async function searchPlaces(text: string, near: LatLng | null, signal: AbortSignal): Promise<Place[]> {
  const at = near ?? NAYA_RAIPUR
  let why = 'no answer'
  for (const find of [nominatim, photon, openMeteo]) {
    if (signal.aborted) break
    const stop = new AbortController()
    const quit = () => stop.abort()
    signal.addEventListener('abort', quit)
    const timer = setTimeout(quit, 7000)
    try {
      const found = await find(text, at, stop.signal)
      if (found.length) return found
      why = 'nothing found'
    } catch (e) {
      if (signal.aborted) throw e
    } finally {
      clearTimeout(timer); signal.removeEventListener('abort', quit)
    }
  }
  if (why === 'nothing found') return []
  throw new Error(why)
}

const tidy = (name: string, parts: (string | undefined)[]) =>
  parts.filter((s, i, all): s is string => !!s && s !== name && all.indexOf(s) === i).join(', ')

/** OpenStreetMap's own search. Its rules: no search-as-you-type, at most one search a second. */
async function nominatim(text: string, [lat, lon]: LatLng, signal: AbortSignal): Promise<Place[]> {
  const box = [lon - 1, lat + 1, lon + 1, lat - 1].map((v) => v.toFixed(3)).join(',')   // prefer places within about 100 km
  const r = await fetch(`https://nominatim.openstreetmap.org/search?format=jsonv2&addressdetails=1&limit=6&accept-language=en&viewbox=${box}&q=${encodeURIComponent(text)}`, { signal })
  if (!r.ok) throw new Error(`${r.status}`)
  const j = await r.json() as { lat: string; lon: string; name?: string; display_name: string; address?: Record<string, string> }[]
  return j.map((p) => {
    const a = p.address ?? {}
    const name = p.name || p.display_name.split(',')[0]
    return { name, detail: tidy(name, [a.suburb, a.city ?? a.town ?? a.village ?? a.county, a.state]), at: [+p.lat, +p.lon] }
  })
}

async function photon(text: string, [lat, lon]: LatLng, signal: AbortSignal): Promise<Place[]> {
  const r = await fetch(`https://photon.komoot.io/api/?q=${encodeURIComponent(text)}&limit=6&lang=en&lat=${lat}&lon=${lon}`, { signal })
  if (!r.ok) throw new Error(`${r.status}`)
  const j = await r.json() as { features: { geometry: { coordinates: [number, number] }; properties: Record<string, string> }[] }
  return j.features.map(({ geometry: g, properties: p }) => {
    const name = p.name ?? p.street ?? 'Unnamed place'
    return { name, detail: tidy(name, [p.city ?? p.county, p.state, p.country]), at: [g.coordinates[1], g.coordinates[0]] }
  })
}

/** Towns and cities only, but very dependable. */
async function openMeteo(text: string, _near: LatLng, signal: AbortSignal): Promise<Place[]> {
  const r = await fetch(`https://geocoding-api.open-meteo.com/v1/search?count=6&language=en&name=${encodeURIComponent(text)}`, { signal })
  if (!r.ok) throw new Error(`${r.status}`)
  const j = await r.json() as { results?: { name: string; latitude: number; longitude: number; admin1?: string; admin2?: string; country?: string }[] }
  return (j.results ?? []).map((p) => ({ name: p.name, detail: tidy(p.name, [p.admin2, p.admin1, p.country]), at: [p.latitude, p.longitude] }))
}

const ROUTERS = ['https://router.project-osrm.org/route/v1/driving', 'https://routing.openstreetmap.de/routed-car/route/v1/driving']
type Osrm = { code: string; routes?: { distance: number; duration: number; geometry: { coordinates: [number, number][] } }[] }

/** fetch, but give up after `ms`, or when `signal` aborts. */
async function fetchWithin(url: string, signal: AbortSignal, ms: number) {
  const own = new AbortController()
  const stop = () => own.abort()
  signal.addEventListener('abort', stop)
  const timer = setTimeout(stop, ms)
  try { return await fetch(url, { signal: own.signal }) } finally { clearTimeout(timer); signal.removeEventListener('abort', stop) }
}

export async function roadRoute(from: LatLng, to: LatLng, signal: AbortSignal): Promise<RoadRoute> {
  let best: NonNullable<Osrm['routes']>[number] | undefined
  for (const base of ROUTERS) {               // a free server can be busy or down: try the next one
    if (signal.aborted) throw new Error('aborted')
    try {
      const r = await fetchWithin(`${base}/${from[1]},${from[0]};${to[1]},${to[0]}?overview=full&geometries=geojson`, signal, 12_000)
      if (!r.ok) continue
      const j = await r.json() as Osrm
      if (j.code === 'Ok' && j.routes?.[0]) { best = j.routes[0]; break }
      if (j.code === 'NoRoute') throw new Error('no road')    // a real answer: no road joins them
    } catch (e) {
      if (signal.aborted || (e as Error).message === 'no road') throw e
    }
  }
  if (!best) throw new Error('route')
  const path = best.geometry.coordinates.map(([lng, lat]): LatLng => [lat, lng])
  const { ascent, descent, profile } = await hills(path, signal).catch(() => ({ ascent: 0, descent: 0, profile: [] }))
  return { km: best.distance / 1000, path, ascent, descent, profile, carKmh: best.distance / Math.max(1, best.duration) * 3.6 }
}

/** Metres up and down along the route, from up to 100 evenly spaced heights. profile = [km along the road, height m]. */
async function hills(path: LatLng[], signal: AbortSignal) {
  const n = Math.min(100, path.length)
  const pick = Array.from({ length: n }, (_, i) => path[Math.round((i * (path.length - 1)) / Math.max(1, n - 1))])
  const url = `https://api.open-meteo.com/v1/elevation?latitude=${pick.map((p) => p[0].toFixed(5)).join(',')}&longitude=${pick.map((p) => p[1].toFixed(5)).join(',')}`
  const r = await fetchWithin(url, signal, 12_000)
  if (!r.ok) throw new Error('heights')
  const h = (await r.json() as { elevation: number[] }).elevation
  const smooth = h.map((_, i) => (h[Math.max(0, i - 1)] + h[i] + h[Math.min(h.length - 1, i + 1)]) / 3)   // map heights are a little noisy
  let ascent = 0, descent = 0
  for (let i = 1; i < smooth.length; i++) {
    const d = smooth[i] - smooth[i - 1]
    if (d > 0) ascent += d; else descent -= d
  }
  const along = [0]
  for (let i = 1; i < pick.length; i++) along.push(along[i - 1] + metres(pick[i - 1], pick[i]) / 1000)
  const total = pathKm(path), scale = along.at(-1)! > 0 ? total / along.at(-1)! : 1   // straight lines between samples are a bit short
  const profile = smooth.map((h, i): [number, number] => [+(along[i] * scale).toFixed(3), +h.toFixed(1)])
  return { ascent, descent, profile }
}

/** Length of a path in km. */
export function pathKm(path: LatLng[]) {
  let m = 0
  for (let i = 1; i < path.length; i++) m += metres(path[i - 1], path[i])
  return m / 1000
}

/** A point part of the way along a path (0 = start, 1 = end), for a scooter riding it. */
export function pointAlong(path: LatLng[]) {
  const ends = [0]
  for (let i = 1; i < path.length; i++) ends.push(ends[i - 1] + metres(path[i - 1], path[i]))
  const total = ends.at(-1)!
  return (share: number): LatLng => {
    const m = Math.max(0, Math.min(1, share)) * total
    let lo = 0, hi = ends.length - 1
    while (hi - lo > 1) { const mid = (lo + hi) >> 1; if (ends[mid] <= m) lo = mid; else hi = mid }
    const k = ends[hi] > ends[lo] ? (m - ends[lo]) / (ends[hi] - ends[lo]) : 0
    const [a, b] = [path[lo], path[hi] ?? path[lo]]
    return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k]
  }
}

/** Distance in metres between two points (fine for the few km we need). */
export function metres(a: LatLng, b: LatLng) {
  const k = Math.cos(((a[0] + b[0]) / 2) * Math.PI / 180)
  return Math.hypot((b[0] - a[0]) * 110_540, (b[1] - a[1]) * 111_320 * k)
}
