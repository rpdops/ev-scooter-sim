import { useEffect, useRef } from 'react'
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'
import type { LatLng, Route } from './useRoute'

/** A place on the ride where the rider acted on a battery alert. */
export type Mark = { at: LatLng; tone: 'warning' | 'critical'; text: string }
type Props = { route: Route | null; plan: LatLng[] | null; from: LatLng | null; to: LatLng | null; marks?: Mark[] }
type Layers = { m: L.Map; plan: L.Polyline; from: L.CircleMarker; to: L.CircleMarker; raw: L.LayerGroup; clean: L.Polyline; ahead: L.Polyline; me: L.CircleMarker; end: L.CircleMarker; marks: L.LayerGroup; placed: boolean }

/** The planned road (grey), and during a simulated ride: GPS-like dots, the cleaned path, the next 10 seconds. */
export default function RouteMap({ route, plan, from, to, marks = [] }: Props) {
  const box = useRef<HTMLDivElement>(null)
  const map = useRef<Layers | null>(null)

  useEffect(() => {
    const m = L.map(box.current!, { zoomControl: false, scrollWheelZoom: false }).setView([21.16, 81.79], 11)
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 19, attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>' }).addTo(m)
    L.control.zoom({ position: 'bottomright' }).addTo(m)
    m.attributionControl.setPrefix(false)
    const plan = L.polyline([], { color: '#93a1ac', weight: 6, opacity: 0.8, lineCap: 'round', lineJoin: 'round' }).addTo(m)
    const raw = L.layerGroup().addTo(m)
    const clean = L.polyline([], { color: '#51ef89', weight: 5, lineCap: 'round' }).addTo(m)
    const ahead = L.polyline([], { color: '#69a7ff', weight: 5, dashArray: '2 10', lineCap: 'round' }).addTo(m)
    const dot = (fill: string) => L.circleMarker([0, 0], { radius: 8, color: '#090d11', weight: 3, fillColor: fill, fillOpacity: 1 })
    const end = L.circleMarker([0, 0], { radius: 7, color: '#69a7ff', weight: 3, fillColor: '#090d11', fillOpacity: 1 })
    const me = L.circleMarker([0, 0], { radius: 9, color: '#fff', weight: 3, fillColor: '#51ef89', fillOpacity: 1 })
    const marks = L.layerGroup().addTo(m)
    map.current = { m, plan, from: dot('#f4f7f5'), to: dot('#ffb547'), raw, clean, ahead, me, end, marks, placed: false }
    const fit = new ResizeObserver(() => m.invalidateSize())
    fit.observe(box.current!)
    return () => { fit.disconnect(); m.remove(); map.current = null }
  }, [])

  // The plan: show the whole road, or the one place chosen so far.
  useEffect(() => {
    const s = map.current
    if (!s) return
    s.plan.setLatLngs(plan ?? [])
    for (const [mark, at] of [[s.from, from], [s.to, to]] as const) if (at) mark.setLatLng(at).addTo(s.m); else mark.remove()
    if (route) return                                       // while tracking, the rider decides the view
    if (plan && plan.length > 1) s.m.fitBounds(L.latLngBounds(plan), { padding: [40, 40], maxZoom: 16 })
    else if (from ?? to) s.m.setView((from ?? to)!, 14)
  }, [plan, from, to, route === null])   // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    const s = map.current
    if (!s) return
    if (!route) {
      s.raw.clearLayers(); s.clean.setLatLngs([]); s.ahead.setLatLngs([]); s.me.remove(); s.end.remove(); s.placed = false
      return
    }
    const here = route.clean.at(-1) ?? route.raw.at(-1)
    s.raw.clearLayers()
    for (const p of route.raw) L.circleMarker(p, { radius: 2.5, stroke: false, fillColor: '#c2ccd2', fillOpacity: 0.7 }).addTo(s.raw)
    s.clean.setLatLngs(route.clean)
    s.ahead.setLatLngs(route.ahead)
    if (route.ahead.length) s.end.setLatLng(route.ahead.at(-1)!).addTo(s.m); else s.end.remove()
    if (!here) { s.me.remove(); return }
    s.me.setLatLng(here).addTo(s.m)
    if (s.placed) s.m.panTo(here, { animate: true, duration: 0.8 })
    else { s.m.setView(here, 15); s.placed = true }      // 20x is fast: show the neighbourhood
  }, [route])

  // Where the rider slowed down or pulled over, labelled on the road.
  useEffect(() => {
    const s = map.current
    if (!s) return
    s.marks.clearLayers()
    for (const k of marks) {
      const color = k.tone === 'critical' ? '#ff5d62' : '#ffb547'
      L.circleMarker(k.at, { radius: 8, color: '#090d11', weight: 3, fillColor: color, fillOpacity: 1 })
        .bindTooltip(k.text, { permanent: true, direction: 'top', offset: [0, -8], className: `mark-tip ${k.tone}` })
        .addTo(s.marks)
    }
  }, [marks])

  return <div className="map" ref={box} role="img" aria-label="Map of the trip" />
}
