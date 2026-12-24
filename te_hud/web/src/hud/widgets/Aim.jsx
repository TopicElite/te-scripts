import { useEffect, useState } from 'react'
import Frame from '../Frame'
import { useHud } from '../../store/hud'
import { useG } from '../../store/layout'
import { t as tr } from '../../i18n'

// ---------------------------------------------------------------------------
// Crosshair. Visible only while aiming ('aim' from client/modules/frame.lua).
// It always looks the same, no matter what one aims at - that is why it
// exists (see there).
// ---------------------------------------------------------------------------
export function Crosshair({ def }) {
  const on = useHud('aim')
  const shape = useG('xhShape')
  const outline = useG('xhOutline')
  if (!on) return null
  return (
    <Frame def={def}>
      <span className={'hud-xh hud-xh--' + shape + (outline ? ' has-ol' : '')} aria-hidden="true" />
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Countdown (exports.te_hud:Timer). Lua sends the remaining time only on
// changes; in between the display counts by itself - and renders only when a
// new second begins.
// ---------------------------------------------------------------------------
function clock(sec) {
  const s = Math.max(0, Math.ceil(sec))
  const m = Math.floor(s / 60)
  return String(m).padStart(2, '0') + ':' + String(s % 60).padStart(2, '0')
}

function leftSince(t, at) {
  return Math.max(0, Math.ceil(t.remaining - (performance.now() - at) / 1000))
}

function TimerBody({ t }) {
  const frozen = t.paused || t.sample
  const [left, setLeft] = useState(() => (frozen || t.at == null ? Math.ceil(t.remaining) : leftSince(t, t.at)))

  useEffect(() => {
    if (frozen) {
      setLeft(Math.ceil(t.remaining))
      return undefined
    }
    const at = t.at ?? performance.now()
    const first = leftSince(t, at)
    setLeft(first)
    if (first <= 0) return undefined
    const id = setInterval(() => {
      const next = leftSince(t, at)
      setLeft(next)
      if (next <= 0) clearInterval(id)
    }, 250)
    return () => clearInterval(id)
  }, [t, frozen])

  // Colours as before in the territory script: from 60 s ochre, from 15 s rust.
  const tone = t.paused ? 'is-paused' : left <= 15 ? 'is-crit' : left <= 60 ? 'is-warn' : ''
  return (
    <div className="hud-panel hud-timer">
      {t.label && <span className="hud-timer__label">{t.label}</span>}
      <span className={'hud-timer__time hud-num ' + tone}>{clock(left)}</span>
      {t.paused && <span className="hud-timer__note hud-muted">{tr('hud.timer.paused')}</span>}
      {t.warn && <span className="hud-timer__warn">{t.warn}</span>}
    </div>
  )
}

export function Timer({ def }) {
  const list = useHud('timer')
  if (!list) return null
  // Older form (a single object) from the preview.
  const timers = Array.isArray(list) ? list : [list]
  if (!timers.length) return null
  return (
    <Frame def={def}>
      <div className="hud-timers">
        {timers.map((t) => <TimerBody key={(t.id || 't') + ':' + (t.rev || 0)} t={t} />)}
      </div>
    </Frame>
  )
}
