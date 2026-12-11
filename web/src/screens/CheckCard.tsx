import type { Check } from '../telemetry'

const TONE: Record<Check['verdict'], string> = { none: 'normal', cell_fault: 'critical', hard_use: 'normal', blocked: 'warning', unsure: 'warning' }
const RESULT: Record<Check['verdict'], string> = { none: '', cell_fault: 'Cell fault', hard_use: 'No cell fault', blocked: 'Cooling blocked', unsure: 'Test did not work' }

/** The two steps of the battery check-up, and what they found. */
export function CheckCard({ check, rateScale, unit }: { check: Check; rateScale: number; unit: string }) {
  const { phase, left, heating, verdict } = check
  const first = phase === 'load_off' ? 'now' : 'done'
  const second = phase === 'load_off' ? 'wait' : phase === 'fan_on' ? 'now' : verdict === 'hard_use' || verdict === 'blocked' ? 'done' : 'wait'
  const heat = heating === null ? 'Not finished' : heating > 0.012 ? `Yes, ${(heating * rateScale).toFixed(2)} ${unit} per second` : 'No'
  const cool = verdict === 'blocked' ? 'No' : 'Yes'
  return (
    <section className={`card check ${TONE[verdict]}`} aria-live="polite">
      <header><h2>Battery check-up</h2>{phase === 'done' && <strong>{RESULT[verdict]}</strong>}</header>
      <ol>
        <Step n={1} state={first} title="Load off" question="Is it still heating?" answer={heat} left={left} bad={verdict === 'cell_fault'} />
        <Step n={2} state={second} title="Fan on" question="Is it cooling down?" answer={cool} left={left} bad={verdict === 'blocked'} skipped={phase === 'done' && second === 'wait'} />
      </ol>
    </section>
  )
}

function Step({ n, state, title, question, answer, left, bad, skipped }: { n: number; state: string; title: string; question: string; answer: string; left: number; bad: boolean; skipped?: boolean }) {
  return (
    <li className={`${state} ${bad ? 'bad' : ''}`}>
      <i>{n}</i>
      <div><h3>{title}</h3><p>{question} <b>{state === 'done' ? answer : state === 'now' ? `${left} s left` : skipped ? 'Not needed' : ''}</b></p></div>
      {state === 'now' && <span className="progress"><i style={{ width: `${100 - (left / 60) * 100}%` }} /></span>}
    </li>
  )
}
