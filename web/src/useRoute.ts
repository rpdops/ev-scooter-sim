import { useEffect, useRef, useState } from 'react'
import { pointAlong } from './places'
import { SEQ, predictPath, readModel, type PathModel, type XY } from './pathTracker'

export type LatLng = [number, number]
export type Route = {
  raw: LatLng[]; clean: LatLng[]; ahead: LatLng[]
  speed: number            // m/s, in ride time
  km: number               // along the cleaned path
  miss: number | null      // how far off the prediction made 10 ride-seconds ago was, in metres
  status: string           // shown while there is no prediction yet
}
const EMPTY: Route = { raw: [], clean: [], ahead: [], speed: 0, km: 0, miss: null, status: '' }

let loading: Promise<PathModel> | null = null
const loadModel = () => (loading ??= fetch('/path_tracker.bin').then((r) => {
  if (!r.ok) throw new Error()
  return r.arrayBuffer()
}).then(readModel).catch((e) => { loading = null; throw e }))

/** A simulated ride along a road. share() says how far along it the scooter is now (0 to 1). */
export type Drive = { id: number; path: LatLng[]; share: () => number; pace: number }

const TICK = 250   // ms between map updates

/**
 * Turns the simulated scooter's progress into GPS-like readings, one per ride-second,
 * with realistic wobble, and runs the GRU path tracker on them: the cleaned path and
 * the next 10 seconds. pace = ride-seconds per real second (20 for a 20x ride).
 */
export function useRoute(drive: Drive | null) {
  const [route, setRoute] = useState<Route>(EMPTY)
  const live = useRef(drive)
  live.current = drive

  useEffect(() => {
    setRoute({ ...EMPTY, status: drive ? 'Loading' : '' })
    if (!drive) return
    let stopped = false, timer = 0
    const along = pointAlong(drive.path)
    const origin = drive.path[0]
    const cos = Math.cos((origin[0] * Math.PI) / 180)
    const toXY = ([lat, lng]: LatLng): XY => [(lng - origin[1]) * 111_320 * cos, (lat - origin[0]) * 110_540]
    const toLL = ([x, y]: XY): LatLng => [origin[0] + y / 110_540, origin[1] + x / (111_320 * cos)]
    const raw: XY[] = [], clean: XY[] = [], guesses: XY[][] = []
    let km = 0, last = 0, carry = 0, wx = 0, wy = 0
    let ahead: XY[] = [], miss: number | null = null
    const wobble = (w: number) => 0.8 * w + (Math.random() + Math.random() + Math.random() - 1.5) * 2   // about 3 m, like a phone GPS

    const step = (model: PathModel, share: number) => {
      wx = wobble(wx); wy = wobble(wy)
      const [x, y] = toXY(along(share))
      raw.push([x + wx, y + wy])
      if (raw.length > 400) raw.shift()
      const n = raw.length
      if (n < SEQ) return
      ahead = predictPath(model, raw.slice(-SEQ))
      const before = clean.at(-1)
      clean.push(ahead[0])
      if (before) km += Math.hypot(ahead[0][0] - before[0], ahead[0][1] - before[1]) / 1000
      guesses.push(ahead)
      if (guesses.length > 11) guesses.shift()
      const old = guesses.length === 11 ? guesses[0][10] : null
      if (old) miss = Math.hypot(old[0] - ahead[0][0], old[1] - ahead[0][1])
    }

    loadModel().then((model) => {
      if (stopped) return
      const tick = () => {
        const d = live.current
        if (!d) return
        carry += (d.pace * TICK) / 1000                     // ride-seconds that passed
        const n = Math.floor(carry)
        carry -= n
        if (!n) return
        const now = Math.max(last, Math.min(1, d.share()))  // never ride backwards
        for (let i = 1; i <= n; i++) step(model, last + ((now - last) * i) / n)
        const moved = raw.length > 6 ? Math.hypot(raw.at(-1)![0] - raw.at(-6)![0], raw.at(-1)![1] - raw.at(-6)![1]) / 5 : 0
        last = now
        setRoute({
          raw: raw.slice(-120).map(toLL), clean: clean.map(toLL), ahead: ahead.map(toLL),
          speed: moved < 0.7 ? 0 : moved, km, miss,
          status: raw.length < SEQ ? 'The path tracker is learning the movement' : '',
        })
      }
      timer = window.setInterval(tick, TICK)
    }).catch(() => { if (!stopped) setRoute({ ...EMPTY, status: 'Could not load the path tracker.' }) })

    return () => { stopped = true; clearInterval(timer) }
  }, [drive?.id])   // eslint-disable-line react-hooks/exhaustive-deps

  return route
}
