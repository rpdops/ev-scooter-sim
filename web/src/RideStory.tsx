import { LIMITS } from './telemetry'
import { showTemp } from './settings'

export type Tone = 'normal' | 'warning' | 'critical'
/** Something that happened on the ride: the battery's level went up, or the rider acted on it. */
export type RideEvent = { km: number; tone: Tone; text: string }
/** What the planned speed would have done, worked out in MATLAB when the rider slowed down. */
export type WhatIf = { hits: true; km: number } | { hits: false; peak: number }
export type Action = '' | 'slowed' | 'pulled'

export const ADVISED = 25   // km/h the rider slows to after a warning (SLOW in matlab/scooter_live.m)

/** Reads the endings scooter_live adds to the ride name: "slowed", "pulled over", "else 60 C at 3.4 km". */
export function readRide(name: string | null): { action: Action; whatIf: WhatIf | null } {
  const parts = (name ?? '').split(' · ')
  const action: Action = parts.includes('pulled over') ? 'pulled' : parts.includes('slowed') ? 'slowed' : ''
  let whatIf: WhatIf | null = null
  for (const p of parts) {
    const hit = /^else 60 C at ([\d.]+) km$/.exec(p)
    const miss = /^else peak ([\d.]+) C$/.exec(p)
    if (hit) whatIf = { hits: true, km: Number(hit[1]) }
    else if (miss) whatIf = { hits: false, peak: Number(miss[1]) }
  }
  return { action, whatIf }
}

type Props = {
  kmh: number; planned: number; action: Action; tone: Tone; temp: number | null; peak: number | null
  whatIf: WhatIf | null; events: RideEvent[]; fahrenheit: boolean
}

/** On the map during a ride: how fast, why, how close to critical, and what the planned speed would have done. */
export function RideStory({ kmh, planned, action, tone, temp, peak, whatIf, events, fahrenheit }: Props) {
  const unit = fahrenheit ? '°F' : '°C'
  const deg = (c: number) => `${showTemp(c, fahrenheit)} ${unit}`
  const gap = temp === null ? null : (LIMITS.critical - temp) * (fahrenheit ? 1.8 : 1)
  const doing = action === 'pulled' ? 'Pulled over: the battery is critical'
    : action === 'slowed' ? `Slowed to ${ADVISED} km/h: the battery warned`
    : tone === 'critical' ? 'Battery critical' : tone === 'warning' ? 'Battery warning' : 'Riding at the planned speed'
  const kept = action === 'slowed' && whatIf?.hits && tone !== 'critical'

  return (
    <aside className="ride-story" aria-label="What the scooter is doing">
      <Gauge kmh={kmh} planned={planned} advised={action === 'slowed' ? ADVISED : null} tone={tone} />
      <p className={`doing ${action === 'pulled' ? 'critical' : action === 'slowed' ? 'warning' : tone}`}>{doing}</p>
      {temp !== null && gap !== null && <div className="heat">
        <span>{deg(temp)}</span>
        <small>{gap > 0 ? `${gap.toFixed(1)} ${unit} below critical` : 'Above the critical limit'}{peak !== null ? ` · peak ${deg(peak)}` : ''}</small>
        <i title="25 to 60 °C. Amber mark: 45 °C warning. Red end: 60 °C critical." className={temp >= LIMITS.critical ? 'critical' : temp >= LIMITS.warm ? 'warning' : ''} style={{ ['--to' as string]: `${Math.max(0, Math.min(1, (temp - 25) / (LIMITS.critical - 25))) * 100}%` }} />
      </div>}
      {whatIf && <p className={`what-if ${whatIf.hits ? 'critical' : ''}`}>
        At the planned {planned} km/h: {whatIf.hits ? `critical, ${showTemp(LIMITS.critical, fahrenheit, 0)} ${unit}, at ${whatIf.km.toFixed(1)} km` : `peak ${deg(whatIf.peak)}, never critical`}
      </p>}
      {kept && <p className="kept">Slowing down is keeping it out of critical.</p>}
      {events.length > 0 && <ol className="events">
        {events.slice(-4).map((e, i) => <li key={i} className={e.tone}><span>{e.km.toFixed(1)} km</span>{e.text}</li>)}
      </ol>}
    </aside>
  )
}

/** Half-circle speedometer. White tick: the speed picked on this page. Amber tick: the speed the warning asked for. */
function Gauge({ kmh, planned, advised, tone }: { kmh: number; planned: number; advised: number | null; tone: Tone }) {
  const top = Math.max(60, Math.ceil((planned + 10) / 10) * 10)
  const R = 80, CX = 100, CY = 96
  const at = (v: number, r = R) => {
    const a = Math.PI * (1 - Math.min(1, Math.max(0, v / top)))
    return [CX + r * Math.cos(a), CY - r * Math.sin(a)]
  }
  const arc = (v: number) => { const [x, y] = at(v); return `M ${CX - R} ${CY} A ${R} ${R} 0 0 1 ${x.toFixed(1)} ${y.toFixed(1)}` }
  const tick = (v: number, cls: string) => {
    const [x1, y1] = at(v, R - 13), [x2, y2] = at(v, R + 9)
    return <line className={cls} x1={x1} y1={y1} x2={x2} y2={y2} />
  }
  return (
    <svg className={`gauge ${tone}`} viewBox="0 0 200 112" role="img" aria-label={`${Math.round(kmh)} km/h, planned ${planned}${advised ? `, slowed to ${advised}` : ''}`}>
      <path className="track" d={arc(top)} />
      {kmh > 0.5 && <path className="fill" d={arc(kmh)} />}
      {tick(planned, 'planned')}
      {advised !== null && tick(advised, 'advised')}
      <text className="now" x={CX} y={CY - 14}>{Math.round(kmh)}</text>
      <text className="unit" x={CX} y={CY + 6}>km/h · planned {planned}{advised ? ` · now ${advised} max` : ''}</text>
    </svg>
  )
}
