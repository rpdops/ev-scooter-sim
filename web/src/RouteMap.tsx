import { useEffect, useRef } from 'react'
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'
import type { Route } from './useRoute'

export default function RouteMap({ route }: { route: Route }) {
  const box = useRef<HTMLDivElement>(null)
  const map = useRef<{ m: L.Map; raw: L.LayerGroup; clean: L.Polyline; ahead: L.Polyline; me: L.CircleMarker; end: L.CircleMarker; placed: boolean } | null>(null)

  useEffect(() => {
    const m = L.map(box.current!, { zoomControl: false, scrollWheelZoom: false }).setView([22, 79], 5)
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 19, attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>' }).addTo(m)
    m.attributionControl.setPrefix(false)
    const raw = L.layerGroup().addTo(m)
    const clean = L.polyline([], { color: '#51ef89', weight: 5, lineCap: 'round' }).addTo(m)
    const ahead = L.polyline([], { color: '#69a7ff', weight: 5, dashArray: '2 10', lineCap: 'round' }).addTo(m)
    const end = L.circleMarker([0, 0], { radius: 7, color: '#69a7ff', weight: 3, fillColor: '#090d11', fillOpacity: 1 })
    const me = L.circleMarker([0, 0], { radius: 9, color: '#fff', weight: 3, fillColor: '#51ef89', fillOpacity: 1 })
    map.current = { m, raw, clean, ahead, me, end, placed: false }
    return () => { m.remove(); map.current = null }
  }, [])

  useEffect(() => {
    const s = map.current
    if (!s) return
    const here = route.clean.at(-1) ?? route.raw.at(-1)
    s.raw.clearLayers()
    for (const p of route.raw) L.circleMarker(p, { radius: 2.5, stroke: false, fillColor: '#c2ccd2', fillOpacity: 0.7 }).addTo(s.raw).bringToBack()
    s.clean.setLatLngs(route.clean)
    s.ahead.setLatLngs(route.ahead)
    if (route.ahead.length) s.end.setLatLng(route.ahead.at(-1)!).addTo(s.m); else s.end.remove()
    if (!here) { s.me.remove(); return }
    s.me.setLatLng(here).addTo(s.m)
    if (s.placed) s.m.panTo(here, { animate: true, duration: 0.8 })
    else { s.m.setView(here, 17); s.placed = true }
  }, [route])

  return <div className="map" ref={box} role="img" aria-label="Map of your ride" />
}
