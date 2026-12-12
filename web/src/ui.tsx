import type { ReactNode } from 'react'

const paths: Record<string, ReactNode> = {
  home: <><path d="m3 11 9-8 9 8" /><path d="M5 10v10h14V10M9 20v-6h6v6" /></>,
  route: <><circle cx="6" cy="19" r="2" /><circle cx="18" cy="5" r="2" /><path d="M8 19h3a3 3 0 0 0 3-3V8a3 3 0 0 1 3-3" /></>,
  history: <><path d="M3 12a9 9 0 1 0 3-6.7L3 8" /><path d="M3 3v5h5M12 7v5l3 2" /></>,
  settings: <><path d="M4 7h10M18 7h2M4 17h2M10 17h10" /><circle cx="16" cy="7" r="2" /><circle cx="8" cy="17" r="2" /></>,
  bolt: <path d="m13 2-8 12h7l-1 8 8-12h-7l1-8Z" />,
  alert: <><path d="M10.3 3.8 2.7 17a2 2 0 0 0 1.73 3h15.14a2 2 0 0 0 1.73-3L13.7 3.8a2 2 0 0 0-3.4 0Z" /><path d="M12 9v4M12 17h.01" /></>,
  offline: <><path d="M3 3l18 18M8.5 16a6 6 0 0 1 7 0M5 12.5a11 11 0 0 1 4-2.3M14 9.800a11 11 0 0 1 5 2.700M12 20h.01" /></>,
  play: <path d="M7 4v16l13-8L7 4Z" />,
  search: <><circle cx="11" cy="11" r="7" /><path d="m20 20-4-4" /></>,
  target: <><circle cx="12" cy="12" r="7" /><circle cx="12" cy="12" r="2.5" /><path d="M12 2v3M12 19v3M2 12h3M19 12h3" /></>,
}

export function Icon({ name, size = 20 }: { name: string; size?: number }) {
  return (
    <svg aria-hidden width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
      {paths[name]}
    </svg>
  )
}

export function Brand() {
  return <div className="brand"><img src="/logo.png" alt="" width="36" height="36" /><span>VOLTRA</span></div>
}

export function Toggle({ label, value, onChange }: { label: string; value: boolean; onChange: (v: boolean) => void }) {
  return (
    <button className="row" role="switch" aria-checked={value} onClick={() => onChange(!value)}>
      <span>{label}</span><span className={`toggle ${value ? 'on' : ''}`}><i /></span>
    </button>
  )
}

export function Choice<T extends string | number | boolean>({ options, value, onChange, label }: { options: [T, string, boolean?][]; value: T; onChange: (v: T) => void; label: string }) {
  return (
    <div className="choice" role="group" aria-label={label}>
      {options.map(([v, text, on]) => <button key={String(v)} aria-pressed={v === value} onClick={() => onChange(v)}>{text}{on && <i className="sending" role="img" aria-label=", sending now" />}</button>)}
    </div>
  )
}
