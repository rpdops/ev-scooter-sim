import { useState } from 'react'
import { isBlocked, serverUrl, type Settings } from '../settings'
import { Choice, Toggle } from '../ui'

export function SettingsPage({ settings, update }: { settings: Settings; update: (c: Partial<Settings>) => void }) {
  const [address, setAddress] = useState(settings.server)
  const [result, setResult] = useState<{ ok: boolean; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  async function connect() {
    const a = address.trim()
    if (!a) return setResult({ ok: false, text: 'Type the server address first.' })
    if (isBlocked(a)) return setResult({ ok: false, text: 'This page is secure, so the address must start with https.' })
    setBusy(true); setResult(null)
    try {
      const headers: HeadersInit = a.includes('ngrok') ? { 'ngrok-skip-browser-warning': '1' } : {}
      const res = await fetch(`${serverUrl(a)}/api/latest`, { signal: AbortSignal.timeout(5000), headers })
      if (!res.ok) throw new Error()
      const j = await res.json()
      update({ server: a, source: 'live' })
      setResult({ ok: true, text: Object.keys(j).length ? 'Connected. Readings are coming in.' : 'Connected. Waiting for the hardware to send a reading.' })
    } catch { setResult({ ok: false, text: 'Could not reach that server. Is it running?' }) }
    setBusy(false)
  }

  return (
    <div className="page settings">
      <h1>Settings</h1>
      <section><h2>Battery data</h2><div className="card">
        <div className="block"><Choice label="Battery data" options={[['live', 'Live hardware'], ['sim', 'Simulated ride']]} value={settings.source} onChange={(source) => update({ source })} /></div>
        <form className="block" onSubmit={(e) => { e.preventDefault(); connect() }}>
          <label htmlFor="server">Server address</label>
          <div className="field"><input id="server" value={address} onChange={(e) => setAddress(e.target.value)} placeholder="https://your-server" autoCapitalize="off" autoCorrect="off" spellCheck={false} />
            <button className="secondary" disabled={busy}>{busy ? 'Connecting' : 'Connect'}</button></div>
          {result && <p className={result.ok ? 'good' : 'bad'} role="status">{result.text}</p>}
        </form></div></section>
      <section><h2>Alerts</h2><div className="card">
        <Toggle label="Sound" value={settings.sound} onChange={(sound) => update({ sound })} />
        <Toggle label="Vibration" value={settings.vibration} onChange={(vibration) => update({ vibration })} /></div></section>
      <section><h2>Temperature</h2><div className="card"><div className="block">
        <Choice label="Temperature unit" options={[[false, 'Celsius'], [true, 'Fahrenheit']]} value={settings.fahrenheit} onChange={(fahrenheit) => update({ fahrenheit })} /></div></div></section>
      <p className="note">AI-Based EV Safety & Range Intelligence, Group 36</p>
    </div>
  )
}
