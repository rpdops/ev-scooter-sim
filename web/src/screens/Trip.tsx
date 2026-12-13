import { Suspense, lazy, useEffect, useMemo, useRef, useState } from 'react'
import { fastestSpeed, planRoad, RESERVE } from '../range'
import { roadRoute, searchPlaces, type Place, type RoadRoute } from '../places'
import { useRoute, type Drive, type LatLng } from '../useRoute'
import { COPY, NAMES, type Sample } from '../telemetry'
import { serverUrl, showTemp, type Source } from '../settings'
import { Choice, Icon } from '../ui'
import { ADVISED, RideStory, readRide, type Action, type RideEvent, type Tone, type WhatIf } from '../RideStory'
import type { Mark } from '../RouteMap'

const RouteMap = lazy(() => import('../RouteMap'))

const PACE = 20     // the ride plays 20x faster than real time
const PARKED = 'Parked, waiting for a trip'   // what ride_from_website sends between trips
const READY = ' · Trip ready'                 // scooter_live adds this to its fixed ride: it switches to a trip when one starts

type Road = { state: 'none' | 'loading' | 'ok' | 'error'; data?: RoadRoute }
/** A ride under way. matlab: MATLAB rides it in Simulink. saved: a saved recording plays while the scooter moves. */
type Ride = {
  n: number; mode: 'matlab' | 'saved'; id: number | null; began: number; soc0: number
  state: 'sending' | 'waiting' | 'riding' | 'done' | 'empty' | 'stopped' | 'error'
  msg: string; endKm: number | null; endSec?: number
}
type Props = {
  latest: Sample | null; source: Source; battery: string | null; fahrenheit: boolean; server: string
  savedRide: string; play: (id: string, speed?: number, from?: number, loop?: boolean) => void; onSource: (s: Source) => void
}

/** Plan a real trip, see if the charge is enough, then let MATLAB or a saved ride ride it on the map. */
export function Trip({ latest, source, battery, fahrenheit, server, savedRide, play, onSource }: Props) {
  const [from, setFrom] = useState<Place | null>(null)
  const [to, setTo] = useState<Place | null>(null)
  const [road, setRoad] = useState<Road>({ state: 'none' })
  const [speed, setSpeed] = useState(40)
  const [passenger, setPassenger] = useState(false)
  const [city, setCity] = useState(true)
  const [manualKm, setManualKm] = useState(25)
  const [ride, setRide] = useState<Ride | null>(null)
  const [, tick] = useState(0)
  const [events, setEvents] = useState<(RideEvent & { at: LatLng | null; mark: boolean })[]>([])
  const seen = useRef<{ level: Tone; action: Action; peak: number | null; whatIf: WhatIf | null }>({ level: 'normal', action: '', peak: null, whatIf: null })
  const latestRef = useRef(latest)
  const lastSec = useRef(0)
  const lastShare = useRef(0)
  latestRef.current = latest
  const d = road.data
  const hardware = source === 'live'

  useEffect(() => {
    if (!from || !to) return setRoad({ state: 'none' })
    const stop = new AbortController()
    setRoad({ state: 'loading' })
    roadRoute(from.at, to.at, stop.signal)
      .then((data) => { setRoad({ state: 'ok', data }); setCity(data.carKmh < 40) })
      .catch(() => { if (!stop.signal.aborted) setRoad({ state: 'error' }) })
    return () => stop.abort()
  }, [from, to])

  const api = (path: string, body?: unknown) => fetch(`${serverUrl(server)}${path}`, {
    method: body === undefined ? 'GET' : 'POST', cache: 'no-store', signal: AbortSignal.timeout(15_000),
    headers: { 'content-type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body),
  }).then((r) => r.ok ? r.json() : Promise.reject(new Error(`error ${r.status}`)))

  // Changing the battery source ends the ride. The page stays open behind the other tabs, so a ride keeps going on Home.
  const rideRef = useRef(ride)
  rideRef.current = ride
  useEffect(() => () => { if (rideRef.current?.mode === 'matlab' && rideRef.current.id) api('/api/trip/stop', {}).catch(() => {}) }, [source]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { setRide(null) }, [source])

  // How far along the road the scooter is: 0 to 1.
  const share = () => {
    const r = rideRef.current, l = latestRef.current
    if (!r || !d) return 0
    if (r.endKm !== null) return r.endKm / d.km
    if (r.mode === 'saved') return ((Date.now() - r.began) / 1000) * PACE * (speed / 3600) / d.km
    if (l?.trip === r.id && l.km !== null) {
      const ahead = Math.min(PACE, (Date.now() / 1000 - l.x) * PACE)    // ride-seconds since this reading
      lastShare.current = Math.max(lastShare.current, (l.km + ((l.kmh ?? 0) / 3600) * ahead) / d.km)
    }
    return lastShare.current
  }
  const drive = useMemo<Drive | null>(() => ride && d ? { id: ride.n, path: d.path, share, pace: PACE } : null, [ride?.n, d]) // eslint-disable-line react-hooks/exhaustive-deps
  const route = useRoute(drive)
  const riding = ride !== null && ['sending', 'waiting', 'riding'].includes(ride.state)

  // MATLAB: watch the trip on the server until it is ridden.
  useEffect(() => {
    if (!ride || ride.mode !== 'matlab' || !riding || ride.id === null) return
    let stopped = false
    const look = () => api('/api/trip').then((t: { id?: number; status?: string }) => {
      if (stopped) return
      const l = latestRef.current
      setRide((r) => {
        if (!r || r.n !== ride.n) return r
        if (t.id !== r.id) return { ...r, state: 'stopped', msg: 'Someone started another trip, so this one ended.' }
        if (t.status === 'stopped') return { ...r, state: 'stopped', msg: l?.trip === r.id && l.ride?.endsWith('pulled over') ? 'The battery reached critical, so the scooter pulled over and stopped, as the alert said.' : '' }
        if (t.status === 'done') return { ...r, state: 'done', endKm: d!.km, endSec: lastSec.current }
        if (t.status === 'empty') return { ...r, state: 'empty', endKm: (l?.trip === r.id && l.km !== null ? l.km / d!.km : lastShare.current) * d!.km, endSec: lastSec.current }
        if (t.status === 'riding') return { ...r, state: 'riding', msg: '' }
        return Date.now() - r.began > 12_000 ? { ...r, msg: `The ${NAMES.model} has not picked up the trip yet. In MATLAB, run scooter_live.` } : r
      })
    }).catch(() => {})
    const timer = window.setInterval(look, 2000)
    return () => { stopped = true; clearInterval(timer) }
  }, [ride?.n, ride?.id, riding]) // eslint-disable-line react-hooks/exhaustive-deps

  // Saved ride: arrive when the scooter reaches the end. Redraw the clock every second.
  useEffect(() => {
    if (!riding) return
    const timer = window.setInterval(() => {
      tick((n) => n + 1)
      const r = rideRef.current
      if (r?.mode === 'saved' && d && share() >= 1) setRide({ ...r, state: 'done', endKm: d.km, endSec: (d.km / speed) * 3600 })
    }, 1000)
    return () => clearInterval(timer)
  }, [riding]) // eslint-disable-line react-hooks/exhaustive-deps

  // stream_to_website plays one of the 8 fixed rides: it cannot ride a road picked here. ride_from_website and scooter_live can.
  const fixedRide = source === 'matlab' && !ride && latest?.trip === null && latest.ride !== null
    && latest.ride !== PARKED && !latest.ride.endsWith(READY) ? latest.ride : null
  const usable = !hardware && battery !== null
  const liveSoc = usable ? latest?.soc ?? null : null
  const trip = { km: d?.km ?? manualKm, ascent: d?.ascent ?? 0, descent: d?.descent ?? 0, speed, passenger, city }

  // Where the scooter is, and the charge now. A saved recording is not this road, so its charge is worked out from the distance.
  const kmNow = ride && d ? Math.min(d.km, share() * d.km) : 0
  const part = d ? kmNow / Math.max(0.01, d.km) : 0
  const sharePart = (k: number) => ({ ...trip, km: trip.km * k, ascent: trip.ascent * k, descent: trip.descent * k })
  const soc = ride?.mode === 'saved' ? Math.max(0, ride.soc0 - planRoad(sharePart(part), 0).used) : liveSoc ?? (ride ? ride.soc0 : null)
  const charge = soc ?? 0
  const plan = planRoad(trip, charge)
  const fastest = fastestSpeed(trip, charge)
  const rest = ride && d ? planRoad(sharePart(1 - part), charge) : null
  const finished = ride?.state === 'done'
  const empty = ride?.state === 'empty' || (ride?.mode === 'matlab' && riding && liveSoc !== null && liveSoc <= 0.5)

  const verdict = rest ?? plan
  const tone = soc === null ? 'off' : finished ? 'normal' : empty || verdict.arriveSoc < 0 ? 'critical' : verdict.arriveSoc < RESERVE ? 'warning' : 'normal'
  const kmToGo = d ? d.km - kmNow : trip.km
  const title = hardware ? `Trips use the ${NAMES.scooter} or a saved ride` : soc === null ? 'Waiting for the battery' : finished ? 'Arrived' : empty ? 'The battery ran out'
    : tone === 'critical' ? 'Not enough charge' : tone === 'warning' ? 'You will only just make it' : 'Yes, you will make it'
  const line = hardware ? `The ${NAMES.hardware} stays on the bench, so it cannot ride a road. Choose ${NAMES.scooter} or Saved rides at the top.`
    : soc === null ? (source === 'matlab' ? `Waiting for the ${NAMES.model}. In MATLAB, run ride_from_website.` : 'Waiting for the saved ride to load.')
    : finished ? `With ${Math.round(charge)}% left`
    : empty ? `It stopped after ${kmNow.toFixed(1)} of ${trip.km.toFixed(1)} km.`
    : verdict.arriveSoc < 0 ? `You would stop about ${Math.max(1, Math.round(kmToGo - verdict.range))} km short. Charge to ${Math.min(100, Math.ceil(verdict.needed))}% first.`
    : `You arrive with about ${Math.round(verdict.arriveSoc)}% left`

  const minutes = Math.round((trip.km / speed) * 60)
  const places = from && to
  let rideSec = !ride ? 0 : ride.mode === 'saved' ? Math.min((Date.now() - ride.began) / 1000 * PACE, (trip.km / speed) * 3600) : latest?.trip === ride.id ? latest?.t ?? 0 : 0
  if (ride?.endSec !== undefined) rideSec = ride.endSec
  else if (riding && rideSec > lastSec.current) lastSec.current = rideSec
  // MATLAB rides: note each time the battery's level goes up, and each time the rider acts on it, with where it happened.
  const here = route.clean.at(-1) ?? route.raw.at(-1) ?? null
  useEffect(() => {
    if (!ride || ride.mode !== 'matlab' || !latest || latest.trip !== ride.id) return
    const s = seen.current
    const { action, whatIf } = readRide(latest.ride)
    const km = latest.km ?? 0
    const add: typeof events = []
    s.peak = Math.max(s.peak ?? latest.temp, latest.temp)
    if (whatIf) s.whatIf = whatIf
    const rank = { normal: 0, warning: 1, critical: 2 }
    if (rank[latest.level] > rank[s.level]) {
      s.level = latest.level
      add.push({ km, tone: latest.level, text: `${latest.level === 'critical' ? 'Critical' : 'Warning'} at ${showTemp(latest.temp, fahrenheit)} ${fahrenheit ? '°F' : '°C'}`, at: here, mark: false })
    }
    if (action && action !== s.action) {
      s.action = action
      add.push({ km, tone: action === 'pulled' ? 'critical' : 'warning', text: action === 'pulled' ? 'Pulled over' : `Slowed to ${ADVISED} km/h`, at: here, mark: true })
    }
    if (add.length) setEvents((e) => [...e, ...add])
  }, [latest]) // eslint-disable-line react-hooks/exhaustive-deps
  const marks = useMemo<Mark[]>(() => events.flatMap((e) => e.mark && e.at && e.tone !== 'normal' ? [{ at: e.at, tone: e.tone, text: e.text }] : []), [events])

  const nowKmh = ride?.mode === 'saved' ? (finished ? 0 : speed) : latest?.trip === ride?.id ? latest?.kmh ?? 0 : 0

  const start = () => {
    if (!d || soc === null) return
    const n = (ride?.n ?? 0) + 1
    lastSec.current = 0
    lastShare.current = 0
    seen.current = { level: 'normal', action: '', peak: null, whatIf: null }
    setEvents([])
    if (source === 'sim') {
      play(savedRide, PACE, 0, true)
      return setRide({ n, mode: 'saved', id: null, began: Date.now(), soc0: charge, state: 'riding', msg: '', endKm: null })
    }
    setRide({ n, mode: 'matlab', id: null, began: Date.now(), soc0: charge, state: 'sending', msg: '', endKm: null })
    api('/api/trip', {
      start: from!.name.slice(0, 80), end: to!.name.slice(0, 80), km: Math.min(300, d.km), speed, city, passenger,
      profile: d.profile.length ? d.profile : [[0, 0], [d.km, 0]],
    }).then((t: { id: number }) => setRide((r) => r?.n === n ? { ...r, id: t.id, state: 'waiting', began: Date.now() } : r))
      .catch(() => setRide((r) => r?.n === n ? { ...r, state: 'error', msg: 'Could not reach the server. Check Settings and the internet.' } : r))
  }
  const stop = () => {
    if (ride?.mode === 'matlab' && riding) api('/api/trip/stop', {}).catch(() => {})
    if (ride?.mode === 'saved') play(savedRide, 1)
    setRide(null)
  }

  return (
    <div className="page trip">
      <header className="trip-head">
        <h1>Trip</h1>
        <p>Pick where you are going. We check the road, the hills and your charge, then ride it.</p>
      </header>
      <div className="trip-layout">
        <div className="trip-panel">
          <section className={`card status verdict ${hardware ? 'off' : tone}`} aria-live="polite">
            <div><h2>{title}</h2><p>{line}</p>
              {hardware && <div className="buttons"><button className="secondary" onClick={() => onSource('matlab')}>Use the {NAMES.scooter}</button><button className="secondary" onClick={() => onSource('sim')}>Use a saved ride</button></div>}</div>
            {soc !== null && !hardware && <div className="big">{finished || empty ? Math.round(charge) : Math.max(0, Math.round(verdict.arriveSoc))}<small>{finished || empty ? '% left' : '% on arrival'}</small></div>}
          </section>

          <section className="card places">
            <h2>Where to</h2>
            <fieldset disabled={riding}>
              <PlaceField label="From" value={from} onPick={(p) => { setFrom(p); setRide(null) }} near={to?.at ?? null} mine />
              <PlaceField label="To" value={to} onPick={(p) => { setTo(p); setRide(null) }} near={from?.at ?? null} />
            </fieldset>
            {road.state === 'loading' && <p className="road-line">Finding the road</p>}
            {road.state === 'error' && <p className="road-line bad">Could not find a road between these places. Check the internet, or set the distance below.</p>}
            {d && <dl className="facts">
              <div><dt>Road distance</dt><dd>{d.km.toFixed(1)} km</dd></div>
              <div><dt>Hills</dt><dd>+{Math.round(d.ascent)} m / −{Math.round(d.descent)} m</dd></div>
              <div><dt>Time at {speed} km/h</dt><dd>{clock(minutes * 60)}</dd></div>
            </dl>}
            {!d && <Slider label={places ? 'Distance' : 'No places yet? Distance'} value={manualKm} set={setManualKm} min={1} max={180} text={`${manualKm} km`} />}
          </section>

          <section className="card riding">
            <h2>How you will ride</h2>
            <fieldset disabled={riding}>
              <Slider label="Riding speed" value={speed} set={setSpeed} min={20} max={80} step={5} text={`${speed} km/h`} />
              {soc !== null && !ride && <p className={`hint ${fastest === null ? 'bad' : ''}`}>{fastest === null ? `Even at 20 km/h this needs more charge.` : fastest < speed ? `Slow to ${fastest} km/h to arrive with ${RESERVE}% left.` : fastest === 80 ? `Even at 80 km/h you keep ${RESERVE}% or more.` : `Up to ${fastest} km/h still leaves ${RESERVE}%.`}</p>}
              <div className="pair">
                <div><h3>Road</h3><Choice label="Road" options={[[true, 'City'], [false, 'Open road']]} value={city} onChange={setCity} /></div>
                <div><h3>Riders</h3><Choice label="Riders" options={[[false, 'Just me'], [true, 'With passenger']]} value={passenger} onChange={setPassenger} /></div>
              </div>
            </fieldset>
            <p className="charge-live"><span>Battery charge</span>{soc !== null
              ? <><strong>{Math.round(soc)}%</strong><small><i />{battery}</small></>
              : <small className="none">{hardware ? 'Not used for trips' : 'Not connected'}</small>}</p>
          </section>

          <section className="card track">
            <h2>Ride it</h2>
            {!ride ? <>
              <p>{hardware ? `Choose ${NAMES.scooter} or Saved rides at the top first.`
                : !d ? 'Pick From and To first. The scooter rides the real road.'
                : fixedRide ? `MATLAB is playing the fixed ride "${fixedRide}" (stream_to_website), which cannot ride this road. In MATLAB, press Ctrl+C, then run scooter_live: it plays the fixed ride and rides this road when you press Start.`
                : source === 'matlab' ? `The ${NAMES.model} rides this road in MATLAB Simulink, with these hills, ${PACE}× faster than real time. The battery numbers are live from the model.`
                : `A saved recording plays while the scooter rides this road, ${PACE}× faster than real time. The charge is worked out from the distance.`}</p>
              <div className="buttons">
                <button className="primary" onClick={start} disabled={!d || soc === null || fixedRide !== null}><Icon name="route" size={18} />Start ride</button>
              </div>
            </> : <>
              <dl className="strip">
                <div><dt>Speed</dt><dd>{Math.round(nowKmh)} km/h</dd></div>
                <div><dt>Ridden</dt><dd>{kmNow.toFixed(1)} km</dd></div>
                <div><dt>Left</dt><dd>{Math.max(0, kmToGo).toFixed(1)} km</dd></div>
                <div><dt>Ride time</dt><dd>{clock(rideSec)}</dd></div>
              </dl>
              {liveSoc === null && ride.mode === 'matlab' ? <p className="battery off">MATLAB is getting the {NAMES.model} ready.</p> : <Battery latest={latest} battery={battery} fahrenheit={fahrenheit} />}
              <p className="hint">{ride.state === 'sending' ? 'Sending the trip to the server.' : ride.state === 'waiting' && !ride.msg ? `Waiting for the ${NAMES.model} to start the ride.` : ''}
                {ride.msg ? `${ride.msg} ` : ''}
                {riding && ride.state === 'riding' && (route.miss === null ? 'The path tracker checks its first guess after 10 ride-seconds.' : `The path tracker's guess from 10 ride-seconds ago was off by ${Math.round(route.miss)} m.`)}
                {ride.state === 'stopped' && !ride.msg ? 'The ride was stopped.' : ''}</p>
              <div className="buttons">
                {riding ? <button className="secondary" onClick={stop}>Stop ride</button>
                  : <><button className="primary" onClick={start} disabled={!d || soc === null}>Ride again</button><button className="secondary" onClick={stop}>Done</button></>}
              </div>
            </>}
          </section>
        </div>

        <section className="card trip-map">
          <Suspense fallback={<div className="map" />}><RouteMap route={ride ? route : null} plan={d?.path ?? null} from={from?.at ?? null} to={to?.at ?? null} marks={ride ? marks : []} /></Suspense>
          {ride && <RideStory kmh={riding ? nowKmh : 0} planned={speed} action={latest?.trip === ride.id ? readRide(latest.ride).action || seen.current.action : seen.current.action}
            tone={ride.mode === 'matlab' && latest?.trip === ride.id ? latest.level : 'normal'} temp={ride.mode === 'matlab' && latest?.trip === ride.id ? latest.temp : null}
            peak={seen.current.peak} whatIf={seen.current.whatIf} events={events} fahrenheit={fahrenheit} />}
          {ride && route.status && <p className="map-status" role="status">{route.status}</p>}
          {!ride && !d && <p className="map-status">Choose where you are going, and the road appears here.</p>}
          <ul className="legend">
            <li className="plan">Planned road</li>
            {ride && <><li className="raw">Simulated GPS</li><li className="clean">Cleaned path</li><li className="ahead">Next 10 seconds</li></>}
          </ul>
        </section>
      </div>
      <p className="note">The two places go to free OpenStreetMap services to find the road and the hills. Nothing uses your live position: the ride is simulated. The estimate is for the {NAMES.model}: a 3.98 kWh battery laid out like the real scooter's, with our own estimates for weight, drag and cooling.</p>
    </div>
  )
}

const clock = (sec: number) => {
  const m = Math.round(sec / 60)
  return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${m % 60} min`
}

/** Live battery while riding: the same data as the Home screen. */
function Battery({ latest, battery, fahrenheit }: { latest: Sample | null; battery: string | null; fahrenheit: boolean }) {
  if (!battery || !latest) return <p className="battery off">No live battery yet.</p>
  const copy = COPY[latest.reason]
  return (
    <dl className={`battery ${latest.level}`}>
      <div><dt>Battery</dt><dd><i />{copy.title}</dd></div>
      <div><dt>Temperature</dt><dd>{showTemp(latest.temp, fahrenheit)} {fahrenheit ? '°F' : '°C'}</dd></div>
      <div><dt>From</dt><dd>{battery}</dd></div>
    </dl>
  )
}

function PlaceField({ label, value, onPick, near, mine = false }: { label: string; value: Place | null; onPick: (p: Place | null) => void; near: LatLng | null; mine?: boolean }) {
  const [text, setText] = useState(value?.name ?? '')
  const [found, setFound] = useState<Place[]>([])
  const [open, setOpen] = useState(false)
  const [msg, setMsg] = useState('')
  const id = useRef(`place-${label.toLowerCase()}`).current

  const busy = useRef<AbortController | null>(null)
  useEffect(() => { setText(value?.name ?? '') }, [value])
  useEffect(() => () => busy.current?.abort(), [])

  const search = () => {
    const q = text.trim()
    if (q.length < 3 || q === value?.name) return
    busy.current?.abort()
    const stop = (busy.current = new AbortController())
    setMsg('Searching'); setFound([])
    searchPlaces(q, near, stop.signal)
      .then((p) => { setFound(p); setOpen(true); setMsg(p.length ? '' : 'Nothing found. Try a shorter name, or add the city.') })
      .catch((e) => { if (!stop.signal.aborted) setMsg('No search service answered. Check the internet and try again.') })
  }

  const pick = (p: Place) => { onPick(p); setOpen(false); setFound([]); setMsg('') }
  const locate = () => {
    if (!navigator.geolocation) return setMsg('This device has no GPS.')
    setMsg('Finding you')
    navigator.geolocation.getCurrentPosition(
      (p) => pick({ name: 'My location', detail: 'From this device', at: [p.coords.latitude, p.coords.longitude] }),
      (e) => setMsg(e.code === 1 ? 'Location is blocked. Allow it in the browser settings.' : 'Could not find your location.'),
      { enableHighAccuracy: true, timeout: 15_000 })
  }

  return (
    <div className="place">
      <label htmlFor={id}>{label}</label>
      <div className="field">
        <input id={id} type="search" autoComplete="off" placeholder={label === 'From' ? 'Start, then press Enter' : 'Destination, then press Enter'} value={text}
          role="combobox" aria-expanded={open && found.length > 0} aria-controls={`${id}-list`}
          onChange={(e) => { setText(e.target.value); setFound([]); if (!e.target.value) onPick(null) }}
          onFocus={() => setOpen(true)} onBlur={() => setTimeout(() => setOpen(false), 150)}
          onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); search() } if (e.key === 'Escape') setOpen(false) }} />
        <button className="secondary" type="button" onClick={search} aria-label={`Search ${label}`}><Icon name="search" size={18} /></button>
        {mine && <button className="secondary" type="button" onClick={locate} aria-label="Use my location"><Icon name="target" size={18} /></button>}
      </div>
      {open && found.length > 0 && (
        <ul className="found" id={`${id}-list`} role="listbox">
          {found.map((p, i) => <li key={i} role="option" aria-selected={false}><button type="button" onMouseDown={(e) => e.preventDefault()} onClick={() => pick(p)}><strong>{p.name}</strong><span>{p.detail}</span></button></li>)}
        </ul>
      )}
      {msg && <p className="hint">{msg}</p>}
    </div>
  )
}

function Slider({ label, value, set, min, max, step = 1, text }: { label: string; value: number; set: (n: number) => void; min: number; max: number; step?: number; text: string }) {
  return <label className="slider"><span>{label}<output>{text}</output></span>
    <input type="range" min={min} max={max} step={step} value={value} onChange={(e) => set(+e.target.value)} style={{ '--p': `${((value - min) / (max - min)) * 100}%` } as React.CSSProperties} /></label>
}
