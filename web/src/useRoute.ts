import { useEffect, useRef, useState } from 'react'
import road from './demoRoute.json'
import { SEQ, predictPath, readModel, type PathModel, type XY } from './pathTracker'

export type LatLng = [number, number]
export type Route = {
  raw: LatLng[]; clean: LatLng[]; ahead: LatLng[]
  speed: number            // m/s
  km: number
  miss: number | null      // how far off the prediction made 10 s ago was, in metres
  status: string           // shown while there is no prediction yet
}
const EMPTY: Route = { raw: [], clean: [], ahead: [], speed: 0, km: 0, miss: null, status: '' }

let loading: Promise<PathModel> | null = null
const loadModel = () => (loading ??= fetch('/path_tracker.bin').then((r) => {
  if (!r.ok) throw new Error()
  return r.arrayBuffer()
}).then(readModel).catch((e) => { loading = null; throw e }))

export type Follow = { path: LatLng[]; kmh: number }

/** Follows the phone's GPS, or a made-up ride on a real road: the planned route if there is one. */
export function useRoute(source: 'phone' | 'demo' | null, follow: Follow | null = null) {
  const [route, setRoute] = useState<Route>(EMPTY)
  const plan = useRef(follow)
  plan.current = follow

  useEffect(() => {
    setRoute({ ...EMPTY, status: source === 'phone' ? 'Waiting for GPS' : 'Loading' })
    if (!source) return
    let stopped = false, timer = 0, watch = 0
    let lock: { release(): Promise<void> } | null = null
    let origin: LatLng | null = null
    let fix: { at: LatLng; when: number } | null = null
    const raw: XY[] = [], clean: XY[] = [], guesses: XY[][] = []
    let km = 0

    const toXY = ([lat, lng]: LatLng): XY => [(lng - origin![1]) * 111_320 * Math.cos((origin![0] * Math.PI) / 180), (lat - origin![0]) * 110_540]
    const toLL = ([x, y]: XY): LatLng => [origin![0] + y / 110_540, origin![1] + x / (111_320 * Math.cos((origin![0] * Math.PI) / 180))]

    const step = (model: PathModel, at: LatLng, show = true) => {
      origin ??= at
      raw.push(toXY(at))
      let ahead: XY[] = [], miss: number | null = null
      const n = raw.length
      const from = raw[Math.max(0, n - 6)], to = raw[n - 1]
      const speed = n > 1 ? Math.hypot(to[0] - from[0], to[1] - from[1]) / Math.min(5, n - 1) : 0
      if (n >= SEQ) {
        ahead = predictPath(model, raw.slice(-SEQ))
        const before = clean.at(-1)
        clean.push(ahead[0])
        if (before && speed > 1) km += Math.hypot(ahead[0][0] - before[0], ahead[0][1] - before[1]) / 1000
        guesses.push(ahead)
        const old = guesses.length > 10 ? guesses[guesses.length - 11][10] : null
        if (old) miss = Math.hypot(old[0] - ahead[0][0], old[1] - ahead[0][1])
      }
      if (show) setRoute({
        raw: raw.slice(-120).map(toLL), clean: clean.map(toLL), ahead: ahead.map(toLL), speed: speed < 0.7 ? 0 : speed, km, miss,
        status: n < SEQ ? `Learning your movement, ${SEQ - n} s left` : '',
      })
    }

    loadModel().then((model) => {
      if (stopped) return
      if (source === 'demo') {
        const f = plan.current
        const next = f && f.path.length > 1 ? demoRide(f.path, f.kmh / 3.6, false) : demoRide(road as LatLng[], 9.5, true)
        for (let i = 0; i < SEQ; i++) step(model, next(), false)
        timer = window.setInterval(() => step(model, next()), 1000)
        return
      }
      if (!navigator.geolocation) return setRoute({ ...EMPTY, status: 'This device has no GPS.' })
      ;(navigator as { wakeLock?: { request(t: 'screen'): Promise<typeof lock> } }).wakeLock?.request('screen').then((l) => { if (stopped) l?.release(); else lock = l }).catch(() => {})
      watch = navigator.geolocation.watchPosition(
        (p) => { fix = { at: [p.coords.latitude, p.coords.longitude], when: Date.now() } },
        (e) => setRoute((r) => ({ ...r, status: e.code === 1 ? 'Location is blocked. Allow it in your browser settings.' : 'Waiting for GPS' })),
        { enableHighAccuracy: true, maximumAge: 0 })
      timer = window.setInterval(() => {
        if (!fix) return
        if (Date.now() - fix.when > 10_000) {          // signal lost: start the 20 s window again
          if (raw.length) { raw.length = 0; guesses.length = 0 }
          return setRoute((r) => ({ ...r, ahead: [], speed: 0, miss: null, status: 'GPS signal lost' }))
        }
        step(model, fix.at)
      }, 1000)
    }).catch(() => { if (!stopped) setRoute({ ...EMPTY, status: 'Could not load the path tracker.' }) })

    return () => { stopped = true; clearInterval(timer); if (watch) navigator.geolocation.clearWatch(watch); lock?.release() }
  }, [source])

  return route
}

/** A scooter on a real road, with realistic GPS wobble. */
function demoRide(points: LatLng[], step: number, loop: boolean) {
  const scale = Math.cos((points[0][0] * Math.PI) / 180)
  const steps = points.slice(1).map((p, i) => Math.hypot((p[0] - points[i][0]) * 110_540, (p[1] - points[i][1]) * 111_320 * scale))
  const total = steps.reduce((a, b) => a + b, 0)
  let gone = 0, wx = 0, wy = 0
  const wobble = (w: number) => 0.8 * w + (Math.random() + Math.random() + Math.random() - 1.5) * 2
  return (): LatLng => {
    gone = loop ? (gone + step) % total : Math.min(total, gone + step)
    let left = gone, i = 0
    while (i < steps.length - 1 && left > steps[i]) left -= steps[i++]
    const k = steps[i] ? left / steps[i] : 0, [a, b] = [points[i], points[i + 1]]
    wx = wobble(wx); wy = wobble(wy)
    return [a[0] + (b[0] - a[0]) * k + wy / 110_540, a[1] + (b[1] - a[1]) * k + wx / (111_320 * scale)]
  }
}
