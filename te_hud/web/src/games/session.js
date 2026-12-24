/*
 * Skill games: the session.
 *
 * A game is a function start(game) in its own file, registered in
 * catalogue.js. It gets a session through which it drives the clock, the
 * attempts, the key hints and the end, and returns its key listeners:
 * { keydown, keyup, blur }. The frame knows nothing about the rules of a
 * game, a game nothing about the way to Lua.
 *
 * Drawing goes straight into the DOM, not through React state: the games run
 * per frame (requestAnimationFrame), like the fast values in the speedometer.
 * React (Games.jsx) only provides the container and tears it down again.
 *
 * The result is reported exactly once per start. If an abort comes from Lua
 * first, the game is only torn down.
 *
 * The server of the calling script knows a minimum duration for every game
 * and rejects faster wins. The result display at the end is part of that
 * time - do not shorten VERDICT_MS without recalculating there.
 */
import { t } from '../i18n'

export const calm = typeof window.matchMedia === 'function'
  && window.matchMedia('(prefers-reduced-motion: reduce)').matches

const VERDICT_MS = calm ? 500 : 950
const SHORT_ON_TIME = 8   // seconds from which the clock warns

const TICK = '<svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7"/></svg>'
const CROSS = '<svg viewBox="0 0 24 24"><path d="M7 7l10 10M17 7L7 17"/></svg>'

/** Create an element and attach it. */
export function make(tag, cls, parent, text) {
  const node = document.createElement(tag)
  if (cls) node.className = cls
  if (text !== undefined) node.textContent = text
  if (parent) parent.appendChild(node)
  return node
}

function clock(seconds) {
  const whole = Math.max(0, Math.ceil(seconds))
  const rest = whole % 60
  return Math.floor(whole / 60) + ':' + (rest < 10 ? '0' : '') + rest
}

let live = null

// ---------------------------------------------------------------- Session

class Session {
  constructor(root, run, setup, title, send) {
    this.root = root
    this.run = run
    this.setup = setup || {}
    this.send = send
    this.over = false
    this.timers = []
    this.loops = []
    this.hooks = []
    this.handlers = null
    this.lifeNodes = []
    this.lifeUsed = 0

    this.seconds = this.num('seconds', 30, 5, 600)
    this.endsAt = performance.now() + this.seconds * 1000

    const panel = make('div', 'te-panel bg-panel', root)
    const head = make('header', 'te-masthead', panel)

    make('span', 'te-masthead__scale', head).setAttribute('aria-hidden', 'true')

    const titles = make('div', 'te-masthead__titles', head)
    make('h1', 'te-h3', titles, title || t('games.title'))
    this.subNode = make('span', 'te-masthead__sub', titles, ' ')

    const right = make('div', 'te-masthead__right', head)
    this.lifeBox = make('span', 'bg-lives', right)
    this.timeNode = make('span', 'te-num bg-time', right, clock(this.seconds))

    this.clockFill = make('i', null, make('div', 'bg-clock', panel))
    this.stage = make('div', 'bg-stage', panel)
    this.keyBox = make('footer', 'bg-keys', panel)
    this.panel = panel
  }

  /** A number from the setup, forced into its bounds. */
  num(key, fallback, low, high) {
    let value = Number(this.setup[key])
    if (!isFinite(value)) value = fallback
    return Math.max(low, Math.min(high, value))
  }

  wide() {
    this.panel.classList.add('bg-panel--wide')
  }

  /** The line under the heading: where in the game one currently stands. */
  sub(text) {
    this.subNode.textContent = text
  }

  /** Lays out `total` attempts as dashes next to the clock. */
  lives(total) {
    this.lifeBox.innerHTML = ''
    this.lifeNodes = []
    this.lifeUsed = 0
    for (let i = 0; i < total; i++) this.lifeNodes.push(make('i', null, this.lifeBox))
  }

  /** Uses up one attempt. Returns how many are left. */
  spend() {
    if (this.lifeUsed < this.lifeNodes.length) {
      // Taken away from the right: what is left stays on the left.
      this.lifeNodes[this.lifeNodes.length - 1 - this.lifeUsed].className = 'is-used'
      this.lifeUsed++
    }
    return this.lifeNodes.length - this.lifeUsed
  }

  left() {
    return this.lifeNodes.length - this.lifeUsed
  }

  /** Key hints in the footer: [[['A', 'D'], 'Pick a pin'], ...] */
  keys(rows) {
    this.keyBox.innerHTML = ''

    for (let r = 0; r < rows.length; r++) {
      const item = make('span', null, this.keyBox)
      for (let k = 0; k < rows[r][0].length; k++) make('kbd', 'te-key', item, rows[r][0][k])
      item.appendChild(document.createTextNode(rows[r][1]))
    }

    const quit = make('span', 'bg-keys__quit', this.keyBox)
    make('kbd', 'te-key', quit, 'Esc')
    quit.appendChild(document.createTextNode(t('games.quit')))
  }

  secondsLeft() {
    return Math.max(0, Math.floor((this.endsAt - performance.now()) / 1000))
  }

  /** Once after ms, as long as the game is still running. */
  after(ms, fn) {
    this.timers.push(setTimeout(() => {
      if (live === this && !this.over) fn()
    }, ms))
  }

  /** Every frame: fn(dt in seconds, now in ms). The return value stops the loop. */
  every(fn) {
    const loop = { id: 0, on: true }
    let previous = performance.now()

    const frame = (now) => {
      if (!loop.on || live !== this || this.over) return

      // A frame after a long pause (window in the background) must not jump.
      const dt = Math.min(0.1, (now - previous) / 1000)
      previous = now

      fn(dt, now)
      if (loop.on) loop.id = requestAnimationFrame(frame)
    }

    loop.id = requestAnimationFrame(frame)
    this.loops.push(loop)

    return () => {
      loop.on = false
      cancelAnimationFrame(loop.id)
    }
  }

  /** A listener outside the playing field that goes away with the game. */
  listen(target, type, handler) {
    target.addEventListener(type, handler)
    this.hooks.push({ target, type, handler })
  }

  /** The same animation once more, without forcing a reflow. */
  shake(node) {
    const first = node.classList.contains('bg-shake')
    node.classList.remove('bg-shake', 'bg-shake-b')
    node.classList.add(first ? 'bg-shake-b' : 'bg-shake')
  }

  win(score) {
    this.finish(true, score, null, null)
  }

  /** why: 'lost', 'time' or 'quit'. note is shown under the result. */
  fail(why, note) {
    this.finish(false, 0, why, note)
  }

  finish(won, score, why, note) {
    if (this.over) return
    this.over = true

    for (let i = 0; i < this.loops.length; i++) {
      this.loops[i].on = false
      cancelAnimationFrame(this.loops[i].id)
    }

    // The hints no longer apply. Their space stays, otherwise the panel jumps.
    this.keyBox.classList.add('is-off')
    this.clockFill.style.transition = 'none'
    this.clockFill.style.transform = 'scaleX(' + Math.max(0, (this.endsAt - performance.now()) / (this.seconds * 1000)) + ')'

    const box = make('div', 'bg-verdict' + (won ? '' : ' is-bad'), this.stage)
    make('span', 'te-mark', box).innerHTML = won ? TICK : CROSS
    make('div', 'te-h2', box, won ? t('games.won') : t('games.failed'))
    if (!won && note) make('div', 'te-meta', box, note)

    requestAnimationFrame(() => {
      requestAnimationFrame(() => { box.classList.add('is-in') })
    })

    this.timers.push(setTimeout(() => {
      if (live !== this) return

      const body = { run: this.run, won, score: won ? Math.max(0, Math.round(score)) : 0 }
      if (!won) body.why = why || 'lost'

      const send = this.send
      closeGame()
      send(body)
    }, VERDICT_MS))
  }
}

// ------------------------------------------------------------ Open and close

/** Tears down the running game without reporting anything. */
export function closeGame() {
  if (!live) return

  const session = live
  live = null

  for (let i = 0; i < session.timers.length; i++) {
    clearTimeout(session.timers[i])
    clearInterval(session.timers[i])
  }

  for (let l = 0; l < session.loops.length; l++) {
    session.loops[l].on = false
    cancelAnimationFrame(session.loops[l].id)
  }

  for (let h = 0; h < session.hooks.length; h++) {
    const hook = session.hooks[h]
    hook.target.removeEventListener(hook.type, hook.handler)
  }

  session.root.innerHTML = ''
}

/**
 * Starts a game in root. data = { run, game, setup, title }.
 * send(body) receives the result { run, won, score, why }.
 */
export function openGame(root, data, start, send) {
  closeGame()

  // A game that does not exist must not hold the player in focus.
  if (!start) {
    send({ run: data.run, won: false, score: 0, why: 'lost' })
    return
  }

  root.innerHTML = ''

  const session = new Session(root, data.run, data.setup, data.title, send)
  live = session

  session.handlers = start(session) || {}

  // The clock runs as one single transition over the whole playing time: that
  // costs no script per frame. The number next to it catches up four times a second.
  requestAnimationFrame(() => {
    if (live !== session) return

    session.panel.classList.add('is-in')
    session.clockFill.style.transition = 'transform ' + session.seconds + 's linear'
    session.clockFill.style.transform = 'scaleX(0)'
  })

  const ticker = setInterval(() => {
    if (live !== session) return clearInterval(ticker)
    if (session.over) return

    const rest = (session.endsAt - performance.now()) / 1000

    session.timeNode.textContent = clock(rest)
    session.timeNode.classList.toggle('is-short', rest <= SHORT_ON_TIME)

    if (rest <= 0) session.fail('time', t('games.time_up'))
  }, 250)

  session.timers.push(ticker)
}

/** Is this game (or any game at all) running right now? */
export function isLive(run) {
  return !!live && (run === undefined || live.run === run)
}

// ------------------------------------------------------------------- Keys

function forward(name, event) {
  if (!live || live.over) return
  const handler = live.handlers[name]
  if (handler) handler(event)
}

window.addEventListener('keydown', (event) => {
  if (!live) return

  // While a game is open, the keys belong to it: otherwise the space bar
  // scrolls the page or a window below reacts as well.
  if (event.key === ' ' || event.key.indexOf('Arrow') === 0 || event.key === 'Tab') event.preventDefault()
  event.stopImmediatePropagation()

  if (live.over) return

  if (event.key === 'Escape') {
    event.preventDefault()
    live.fail('quit', t('games.gave_up'))
    return
  }

  forward('keydown', event)
}, true)

window.addEventListener('keyup', (event) => {
  if (!live) return
  event.stopImmediatePropagation()
  forward('keyup', event)
}, true)

// If the window loses focus, no keyup arrives any more. A game that reads a
// held key is therefore told.
window.addEventListener('blur', () => {
  forward('blur', null)
})
