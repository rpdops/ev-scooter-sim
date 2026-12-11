import { useState } from 'react'
import { Chart } from '../Chart'
import { Scooter } from '../Scooter'
import { COPY, LIMITS, formatLeft, type Telemetry } from '../telemetry'
import { showTemp, type Settings } from '../settings'
import { Choice, Icon } from '../ui'
import { CheckCard } from './CheckCard'

// Each demo starts shortly before the AI's warning.
const DEMOS = [['fault', 'Cell fault', 225], ['hard', 'Hard riding', 5], ['blocked', 'Blocked cooling', 30]] as const

/** toFixed, but never "-0.0" */
const plain = (v: number, digits: number) => (Number(v.toFixed(digits)) || 0).toFixed(digits)

export function Home({ tele, settings, onSimulate }: { tele: Telemetry; settings: Settings; onSimulate: () => void }) {
  const { latest: s, link, samples, problem, playing } = tele
  const [minutes, setMinutes] = useState(5)
  const off = link === 'offline' || link === 'connecting'
  const level = s?.level ?? 'normal'
  const copy = COPY[s?.reason ?? 'ok']
  const unit = settings.fahrenheit ? '°F' : '°C'
  const temp = (c: number, d = 1) => showTemp(c, settings.fahrenheit, d)
  const toUnit = (c: number) => (settings.fahrenheit ? c * 1.8 + 32 : c)
  const rateScale = settings.fahrenheit ? 1.8 : 1
  const demoOn = link === 'sim' && DEMOS.some(([id]) => id === playing.id)
  const heading = link === 'connecting' ? 'Connecting' : link === 'offline' ? 'Not connected' : copy.title
  const detail = link === 'offline' ? problem : link === 'connecting' ? 'Looking for battery data' : copy.detail

  return (
    <div className={`home ${off ? 'stale' : ''}`}>
      <div className="lead">
      <section className={`card status ${off ? 'off' : level}`} aria-live="polite">
        <span className="status-icon"><Icon name={off ? 'offline' : level === 'normal' ? 'bolt' : 'alert'} size={24} /></span>
        <div><h1>{heading}</h1><p>{detail}</p></div>
        {!off && <strong className="action">{copy.action}</strong>}
      </section>

      {link === 'offline' && settings.source !== 'sim' && (
        <button className="primary" onClick={onSimulate}><Icon name="play" size={18} />Play a saved ride</button>
      )}
      {!off && s?.check && <CheckCard check={s.check} rateScale={rateScale} unit={unit} />}
      </div>

      <section className="card hero">
        <div className="hero-read">
          <div className="soc">{s?.soc == null ? '--' : <>{Math.round(s.soc)}<small>%</small></>}</div>
          <p>{s && s.soc === null ? 'No battery connected' : 'Battery charge'}</p>
          <div className="bar"><i style={{ width: `${s?.soc ?? 0}%` }} /></div>
        </div>
        <Scooter level={level} off={off} />
        <dl className="strip">
          <div><dt>Voltage</dt><dd>{s ? `${s.volts.toFixed(1)} V` : '--'}</dd></div>
          <div><dt>Current</dt><dd>{s ? `${plain(s.amps, 1)} A` : '--'}</dd></div>
          <div><dt>Power</dt><dd>{s ? `${plain(s.watts, 0)} W` : '--'}</dd></div>
        </dl>
      </section>

      <section className="card risk"><Gauge risk={s?.risk ?? 0} empty={!s} source={s?.riskFrom ?? ''} /></section>

      <section className="tiles">
        <div className={`card tile ${s && s.temp >= LIMITS.warm ? level : ''}`}>
          <h2>Cell temperature</h2>
          <strong>{s ? temp(s.temp) : '--'}<small>{unit}</small></strong>
          <p>{s?.ambient != null ? `Air is ${temp(s.ambient, 0)} ${unit}` : `Limit ${temp(LIMITS.critical, 0)} ${unit}`}</p>
        </div>
        <div className={`card tile ${s && s.rate >= LIMITS.rate ? 'warning' : ''}`}>
          <h2>Rate of rise</h2>
          <strong>{s ? (s.rate * rateScale).toFixed(2) : '--'}<small>{unit}/s</small></strong>
          <p>Alert at {(LIMITS.rate * rateScale).toFixed(2)}</p>
        </div>
        <div className={`card tile ${s?.toCritical != null ? level : ''}`}>
          <h2>Time to {temp(LIMITS.critical, 0)} {unit}</h2>
          <strong>{s ? formatLeft(s.toCritical) : '--'}</strong>
          <p>{!s ? 'No readings yet' : s.toCritical === null ? 'No danger expected' : s.toCritical === 0 ? 'Act immediately' : 'At this rate'}</p>
        </div>
      </section>

      <section className="card trend">
        <header><h2>Live trend</h2><Choice label="Time shown" options={[[1, '1 min'], [5, '5 min'], [10, '10 min']]} value={minutes} onChange={setMinutes} /></header>
        <div className="charts">
          <figure><figcaption>Cell temperature, {unit}</figcaption>
            <Chart label="Cell temperature" seconds={minutes * 60} min={toUnit(20)} max={toUnit(70)} format={(v) => v.toFixed(0)}
              points={samples.map((p) => ({ x: p.x, y: toUnit(p.temp) }))}
              lines={[{ y: toUnit(LIMITS.warm), label: 'Warning', tone: 'warning' }, { y: toUnit(LIMITS.critical), label: 'Critical', tone: 'critical' }]} />
          </figure>
          <figure><figcaption>Rate of rise, {unit} per second</figcaption>
            <Chart label="Rate of rise" seconds={minutes * 60} min={0} max={0.2 * rateScale} format={(v) => v.toFixed(2)}
              points={samples.map((p) => ({ x: p.x, y: p.rate * rateScale }))}
              lines={[{ y: LIMITS.rate * rateScale, label: 'Early warning', tone: 'warning' }]} />
          </figure>
        </div>
      </section>

      {link === 'sim' && (
        <section className="demos">
          <h2>{demoOn ? 'Simulated problem' : 'Simulate a problem'}</h2>
          <div>
            {DEMOS.map(([id, name, from]) => <button key={id} className="secondary" aria-pressed={demoOn && playing.id === id} onClick={() => { tele.play(id, 5, from); scrollTo({ top: 0, behavior: 'smooth' }) }}>{name}</button>)}
            {demoOn && <button className="primary" onClick={() => tele.play('city')}>Back to the normal ride</button>}
          </div>
        </section>
      )}
    </div>
  )
}

function Gauge({ risk, empty, source }: { risk: number; empty: boolean; source: string }) {
  const at = (p: number, r: number) => [120 - r * Math.cos(p * Math.PI), 118 - r * Math.sin(p * Math.PI)].map((n) => n.toFixed(1)).join(' ')
  const arc = (a: number, b: number) => `M${at(a, 98)} A98 98 0 0 1 ${at(b, 98)}`
  return (
    <>
      <header><h2>Fire risk</h2><span>{source}</span></header>
      <svg className="gauge" viewBox="0 0 240 132" role="img" aria-label={`Fire risk ${Math.round(risk * 100)} percent`}>
        <path d={arc(0, 0.392)} stroke="var(--green)" /><path d={arc(0.408, 0.692)} stroke="var(--amber)" /><path d={arc(0.708, 1)} stroke="var(--red)" />
        <g className="needle" style={{ transform: `rotate(${risk * 180}deg)` }}><path d="M14 118 L38 112.500 L38 123.500Z" /></g>
        <text x="120" y="110" textAnchor="middle">{empty ? '--' : `${Math.round(risk * 100)}%`}</text>
      </svg>
    </>
  )
}
