import { useEffect, useRef, useState } from 'react'

type Point = { x: number; y: number }
type Line = { y: number; label: string; tone: 'warning' | 'critical' }

export function Chart({ points, lines, seconds, min, max, format, label }: {
  points: Point[]; lines: Line[]; seconds: number; min: number; max: number; format: (v: number) => string; label: string
}) {
  const box = useRef<HTMLDivElement>(null)
  const [w, setW] = useState(600)
  const [hover, setHover] = useState<number | null>(null)
  const H = 210, L = 44, R = 14, T = 14, B = 26

  useEffect(() => {
    const o = new ResizeObserver(([e]) => setW(Math.max(220, e.contentRect.width)))
    o.observe(box.current!)
    return () => o.disconnect()
  }, [])

  const end = points.at(-1)?.x ?? 0
  const seen = points.filter((p) => p.x >= end - seconds)
  const top = Math.max(max, ...seen.map((p) => p.y))
  const low = Math.min(min, ...seen.map((p) => p.y))
  const X = (x: number) => L + ((x - end + seconds) / seconds) * (w - L - R)
  const Y = (y: number) => T + (1 - (y - low) / (top - low)) * (H - T - B)
  const path = seen.map((p, i) => `${i ? 'L' : 'M'}${X(p.x).toFixed(1)} ${Y(p.y).toFixed(1)}`).join('')
  const ticks = [low, (low + top) / 2, top]

  let near: Point | null = null
  if (hover !== null && seen.length) near = seen.reduce((a, b) => (Math.abs(X(b.x) - hover) < Math.abs(X(a.x) - hover) ? b : a))
  const dot = near ?? seen.at(-1) ?? null
  const ago = near ? Math.round(end - near.x) : 0
  const time = (s: number) => (s < 60 ? `${s} s ago` : `${Math.floor(s / 60)} min ${s % 60 ? `${s % 60} s ` : ''}ago`)

  return (
    <div className="chart" ref={box}>
      <svg width="100%" height={H} role="img" aria-label={`${label}, now ${dot ? format(seen.at(-1)!.y) : 'no data'}`}
        onPointerMove={(e) => setHover(e.clientX - e.currentTarget.getBoundingClientRect().left)} onPointerLeave={() => setHover(null)}>
        {ticks.map((t) => <g key={t}><line x1={L} x2={w - R} y1={Y(t)} y2={Y(t)} className="grid" /><text x={L - 8} y={Y(t) + 4} textAnchor="end">{format(t)}</text></g>)}
        {lines.filter((l) => l.y <= top).map((l) => (
          <g key={l.y} className={l.tone}><line x1={L} x2={w - R} y1={Y(l.y)} y2={Y(l.y)} className="limit" /><text x={L + 6} y={Y(l.y) - 5}>{l.label}</text></g>
        ))}
        <path d={path} className="series" />
        {dot && near && <line x1={X(dot.x)} x2={X(dot.x)} y1={T} y2={H - B} className="cross" />}
        {dot && <circle cx={X(dot.x)} cy={Y(dot.y)} r="5" className="dot" />}
        <text x={L} y={H - 6}>{seconds / 60} min ago</text>
        <text x={w - R} y={H - 6} textAnchor="end">Now</text>
      </svg>
      {near && <div className="tip" style={{ left: Math.min(w - 130, Math.max(L, X(near.x) + 10)) }}><strong>{format(near.y)}</strong> {ago ? time(ago) : 'now'}</div>}
    </div>
  )
}
