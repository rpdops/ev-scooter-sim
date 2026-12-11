import { useState } from 'react'

/** live = the ESP32. matlab = Simulink, streaming now. sim = rides saved in this site. */
export type Source = 'live' | 'matlab' | 'sim'

export type Settings = {
  source: Source
  server: string
  sound: boolean
  vibration: boolean
  fahrenheit: boolean
}

const KEY = 'voltra-settings'

/** A ?server= or ?source= link wins, then saved settings, then the address set on Vercel. */
function load(): Settings {
  const built = (import.meta.env.VITE_SERVER_URL as string | undefined)?.trim() ?? ''
  const base: Settings = { source: built ? 'live' : 'sim', server: built, sound: true, vibration: true, fahrenheit: false }
  let saved: Partial<Settings> = {}
  try { saved = JSON.parse(localStorage.getItem(KEY) ?? '{}') } catch { /* keep defaults */ }
  const link = new URLSearchParams(location.search).get('server')?.trim()
  const asked = new URLSearchParams(location.search).get('source')
  const source = asked === 'live' || asked === 'matlab' || asked === 'sim' ? asked : undefined
  return { ...base, ...saved, ...(link ? { source: 'live' as const, server: link } : {}), ...(source ? { source } : {}) }
}

export function useSettings() {
  const [settings, set] = useState(load)
  const update = (change: Partial<Settings>) => set((old) => {
    const next = { ...old, ...change }
    try { localStorage.setItem(KEY, JSON.stringify(next)) } catch { /* private mode */ }
    return next
  })
  return [settings, update] as const
}

export function serverUrl(address: string) {
  const a = address.trim().replace(/\/+$/, '')
  return /^https?:\/\//.test(a) ? a : `http://${a}`
}

/** Browsers block a secure page from reading an insecure server. */
export function isBlocked(address: string) {
  const url = serverUrl(address)
  return location.protocol === 'https:' && url.startsWith('http://') && !/^http:\/\/(localhost|127\.0\.0\.1)/.test(url)
}

export const showTemp = (c: number, f: boolean, digits = 1) => (f ? c * 1.8 + 32 : c).toFixed(digits)
