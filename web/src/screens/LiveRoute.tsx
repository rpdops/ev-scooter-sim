import { Suspense, lazy, useState } from 'react'
import { useRoute } from '../useRoute'
import { planTrip } from '../range'
import { Icon } from '../ui'

const RouteMap = lazy(() => import('../RouteMap'))

export function LiveRoute({ soc }: { soc: number | null }) {
  const [source, setSource] = useState<'phone' | 'demo' | null>(null)
  const route = useRoute(source)
  const kmh = route.speed * 3.6
  const range = soc !== null && !route.status && kmh >= 10 ? planTrip({ km: 1, speed: kmh, passenger: false, climb: 0, city: true }, soc).range : null

  if (!source) {
    return (
      <>
        <section className="card intro">
          <p>The path tracker smooths out shaky GPS and predicts where you will be in the next 10 seconds.</p>
          <div><button className="primary" onClick={() => setSource('phone')}><Icon name="route" size={18} />Track my ride</button>
            <button className="secondary" onClick={() => setSource('demo')}>Show a simulated ride</button></div>
        </section>
        <p className="note">Your position is worked out on this phone and is not sent to our server. The map pictures load from OpenStreetMap.</p>
      </>
    )
  }
  return (
    <>
      <section className="card live-route">
        <Suspense fallback={<div className="map" />}><RouteMap route={route} /></Suspense>
        {route.status && <p className="map-status" role="status">{route.status}</p>}
        <ul className="legend"><li className="raw">GPS readings</li><li className="clean">Cleaned path</li><li className="ahead">Next 10 seconds</li></ul>
        <dl className="strip">
          <div><dt>Speed</dt><dd>{route.status ? '--' : `${Math.round(kmh)} km/h`}</dd></div>
          <div><dt>Distance</dt><dd>{route.km.toFixed(2)} km</dd></div>
          <div><dt>Range left</dt><dd>{range === null ? '--' : `${Math.round(range)} km`}</dd></div>
        </dl>
      </section>
      <p className="note">{source === 'demo' ? 'This ride is simulated. ' : ''}{route.miss === null ? 'The first prediction is checked after 10 seconds.' : `The prediction from 10 seconds ago was off by ${Math.round(route.miss)} m.`}</p>
      <button className="secondary stop" onClick={() => setSource(null)}>Stop tracking</button>
    </>
  )
}
