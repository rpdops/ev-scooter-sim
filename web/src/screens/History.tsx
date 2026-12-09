import rides from '../rides.json'
import { COPY, LIMITS, type Telemetry } from '../telemetry'
import { showTemp, type Settings } from '../settings'
import { Icon } from '../ui'

export function History({ tele, settings, onPlay }: { tele: Telemetry; settings: Settings; onPlay: (id: string) => void }) {
  const temp = (c: number) => `${showTemp(c, settings.fahrenheit)} ${settings.fahrenheit ? '°F' : '°C'}`
  return (
    <div className="page history">
      <h1>History</h1>
      <div className="columns">
        <section>
          <h2>Alerts since you opened this page</h2>
          {tele.events.length === 0 && <p className="card empty">No alerts yet.</p>}
          <ul>{tele.events.map((e) => (
            <li key={e.id} className={`card event ${e.level}`}><i />
              <div><strong>{e.level === 'normal' ? 'Back to normal' : COPY[e.reason].title}</strong><p>{temp(e.temp)}{e.level === 'normal' ? '' : `, changing ${e.rate.toFixed(2)} °C/s`}{e.simulated ? ' (simulated)' : ''}</p></div>
              <time>{e.clock.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })}</time></li>
          ))}</ul>
        </section>
        <section>
          <h2>Simulated rides</h2>
          <ul>{rides.map((r) => (
            <li key={r.id}><button className="card ride" onClick={() => onPlay(r.id)}>
              <span className={`ride-icon ${r.peak >= LIMITS.critical ? 'critical' : r.peak >= LIMITS.warm ? 'warning' : 'normal'}`}><Icon name="play" size={16} /></span>
              <div><strong>{r.name}</strong><p>{r.note}</p></div><span>Peak {temp(r.peak)}</span></button></li>
          ))}</ul>
        </section>
      </div>
    </div>
  )
}
