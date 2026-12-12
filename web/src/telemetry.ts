import { useCallback, useEffect, useRef, useState } from 'react'
import { isBlocked, serverUrl, type Settings } from './settings'

export type Level = 'normal' | 'warning' | 'critical'
export type Reason = 'ok' | 'ai' | 'fast' | 'hot' | 'critical' | 'risk' | 'checking' | 'fault' | 'hard' | 'blocked'

/** What each live source is called on the page. The scooter is our MATLAB model, laid out like an Ola S1 Pro. */
export const NAMES = { hardware: '4S pack', scooter: 'Ola S1 Pro', model: 'Ola S1 Pro model' } as const

/** Same limits as the MATLAB model and the server. */
export const LIMITS = { warm: 45, critical: 60, rate: 0.1 }

/** The battery check-up, run by the ESP32: hardware/ev_monitor/checkup.h */
export type Check = {
  phase: 'load_off' | 'fan_on' | 'done'
  left: number
  heating: number | null   // degrees C per second with the load off
  cooling: number | null
  verdict: 'none' | 'cell_fault' | 'hard_use' | 'blocked' | 'unsure'
}

export type Sample = {
  x: number              // seconds, for charts
  temp: number
  rate: number           // degrees C per second
  ambient: number | null
  volts: number
  amps: number
  watts: number
  heat: number | null
  soc: number | null     // null = no battery connected
  risk: number           // 0 to 1
  toCritical: number | null // seconds
  riskFrom: string       // where the risk number came from
  level: Level
  reason: Reason
  charging: boolean
  check: Check | null
  ride: string | null    // name of the simulated ride, if it is one
  trip: number | null    // MATLAB riding a trip from the Trip page: its number
  km: number | null      // and how far it has got
  kmh: number | null
  t: number | null       // ride time, s
}

export type Link = 'connecting' | 'live' | 'offline' | 'sim'
export type AlertEvent = { id: number; clock: Date; level: Level; reason: Reason; temp: number; rate: number; simulated: boolean }
export type Playing = { id: string; speed: number; from: number; run: number; loop: boolean }

const KEEP = 1200
const clamp = (v: number) => Math.max(0, Math.min(1, v))
const rank = { normal: 0, warning: 1, critical: 2 }

/** The server's level can only be raised here, never lowered. */
function judge(temp: number, rate: number, risk: number, server: Level, check: Check | null): { level: Level; reason: Reason } {
  if (temp >= LIMITS.critical) return { level: 'critical', reason: 'critical' }
  if (check?.verdict === 'cell_fault') return { level: 'critical', reason: 'fault' }
  if (server === 'critical') return { level: 'critical', reason: 'risk' }
  if (check && check.phase !== 'done') return { level: 'warning', reason: 'checking' }
  if (check?.verdict === 'hard_use') return { level: 'warning', reason: 'hard' }
  if (check?.verdict === 'blocked') return { level: 'warning', reason: 'blocked' }
  if (rate >= LIMITS.rate) return { level: 'warning', reason: 'fast' }
  if (temp >= LIMITS.warm) return { level: 'warning', reason: 'hot' }
  if (server === 'warning' || risk >= 0.4) return { level: 'warning', reason: 'ai' }
  return { level: 'normal', reason: 'ok' }
}

function timeLeft(temp: number, rate: number) {
  if (temp >= LIMITS.critical) return 0
  return rate >= 0.02 ? (LIMITS.critical - temp) / rate : null
}

function readCheck(v: unknown): Check | null {
  const c = v as Check | null | undefined
  return c && ['load_off', 'fan_on', 'done'].includes(c.phase) ? c : null
}

const num = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : null)

/** Turns one server reply into a sample. Accepts both naming styles the team has used. */
export function fromServer(j: Record<string, unknown>, x: number, past: Sample[]): Sample {
  const temp = num(j.temperature) ?? num(j.cell_temperature)
  if (temp === null) throw new Error('The server reply has no temperature')
  let rate = num(j.temperature_gradient) ?? num(j.gradient)
  if (rate === null) {              // not sent: measure it over the last 10 s
    const old = past.find((s) => x - s.x <= 11)
    rate = old && x - old.x >= 8 ? (temp - old.temp) / (x - old.x) : 0
  }
  const volts = num(j.voltage) ?? 0
  const amps = num(j.current) ?? 0
  let risk = num(j.risk_probability) ?? num(j.risk) ?? 0
  if (risk > 1) risk /= 100
  const server: Level = j.status === 'critical' || j.status === 'warning' ? j.status : 'normal'
  const check = readCheck(j.check)
  const verdict = judge(temp, rate, risk, server, check)
  const minutes = num(j.time_to_critical_min) ?? num(j.time_to_critical)
  return {
    x, temp, rate, volts, amps, risk: clamp(risk),
    ambient: num(j.ambient_temperature) ?? num(j.ambient_temp),
    watts: num(j.power) ?? volts * amps,
    heat: num(j.heat_generation),
    soc: volts < 5 ? null : num(j.soc),
    toCritical: verdict.level === 'critical' ? 0 : verdict.level === 'normal' ? null : minutes !== null && minutes <= 60 && rate > 0 ? minutes * 60 : timeLeft(temp, rate),
    riskFrom: check?.phase === 'done' && check.verdict !== 'unsure' ? 'Battery check-up' : j.risk_source === 'ai' ? 'AI model' : j.risk_source === 'warming up' ? 'AI is warming up' : j.risk_source === 'rules' ? 'Fixed limits only' : 'From the server',
    charging: j.charging === true, check, ride: typeof j.ride === 'string' ? j.ride : null,
    trip: num(j.trip), km: num(j.km), kmh: num(j.kmh), t: num(j.t),
    ...verdict,
  }
}

type RideData = Record<'t' | 'temp' | 'rate' | 'ambient' | 'volts' | 'amps' | 'watts' | 'heat' | 'soc' | 'risk', number[]> & { check?: ([Check['phase'], number, number | null, number | null, Check['verdict']] | null)[] }

function fromRide(d: RideData, k: number): Sample {
  const temp = d.temp[k], rate = d.rate[k]
  const risk = d.risk[k]       // scored by the AI in advance: see model/score_rides.py
  const c = d.check?.[k]
  const check: Check | null = c ? { phase: c[0], left: c[1], heating: c[2], cooling: c[3], verdict: c[4] } : null
  const verdict = judge(temp, rate, risk, risk >= 0.7 ? 'critical' : 'normal', check)
  return {
    x: d.t[k], temp, rate, ambient: d.ambient[k], volts: d.volts[k], amps: d.amps[k], watts: d.watts[k],
    heat: d.heat[k], soc: d.soc[k], risk, toCritical: verdict.level === 'critical' ? 0 : verdict.level === 'normal' ? null : timeLeft(temp, rate),
    riskFrom: check?.phase === 'done' ? 'Battery check-up' : k < 29 ? 'AI is warming up' : 'AI model', charging: false, check, ride: null, trip: null, km: null, kmh: null, t: d.t[k], ...verdict,
  }
}

export function useTelemetry(settings: Settings) {
  const { source, server } = settings
  const [samples, setSamples] = useState<Sample[]>([])
  const [link, setLink] = useState<Link>('connecting')
  const [problem, setProblem] = useState('')
  const [playing, setPlaying] = useState<Playing>({ id: 'city', speed: 1, from: 0, run: 0, loop: false })
  const [events, setEvents] = useState<AlertEvent[]>([])
  const [popup, setPopup] = useState<AlertEvent | null>(null)
  const previous = useRef<Level>('normal')
  const lastPopup = useRef({ warning: 0, critical: 0 })
  const settingsRef = useRef(settings)
  settingsRef.current = settings

  const notice = useCallback((s: Sample, simulated: boolean) => {
    const before = previous.current
    previous.current = s.level
    if (s.level === before) return
    if (s.level === 'normal') setPopup(null)
    const event: AlertEvent = { id: Date.now(), clock: new Date(), level: s.level, reason: s.reason, temp: s.temp, rate: s.rate, simulated }
    setEvents((all) => [event, ...all].slice(0, 50))
    if (s.level !== 'normal' && rank[s.level] > rank[before]) {
      if (Date.now() - lastPopup.current[s.level] < 20_000) return
      lastPopup.current[s.level] = Date.now()
      setPopup(event)
      if (settingsRef.current.vibration) navigator.vibrate?.(s.level === 'critical' ? [300, 120, 300] : 150)
      if (settingsRef.current.sound) beep(s.level === 'critical' ? 3 : 1)
    }
  }, [])

  const reset = useCallback(() => {
    setSamples([]); setPopup(null); setProblem('')
    previous.current = 'normal'
    lastPopup.current = { warning: 0, critical: 0 }
  }, [])

  // Live readings, through the server: from the ESP32 or from MATLAB
  useEffect(() => {
    if (source === 'sim') return
    const channel = source === 'matlab' ? 'matlab' : 'hardware'
    const silent = source === 'matlab' ? `The ${NAMES.model} is not running. In MATLAB, run stream_to_website or ride_from_website.` : `The server is on, but the ${NAMES.hardware} is not sending readings.`
    reset()
    setLink('connecting')
    if (!server) { setLink('offline'); setProblem('Add the server address in Settings.'); return }
    if (isBlocked(server)) { setLink('offline'); setProblem('This page is secure, so the server address must start with https.'); return }
    let stopped = false, stamp: unknown = null, lastNew = Date.now(), timer = 0
    const history: Sample[] = []
    const poll = async () => {
      try {
        const headers: HeadersInit = server.includes('ngrok') ? { 'ngrok-skip-browser-warning': '1' } : {}
        const res = await fetch(`${serverUrl(server)}/api/latest?source=${channel}`, { signal: AbortSignal.timeout(3000), headers, cache: 'no-store' })
        if (!res.ok) throw new Error(`The server answered with error ${res.status}.`)
        const j = await res.json() as Record<string, unknown>
        if (stopped) return
        if (typeof j.problem === 'string') {
          setLink('offline'); setProblem(j.problem)
          timer = window.setTimeout(poll, 1000)
          return
        }
        // The server keeps its last reading after the sender stops. Skip repeats and old ones.
        const old = (num(j.age_s) ?? 0) > 5 || (channel === 'matlab' && j.source !== 'matlab')
        if (!old && num(j.temperature) !== null && (j.timestamp === undefined || j.timestamp !== stamp)) {
          stamp = j.timestamp
          const s = fromServer(j, Date.now() / 1000, history)
          history.push(s)
          if (history.length > KEEP) history.shift()
          lastNew = Date.now()
          setSamples([...history]); setLink('live'); setProblem('')
          notice(s, channel === 'matlab')
        } else if (Date.now() - lastNew > 5000) {
          setLink('offline'); setProblem(silent)
        }
      } catch (err) {
        if (stopped) return
        if (Date.now() - lastNew > 5000 || !history.length) {
          setLink('offline')
          setProblem(err instanceof Error && err.message.startsWith('The server') ? err.message : 'Cannot reach the server.')
        }
      }
      if (!stopped) timer = window.setTimeout(poll, 1000)
    }
    poll()
    return () => { stopped = true; clearTimeout(timer) }
  }, [source, server, reset, notice])

  // Simulated ride, from the MATLAB model
  useEffect(() => {
    if (source !== 'sim') return
    reset()
    setLink('connecting')
    let stopped = false, timer = 0
    fetch(`/rides/${playing.id}.json`).then((r) => { if (!r.ok) throw new Error(); return r.json() }).then((d: RideData) => {
      if (stopped) return
      let k = playing.from
      const history: Sample[] = []
      for (let i = Math.max(0, k - 120); i < k; i++) history.push(fromRide(d, i))
      const step = () => {
        const s = fromRide(d, k)
        history.push(s)
        setSamples([...history]); setLink('sim')
        notice(s, true)
        k++
        if (k >= d.t.length) {
          if (playing.id !== 'city' && !playing.loop) return clearInterval(timer)
          k = 0; history.length = 0          // the normal ride repeats, and any ride on the Trip page
        }
      }
      step()
      timer = window.setInterval(step, 1000 / playing.speed)
    }).catch(() => { if (!stopped) { setLink('offline'); setProblem('Could not load the simulated ride.') } })
    return () => { stopped = true; clearInterval(timer) }
  }, [source, playing, reset, notice])

  const play = useCallback((id: string, speed = 1, from = 0, loop = false) => setPlaying((p) => ({ id, speed, from, loop, run: p.run + 1 })), [])
  return { samples, latest: samples.at(-1) ?? null, link, problem, playing, play, events, popup, closePopup: () => setPopup(null) }
}

/** Which senders are sending right now, for the dots on the source switch. */
export function useSenders(server: string) {
  const [senders, set] = useState({ hardware: false, matlab: false })
  useEffect(() => {
    if (!server || isBlocked(server)) return
    let stopped = false
    const look = () => fetch(`${serverUrl(server)}/api/sources`, { signal: AbortSignal.timeout(4000), cache: 'no-store' })
      .then((r) => r.ok ? r.json() : Promise.reject())
      .then((j) => { if (!stopped) set({ hardware: j.hardware === true, matlab: j.matlab === true }) })
      .catch(() => { if (!stopped) set({ hardware: false, matlab: false }) })
    look()
    const timer = window.setInterval(look, 4000)
    return () => { stopped = true; clearInterval(timer) }
  }, [server])
  return senders
}

export type Telemetry = ReturnType<typeof useTelemetry>

let audio: AudioContext | null = null
function beep(times: number) {
  try {
    audio ??= new AudioContext()
    for (let i = 0; i < times; i++) {
      const o = audio.createOscillator(), g = audio.createGain(), t = audio.currentTime + i * 0.28
      o.frequency.value = 880
      g.gain.setValueAtTime(0.15, t)
      g.gain.exponentialRampToValueAtTime(0.001, t + 0.22)
      o.connect(g).connect(audio.destination)
      o.start(t); o.stop(t + 0.22)
    }
  } catch { /* sound is blocked until the page is tapped */ }
}

export const COPY: Record<Reason, { title: string; detail: string; action: string }> = {
  ok: { title: 'Battery healthy', detail: 'Temperature is in the safe range', action: 'No action needed' },
  ai: { title: 'Early warning', detail: 'The AI sees unusual battery behaviour', action: 'Slow down and check' },
  checking: { title: 'Checking the battery', detail: 'Finding out why it is hot', action: 'Please wait' },
  fault: { title: 'Cell fault found', detail: 'It keeps heating with the load off', action: 'Stop and step away' },
  hard: { title: 'Hot from hard riding', detail: 'No cell fault found', action: 'Rest, then ride gently' },
  blocked: { title: 'Cooling is blocked', detail: 'The fan is not cooling it', action: 'Stop and clear the vents' },
  fast: { title: 'Heating too fast', detail: 'Rising faster than any normal ride', action: 'Slow down and pull over' },
  hot: { title: 'Battery hot', detail: `Above ${LIMITS.warm} °C`, action: 'Ease off and let it cool' },
  risk: { title: 'High fire risk', detail: 'Hot, and behaving abnormally', action: 'Stop when it is safe' },
  critical: { title: 'Battery overheating', detail: `Above the ${LIMITS.critical} °C limit`, action: 'Stop and step away' },
}

export function formatLeft(s: number | null) {
  if (s === null) return 'Clear'
  if (s <= 0) return 'Now'
  return s < 120 ? `${Math.round(s)} s` : `${Math.round(s / 60)} min`
}
