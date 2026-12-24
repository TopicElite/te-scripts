/**
 * Driving values (speed, rpm, gear, altitude).
 *
 * Lua sends them about 15 times per second. They do NOT go through React: the
 * speedometer component registers a write function (addSink), and the loop
 * here writes smoothed values straight into the DOM.
 *
 * The loop only runs while a speedometer is mounted AND something is still
 * moving. If the vehicle stands still or no speedometer is visible, there is
 * not a single frame ("your own loops you have to stop yourself").
 */
const target = { s: 0, r: 0, g: null, alt: 0 }
const cur = { s: 0, r: 0, alt: 0 }
const sinks = new Set()

let override = null
let raf = 0
let last = 0

// Below these distances the value counts as arrived.
const EPS = { s: 0.2, r: 0.003, alt: 1 }
// Time constant of the smoothing in ms: short enough that the speedometer
// does not lag behind, long enough to turn 15 values per second into one motion.
const TAU = 70

function goal() {
  return override || target
}

function frame(now) {
  raf = 0
  const dt = Math.min(100, now - last)
  last = now
  const g = goal()
  const k = 1 - Math.exp(-dt / TAU)
  let moving = false

  for (const key in cur) {
    const diff = (g[key] || 0) - cur[key]
    if (Math.abs(diff) < EPS[key]) {
      cur[key] = g[key] || 0
    } else {
      cur[key] += diff * k
      moving = true
    }
  }

  sinks.forEach((fn) => fn(cur, g.g))
  if (moving && sinks.size) raf = requestAnimationFrame(frame)
}

function kick() {
  if (raf || !sinks.size) return
  last = performance.now()
  raf = requestAnimationFrame(frame)
}

/** Message `veh` from Lua. */
export function pushDrive(d) {
  if (typeof d.s === 'number') target.s = d.s
  if (typeof d.r === 'number') target.r = d.r
  target.g = typeof d.g === 'number' ? d.g : null
  if (typeof d.alt === 'number') target.alt = d.alt
  kick()
}

/** Got out: everything to zero, so the next time in does not start with the
 *  old speed. */
export function resetDrive() {
  target.s = 0
  target.r = 0
  target.g = null
  target.alt = 0
  if (!override) {
    cur.s = 0
    cur.r = 0
    cur.alt = 0
  }
}

/** Fixed values for edit mode, `null` lifts them. */
export function setDriveOverride(values) {
  override = values
  kick()
}

/**
 * Register a write function. It gets `(values, gear)` and is itself
 * responsible for writing only what has changed.
 */
export function addSink(fn) {
  sinks.add(fn)
  fn(cur, goal().g)
  kick()
  return () => {
    sinks.delete(fn)
    if (!sinks.size && raf) {
      cancelAnimationFrame(raf)
      raf = 0
    }
  }
}
