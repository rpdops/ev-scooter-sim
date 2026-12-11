// Turns the MATLAB CSVs in ../data into small JSON files for the website.
// Run again after changing the simulation:  npm run rides
// Then add the AI's scores:  python ../model/score_rides.py
import { readFileSync, writeFileSync } from 'node:fs'

const rides = [
  ['condition_normal_ideal_zone', 'city', 'City ride', '27 °C day'],
  ['condition_high_temperature_gradient', 'short', 'Internal short', 'One cell develops a fault at 4 min'],
  ['condition_critical_threshold', 'critical', 'Worn, sun-parked pack', 'Blocked airflow, 44 °C day'],
  ['condition_throttling_stress_zone', 'heat', 'Long climb in heat', '42 °C day'],
  ['condition_high_heat_generation', 'worn', 'Worn pack, hard climb', '30 °C day'],
  ['condition_active_cooling_zone', 'fast', 'Fast cruise', '70 km/h on a 34 °C day'],
  ['condition_undervoltage_discharge', 'empty', 'Almost empty, climbing', 'Starts at 16% charge'],
  ['condition_overvoltage_regen', 'downhill', 'Full battery, downhill', 'Regen with nowhere to go'],
  ['checkup_fault', 'fault', 'Check-up: cell fault', 'Still heats with the load off'],
  ['checkup_hard', 'hard', 'Check-up: hard riding', 'Cools once it rests'],
  ['checkup_blocked', 'blocked', 'Check-up: blocked cooling', 'The fan does not help'],
]
const columns = { t: 'time_s', temp: 'cell_temperature_C', rate: 'temperature_gradient_C', ambient: 'ambient_temperature_C',
  volts: 'voltage_V', amps: 'current_A', watts: 'power_W', heat: 'heat_generation_W', soc: 'SOC_percent' }

const index = rides.map(([file, id, name, note]) => {
  const [head, ...lines] = readFileSync(new URL(`../../data/${file}.csv`, import.meta.url), 'utf8').trim().split(/\r?\n/)
  const names = head.split(',')
  const rows = lines.map((l) => l.split(',').map(Number))
  const out = {}
  for (const [key, col] of Object.entries(columns)) {
    const i = names.indexOf(col)
    if (i < 0) throw new Error(`${file} has no column ${col}`)
    out[key] = rows.map((r) => +r[i].toFixed(key === 'rate' ? 4 : 2))
  }
  writeFileSync(new URL(`../public/rides/${id}.json`, import.meta.url), JSON.stringify(out))
  const peak = Math.max(...out.temp), maxRate = Math.max(...out.rate)
  return { id, name, note, peak: +peak.toFixed(1), maxRate: +maxRate.toFixed(3) }
})
writeFileSync(new URL('../src/rides.json', import.meta.url), JSON.stringify(index, null, 2) + '\n')
console.log(`Wrote ${index.length} rides.`)
