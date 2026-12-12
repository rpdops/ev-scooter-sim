import { Suspense, lazy, useEffect, useRef, useState } from 'react'
import { fastestSpeed, planRoad, RESERVE } from '../range'
import { kmLeft, roadRoute, searchPlaces, type Place, type RoadRoute } from '../places'
import { useRoute, type LatLng } from '../useRoute'
import { COPY, type Sample } from '../telemetry'
import { showTemp } from '../settings'
import { Choice, Icon } from '../ui'

const RouteMap = lazy(() => import('../RouteMap'))

type Road = { state: 'none' | 'loading' | 'ok' | 'error'; data?: RoadRoute }
type Props = { latest: Sample | null; battery: string | null; fahrenheit: boolean }

/** Plan a real trip, see if the charge is enough, then follow it live. battery = where the charge comes from, or null. */
export function Trip({ latest, battery, fahrenheit }: Props) {
  const [from, setFrom] = useState<Place | null>(null)
  const [to, setTo] = useState<Place | null>(null)
  const [road, setRoad] = useState<Road>({ state: 'none' })
  const [speed, setSpeed] = useState(40)
  const [passenger, setPassenger] = useState(false)
  const [city, setCity] = useState(true)
  const [manualKm, setManualKm] = useState(25)
  const [track, setTrack] = useState<'phone' | 'demo' | null>(null)
  const path = road.data?.path ?? null
  const route = useRoute(track, path ? { path, kmh: speed } : null)

  useEffect(() => {
    setTrack(null)
    if (!from || !to) return setRoad({ state: 'none' })
    const stop = new AbortController()
    setRoad({ state: 'loading' })
    roadRoute(from.at, to.at, stop.signal)
      .then((data) => { setRoad({ state: 'ok', data }); setCity(data.carKmh < 40) })
      .catch(() => { if (!stop.signal.aborted) setRoad({ state: 'error' }) })
    return () => stop.abort()
  }, [from, to])

  const soc = battery ? latest?.soc ?? null : null
  const charge = soc ?? 0
  const d = road.data
  const trip = { km: d?.km ?? manualKm, ascent: d?.ascent ?? 0, descent: d?.descent ?? 0, speed, passenger, city }
  const plan = planRoad(trip, charge)
  const fastest = fastestSpeed(trip, charge)

  // While riding: what is left of the route, at the speed you are really doing.
  const here = route.clean.at(-1) ?? route.raw.at(-1)
  const kmh = route.speed * 3.6
  const left = track && d && here ? kmLeft(d.path, here) : null
  const share = left && d ? Math.min(1, left.km / Math.max(0.01, d.km)) : 1
  const now = left && d ? planRoad({ ...trip, km: left.km, speed: kmh >= 10 ? kmh : speed, ascent: d.ascent * share, descent: d.descent * share }, charge) : null
  const arrived = left !== null && left.km < 0.05

  const verdict = now ?? plan
  const tone = soc === null ? 'off' : arrived ? 'normal' : verdict.arriveSoc < 0 ? 'critical' : verdict.arriveSoc < RESERVE ? 'warning' : 'normal'
  const kmToGo = now && left ? left.km : trip.km
  const title = soc === null ? 'Waiting for the battery' : arrived ? 'You have arrived' : tone === 'critical' ? 'Not enough charge' : tone === 'warning' ? 'You will only just make it' : 'Yes, you will make it'
  const line = soc === null ? 'Choose Hardware, MATLAB or Saved rides at the top. The charge comes from there.' : arrived ? `With ${Math.round(charge)}% left`
    : verdict.arriveSoc < 0 ? `You would stop about ${Math.max(1, Math.round(kmToGo - verdict.range))} km short. Charge to ${Math.min(100, Math.ceil(verdict.needed))}% first.`
    : `You arrive with about ${Math.round(verdict.arriveSoc)}% left`

  const minutes = Math.round((trip.km / speed) * 60)
  const places = from && to

  return (
    <div className="page trip">
      <header className="trip-head">
        <h1>Trip</h1>
        <p>Pick where you are going. We check the road, the hills and your charge.</p>
      </header>
      <div className="trip-layout">
        <div className="trip-panel">
          <section className={`card status verdict ${tone}`} aria-live="polite">
            <div><h2>{title}</h2><p>{line}</p></div>
            {soc !== null && <div className="big">{arrived ? Math.round(charge) : Math.max(0, Math.round(verdict.arriveSoc))}<small>% on arrival</small></div>}
          </section>

          <section className="card places">
            <h2>Where to</h2>
            <PlaceField label="From" value={from} onPick={setFrom} near={to?.at ?? null} mine />
            <PlaceField label="To" value={to} onPick={setTo} near={from?.at ?? null} />
            {road.state === 'loading' && <p className="road-line">Finding the road</p>}
            {road.state === 'error' && <p className="road-line bad">Could not find a road between these places. Check the internet, or set the distance below.</p>}
            {d && <dl className="facts">
              <div><dt>Road distance</dt><dd>{d.km.toFixed(1)} km</dd></div>
              <div><dt>Hills</dt><dd>+{Math.round(d.ascent)} m / −{Math.round(d.descent)} m</dd></div>
              <div><dt>Time at {speed} km/h</dt><dd>{minutes < 60 ? `${minutes} min` : `${Math.floor(minutes / 60)} h ${minutes % 60} min`}</dd></div>
            </dl>}
            {!d && <Slider label={places ? 'Distance' : 'No places yet? Distance'} value={manualKm} set={setManualKm} min={1} max={180} text={`${manualKm} km`} />}
          </section>

          <section className="card riding">
            <h2>How you will ride</h2>
            <Slider label="Riding speed" value={speed} set={setSpeed} min={20} max={80} step={5} text={`${speed} km/h`} />
            {soc !== null && <p className={`hint ${fastest === null ? 'bad' : ''}`}>{fastest === null ? `Even at 20 km/h this needs more charge.` : fastest < speed ? `Slow to ${fastest} km/h to arrive with ${RESERVE}% left.` : fastest === 80 ? `Even at 80 km/h you keep ${RESERVE}% or more.` : `Up to ${fastest} km/h still leaves ${RESERVE}%.`}</p>}
            <div className="pair">
              <div><h3>Road</h3><Choice label="Road" options={[[true, 'City'], [false, 'Open road']]} value={city} onChange={setCity} /></div>
              <div><h3>Riders</h3><Choice label="Riders" options={[[false, 'Just me'], [true, 'With passenger']]} value={passenger} onChange={setPassenger} /></div>
            </div>
            <p className="charge-live"><span>Battery charge</span>{soc !== null
              ? <><strong>{Math.round(soc)}%</strong><small><i />{battery}</small></>
              : <small className="none">Not connected</small>}</p>
          </section>

          <section className="card track">
            <h2>Track my ride</h2>
            {!track ? <>
              <p>{d ? 'Follow this trip live. The answer above updates with the distance left and your real speed.' : 'Follow your ride live. Pick a place first to see the distance left.'}</p>
              <div className="buttons">
                <button className="primary" onClick={() => setTrack('phone')}><Icon name="route" size={18} />Track my ride</button>
                <button className="secondary" onClick={() => setTrack('demo')}>{d ? 'Simulate this trip' : 'Show a simulated ride'}</button>
              </div>
            </> : <>
              <dl className="strip">
                <div><dt>Speed</dt><dd>{route.status ? '--' : `${Math.round(kmh)} km/h`}</dd></div>
                <div><dt>Ridden</dt><dd>{route.km.toFixed(2)} km</dd></div>
                <div><dt>Left to go</dt><dd>{left ? `${left.km.toFixed(1)} km` : '--'}</dd></div>
              </dl>
              <Battery latest={latest} battery={battery} fahrenheit={fahrenheit} />
              <p className="hint">{track === 'demo' ? 'Simulated ride. ' : ''}{left?.offRoute ? 'You are off the planned road. ' : ''}{route.miss === null ? 'The first path prediction is checked after 10 seconds.' : `The path prediction from 10 s ago was off by ${Math.round(route.miss)} m.`}</p>
              <button className="secondary" onClick={() => setTrack(null)}>Stop tracking</button>
            </>}
          </section>
        </div>

        <section className="card trip-map">
          <Suspense fallback={<div className="map" />}><RouteMap route={track ? route : null} plan={path} from={from?.at ?? null} to={to?.at ?? null} /></Suspense>
          {track && route.status && <p className="map-status" role="status">{route.status}</p>}
          {!track && !path && <p className="map-status">Choose where you are going, and the road appears here.</p>}
          <ul className="legend">
            <li className="plan">Planned road</li>
            {track && <><li className="raw">GPS readings</li><li className="clean">Cleaned path</li><li className="ahead">Next 10 seconds</li></>}
          </ul>
        </section>
      </div>
      <p className="note">The two places go to free OpenStreetMap services to find the road and the hills. Your live position stays on this phone. The estimate is for a full-size 3.98 kWh scooter battery, using the same constants as our MATLAB model. The charge is the one on Home.</p>
    </div>
  )
}

/** Live battery while riding: the same data as the Home screen. */
function Battery({ latest, battery, fahrenheit }: Props) {
  if (!battery || !latest) return <p className="battery off">No live battery. Choose Hardware or MATLAB at the top to see it here.</p>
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
