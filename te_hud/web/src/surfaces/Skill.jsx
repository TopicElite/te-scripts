import { useEffect, useRef, useState } from 'react'
import { useKeydown } from './parts'
import { toList } from './rich'
import { t } from '../i18n'

/**
 * Skill check (lib.skillCheck).
 *
 * A hand runs once around the circle. Whoever presses the shown key while it
 * stands in the bright zone passes the round. Wrong key, wrong moment or a
 * full turn without a press: failed.
 *
 * 'difficulty' as in ox_lib: 'easy' | 'medium' | 'hard' or
 * { areaSize (degrees), speedMultiplier }, as a list = several rounds.
 * ONE result goes back at the end.
 *
 * The hand is the only place in the project with its own rAF loop: it runs
 * only while a round runs, writes `transform` straight into the DOM (no React
 * state per frame) and ends with the unmount.
 */
const AREA = { easy: 50, medium: 40, hard: 25 }
const SPEED = { easy: 1, medium: 1.5, hard: 1.75 }

// ox_lib turns the hand by 'speedMultiplier' degrees per timer tick; in
// Chromium the timer fires at most every 4 ms. Hence the base speed: 'easy'
// takes about 1.4 s for a turn. Cross-check in game.
const DEGREES_PER_SECOND = 250

// The zone starts at 120 degrees at the earliest, so there is time to react
// between start and hit (as in ox_lib).
const EARLIEST = 120

const IGNORED = ['shift', 'control', 'alt', 'altgraph', 'meta', 'capslock', 'tab', 'dead', 'unidentified']

function spec(difficulty) {
  if (difficulty !== null && typeof difficulty === 'object') {
    return {
      area: Math.max(5, Math.min(220, Number(difficulty.areaSize) || AREA.medium)),
      speed: Math.max(0.1, Number(difficulty.speedMultiplier) || 1),
    }
  }

  return { area: AREA[difficulty] || AREA.easy, speed: SPEED[difficulty] || SPEED.easy }
}

function makeRound(difficulty, inputs) {
  const { area, speed } = spec(difficulty)
  const room = Math.max(1, 360 - area - EARLIEST)

  return {
    area,
    speed,
    start: EARLIEST + Math.floor(Math.random() * room),
    key: inputs.length > 0 ? inputs[Math.floor(Math.random() * inputs.length)] : 'e',
  }
}

// Angle clockwise from 12 o'clock -> point on the circle (viewBox 200).
function point(angle, radius) {
  const rad = (angle * Math.PI) / 180
  return `${(100 + radius * Math.sin(rad)).toFixed(2)} ${(100 - radius * Math.cos(rad)).toFixed(2)}`
}

function keyLabel(key) {
  if (key === ' ') return t('surfaces.skill.space')
  return key.length === 1 ? key.toUpperCase() : key
}

const RADIUS = 70

export default function Skill({ props, emit }) {
  const rounds = Array.isArray(props.difficulty) ? props.difficulty : [props.difficulty]
  const inputs = toList(props.inputs).map((key) => String(key).toLowerCase())

  const [index, setIndex] = useState(0)
  const [round, setRound] = useState(() => makeRound(rounds[0], inputs))

  const hand = useRef(null)
  const angle = useRef(0)
  const over = useRef(false)

  function finish(success) {
    if (over.current) return

    if (success && index < rounds.length - 1) {
      setIndex(index + 1)
      setRound(makeRound(rounds[index + 1], inputs))
      return
    }

    over.current = true
    emit('done', success)
  }

  // The function changes with every round; the loop calls it through the ref,
  // so it does not restart on every render.
  const finishRef = useRef(finish)
  finishRef.current = finish

  useEffect(() => {
    let frame = 0
    let last = null
    let running = true

    angle.current = 0
    if (hand.current) hand.current.style.transform = 'rotate(0deg)'

    function tick(now) {
      if (!running || over.current) return

      if (last !== null) {
        // A stall (loading screen, stutter) must not let the hand jump over
        // the zone.
        const elapsed = Math.min(50, now - last)
        angle.current += (elapsed / 1000) * round.speed * DEGREES_PER_SECOND
      }
      last = now

      if (angle.current >= 360) {
        finishRef.current(false)
        return
      }

      if (hand.current) hand.current.style.transform = `rotate(${angle.current.toFixed(2)}deg)`
      frame = requestAnimationFrame(tick)
    }

    frame = requestAnimationFrame(tick)

    return () => {
      running = false
      cancelAnimationFrame(frame)
    }
  }, [round])

  useKeydown((event) => {
    if (over.current || event.repeat) return

    const key = event.key.toLowerCase()
    if (IGNORED.indexOf(key) !== -1) return
    // With given keys only these count; anything else is no attempt.
    if (inputs.length > 0 && inputs.indexOf(key) === -1) return

    event.preventDefault()

    const at = angle.current
    finish(key === round.key && at >= round.start && at <= round.start + round.area)
  })

  const from = round.start
  const to = round.start + round.area
  const arc = `M ${point(from, RADIUS)} A ${RADIUS} ${RADIUS} 0 ${round.area > 180 ? 1 : 0} 1 ${point(to, RADIUS)}`

  return (
    <div className="sf-skill" role="img" aria-label={t('surfaces.skill.label', { key: keyLabel(round.key) })}>
      <svg className="sf-skill__dial" viewBox="0 0 200 200" aria-hidden="true">
        <circle className="sf-skill__disc" cx="100" cy="100" r="94" />
        <circle className="sf-skill__track" cx="100" cy="100" r={RADIUS} />
        <path className="sf-skill__zone" d={arc} />
      </svg>

      <div className="sf-skill__hand" ref={hand} aria-hidden="true">
        <span className="sf-skill__tick" />
      </div>

      <div className="sf-skill__center">
        <span className="sf-key sf-key--lg">{keyLabel(round.key)}</span>
        {rounds.length > 1 ? (
          <span className="sf-skill__rounds te-num">{index + 1}/{rounds.length}</span>
        ) : null}
      </div>
    </div>
  )
}
