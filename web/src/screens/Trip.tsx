import { useState } from 'react'
import { planTrip } from '../range'
import { Choice } from '../ui'
import { LiveRoute } from './LiveRoute'

export function Trip({ soc }: { soc: number | null }) {
  const [view, setView] = useState<'plan' | 'live'>('plan')
  return (
    <div className="page trip">
      <h1>Trip</h1>
      <Choice label="Trip view" options={[['plan', 'Can I make it?'], ['live', 'Live route']]} value={view} onChange={setView} />
      {view === 'plan' ? <Plan soc={soc} /> : <LiveRoute soc={soc} />}
    </div>
  )
}

function Plan({ soc }: { soc: number | null }) {
  const [km, setKm] = useState(25)
  const [speed, setSpeed] = useState(45)
  const [climb, setClimb] = useState(0)
  const [passenger, setPassenger] = useState(false)
  const [city, setCity] = useState(true)
  const [manual, setManual] = useState(80)
  const charge = soc ?? manual
  const { wh, range, arriveSoc } = planTrip({ km, speed, climb, passenger, city }, charge)
  const tone = arriveSoc < 0 ? 'critical' : arriveSoc < 15 ? 'warning' : 'normal'

  return (
    <>
      <section className={`card status ${tone}`} aria-live="polite">
        <div><h2>{tone === 'critical' ? 'Not enough charge' : tone === 'warning' ? 'You will just make it' : 'Yes, you will make it'}</h2>
          <p>{arriveSoc < 0 ? `You would stop about ${Math.max(1, Math.round(km - range))} km short` : `You arrive with about ${Math.round(arriveSoc)}% left`}</p></div>
        <div className="big">{Math.round(range)}<small> km range</small></div>
      </section>
      <section className="card form">
        <Slider label="Trip distance" value={km} set={setKm} min={1} max={180} text={`${km} km`} />
        <Slider label="Riding speed" value={speed} set={setSpeed} min={20} max={80} step={5} text={`${speed} km/h`} />
        <Slider label="Uphill climb" value={climb} set={setClimb} min={0} max={1000} step={50} text={`${climb} m`} />
        {soc === null && <Slider label="Battery charge" value={manual} set={setManual} min={5} max={100} step={5} text={`${manual}%`} />}
        <div className="pair">
          <div><h3>Road</h3><Choice label="Road" options={[[true, 'City'], [false, 'Open road']]} value={city} onChange={setCity} /></div>
          <div><h3>Riders</h3><Choice label="Riders" options={[[false, 'Just me'], [true, 'With passenger']]} value={passenger} onChange={setPassenger} /></div>
        </div>
      </section>
      <p className="note">This trip uses about {wh.toFixed(0)} Wh per km. {soc === null ? '' : `Charge is ${Math.round(soc)}%, from the battery. `}The estimate is for a full-size 3.98 kWh scooter battery, using the constants from our MATLAB model.</p>
    </>
  )
}

function Slider({ label, value, set, min, max, step = 1, text }: { label: string; value: number; set: (n: number) => void; min: number; max: number; step?: number; text: string }) {
  return <label className="slider"><span>{label}<output>{text}</output></span>
    <input type="range" min={min} max={max} step={step} value={value} onChange={(e) => set(+e.target.value)} style={{ '--p': `${((value - min) / (max - min)) * 100}%` } as React.CSSProperties} /></label>
}
