// The path tracker: a small GRU that takes 20 seconds of GPS positions and
// returns a cleaned current position plus the next 10 seconds of travel.
// It runs in the browser, so positions never leave the phone.

export type XY = [number, number]   // metres east, metres north
export const SEQ = 20
const HORIZON = 10, POS = 100, DELTA = 10, H = 64
const KNOWN_SPEED = 6               // m/s. The model is only accurate up to about here.

type Gru = { wi: Float32Array; wh: Float32Array; bi: Float32Array; bh: Float32Array; n: number }
export type PathModel = { gru: [Gru, Gru]; h1: Float32Array; b1: Float32Array; h2: Float32Array; b2: Float32Array }

export function readModel(data: ArrayBuffer): PathModel {
  const all = new Float32Array(data)
  let at = 0
  const take = (n: number) => all.subarray(at, (at += n))
  const gru = (n: number): Gru => ({ wi: take(3 * H * n), wh: take(3 * H * H), bi: take(3 * H), bh: take(3 * H), n })
  const model: PathModel = { gru: [gru(4), gru(H)], h1: take(H * H), b1: take(H), h2: take(22 * H), b2: take(22) }
  if (at !== all.length) throw new Error('The path tracker file has the wrong size')
  return model
}

const sigmoid = (x: number) => 1 / (1 + Math.exp(-x))

function row(w: Float32Array, r: number, x: ArrayLike<number>) {
  let sum = 0
  for (let i = 0; i < x.length; i++) sum += w[r * x.length + i] * x[i]
  return sum
}

function runGru({ wi, wh, bi, bh }: Gru, xs: ArrayLike<number>[]) {
  let h = new Float64Array(H)
  return xs.map((x) => {
    const next = new Float64Array(H)
    for (let j = 0; j < H; j++) {
      const r = sigmoid(row(wi, j, x) + bi[j] + row(wh, j, h) + bh[j])
      const z = sigmoid(row(wi, H + j, x) + bi[H + j] + row(wh, H + j, h) + bh[H + j])
      const n = Math.tanh(row(wi, 2 * H + j, x) + bi[2 * H + j] + r * (row(wh, 2 * H + j, h) + bh[2 * H + j]))
      next[j] = (1 - z) * n + z * h[j]
    }
    return (h = next)
  })
}

/** fixes: the last 20 positions, one per second. Returns [now, +1 s, ... +10 s]. */
export function predictPath(model: PathModel, fixes: XY[]): XY[] {
  const last = fixes[SEQ - 1], back = fixes[SEQ - 11]
  const speed = Math.hypot(last[0] - back[0], last[1] - back[1]) / 10
  const shrink = Math.min(1, KNOWN_SPEED / Math.max(speed, 0.1))   // bring fast rides into the range it knows
  const p = fixes.map(([x, y]): XY => [(x - last[0]) * shrink, (y - last[1]) * shrink])
  const input = p.map(([x, y], i) => [x / POS, y / POS, i ? (x - p[i - 1][0]) / DELTA : 0, i ? (y - p[i - 1][1]) / DELTA : 0])
  const h = runGru(model.gru[1], runGru(model.gru[0], input))[SEQ - 1]
  const mid = Array.from({ length: H }, (_, j) => Math.max(0, row(model.h1, j, h) + model.b1[j]))
  const out = Array.from({ length: 22 }, (_, j) => ((row(model.h2, j, mid) + model.b2[j]) * POS) / shrink)
  return Array.from({ length: HORIZON + 1 }, (_, k): XY => [last[0] + out[2 * k], last[1] + out[2 * k + 1]])
}
