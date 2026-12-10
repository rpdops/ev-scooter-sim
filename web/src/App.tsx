import { useEffect, useRef, useState } from 'react'
import rides from './rides.json'
import { COPY, formatLeft, useTelemetry, type AlertEvent } from './telemetry'
import { showTemp, useSettings } from './settings'
import { Brand, Icon } from './ui'
import { Home } from './screens/Home'
import { Trip } from './screens/Trip'
import { History } from './screens/History'
import { SettingsPage } from './screens/SettingsPage'

type Screen = 'home' | 'trip' | 'history' | 'settings'
const NAV: [Screen, string, string][] = [['home', 'home', 'Home'], ['trip', 'route', 'Trip'], ['history', 'history', 'History'], ['settings', 'settings', 'Settings']]

export default function App() {
  const [settings, update] = useSettings()
  const tele = useTelemetry(settings)
  const [screen, setScreen] = useState<Screen>('home')
  const { link, playing, popup, latest } = tele

  useEffect(() => { scrollTo(0, 0) }, [screen])
  const go = (s: Screen) => { setScreen(s); tele.closePopup() }

  const ride = rides.find((r) => r.id === playing.id)?.name
  const badge = link === 'live' ? 'Live' : link === 'sim' ? 'Simulated' : link === 'offline' ? 'Offline' : 'Connecting'

  return (
    <div className="shell">
      <nav className="nav" aria-label="Main">
        <Brand />
        {NAV.map(([id, icon, label]) => (
          <button key={id} aria-current={screen === id ? 'page' : undefined} onClick={() => go(id)}><Icon name={icon} size={21} /><span>{label}</span></button>
        ))}
      </nav>
      <main>
        <header className="top">
          <Brand />
          <div className="feed"><span className={`badge ${link}`}><i />{badge}</span>
            {link === 'sim' && <small>{ride}{playing.speed > 1 ? `, ${playing.speed}× speed` : ''}</small>}</div>
        </header>
        {screen === 'home' && <Home tele={tele} settings={settings} onSimulate={() => update({ source: 'sim' })} />}
        {screen === 'trip' && <Trip soc={link === 'live' || link === 'sim' ? latest?.soc ?? null : null} />}
        {screen === 'history' && <History tele={tele} settings={settings} onPlay={(id) => { update({ source: 'sim' }); tele.play(id, 5); setScreen('home') }} />}
        {screen === 'settings' && <SettingsPage settings={settings} update={update} />}
      </main>
      {popup?.level === 'warning' && latest && screen !== 'home' && (
        <div className="banner" role="alert"><Icon name="alert" />
          <div><strong>{COPY[popup.reason].title}</strong><p>{showTemp(latest.temp, settings.fahrenheit)}{settings.fahrenheit ? ' °F' : ' °C'}{latest.toCritical ? `, critical in ${formatLeft(latest.toCritical)}` : ''}</p></div>
          <button onClick={tele.closePopup}>Dismiss</button></div>
      )}
      {popup?.level === 'critical' && latest && (
        <Critical event={popup} temp={`${showTemp(latest.temp, settings.fahrenheit)}`} unit={settings.fahrenheit ? '°F' : '°C'} offline={link === 'offline'} onClose={tele.closePopup} />
      )}
    </div>
  )
}

function Critical({ event, temp, unit, offline, onClose }: { event: AlertEvent; temp: string; unit: string; offline: boolean; onClose: () => void }) {
  const ref = useRef<HTMLDialogElement>(null)
  useEffect(() => { const d = ref.current!; if (!d.open) d.showModal() }, [])
  return (
    <dialog ref={ref} className="critical-alert" onClose={onClose} aria-labelledby="crit">
      <span className="pulse"><Icon name="alert" size={46} /></span>
      <h2 id="crit">{COPY[event.reason].title}</h2>
      <div className="temp">{temp}<small>{unit}</small></div>
      {offline && <p className="lost">Connection lost. This is the last reading.</p>}
      <p>Stop the scooter. If it is safe, switch it off and move away from it.</p>
      {event.simulated && <p className="sim">This is a simulated ride.</p>}
      <button onClick={onClose}>I understand</button>
    </dialog>
  )
}
