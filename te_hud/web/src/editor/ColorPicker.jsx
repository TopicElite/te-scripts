import { useEffect, useRef, useState } from 'react'
import { t } from '../i18n'

/**
 * Colour picker built from our own parts.
 *
 * `<input type="color">` opens a dialog of the browser or operating system.
 * That cannot be relied on in FiveM's CEF (offscreen rendering), and it does
 * not fit the TE UI design. Hence our own: a colour field (more saturated to
 * the right, brighter to the top), below it the hue strip, swatches for quick
 * choice and a hex field.
 *
 * Brightness has a lower limit (MIN_V): a display in dark grey would no longer
 * be readable over the game scene. So the field only reaches down to MIN_V -
 * every point on it can be picked. A darkened locked part down to black would
 * look like a bug ("black area you cannot get to").
 */

// Tokens whose values are offered for quick choice.
const SWATCH_TOKENS = [
  '--te-chalk-100', '--te-chalk-200', '--te-rust-400', '--te-ochre-400',
  '--te-brass-400', '--te-accent-hi', '--hud-water', '--hud-steel',
]

// Second row: strong neon colours.
const NEON_TOKENS = [
  '--hud-neon-green', '--hud-neon-cyan', '--hud-neon-blue', '--hud-neon-violet',
  '--hud-neon-pink', '--hud-neon-red', '--hud-neon-orange', '--hud-neon-yellow',
]

export function tokenHex(token) {
  const value = getComputedStyle(document.documentElement).getPropertyValue(token).trim()
  return /^#[0-9a-f]{6}$/i.test(value) ? value.toLowerCase() : '#f0f1ef'
}

const MIN_V = 0.45

function hexToHsv(hex) {
  const r = parseInt(hex.slice(1, 3), 16) / 255
  const g = parseInt(hex.slice(3, 5), 16) / 255
  const b = parseInt(hex.slice(5, 7), 16) / 255
  const max = Math.max(r, g, b)
  const d = max - Math.min(r, g, b)
  let h = 0
  if (d) {
    if (max === r) h = ((g - b) / d) % 6
    else if (max === g) h = (b - r) / d + 2
    else h = (r - g) / d + 4
    h *= 60
    if (h < 0) h += 360
  }
  return { h, s: max ? d / max : 0, v: max }
}

function hsvToHex({ h, s, v }) {
  const c = v * s
  const x = c * (1 - Math.abs(((h / 60) % 2) - 1))
  const m = v - c
  const [r, g, b] = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x] : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x]
  const to = (n) => Math.round((n + m) * 255).toString(16).padStart(2, '0')
  return '#' + to(r) + to(g) + to(b)
}

const clamp = (n, lo, hi) => Math.max(lo, Math.min(hi, n))

/** Dragging with the mouse on a field; reports the position as 0..1 per axis. */
function useDrag(onPoint) {
  const ref = useRef(null)
  const active = useRef(false)

  function point(e) {
    const rect = ref.current.getBoundingClientRect()
    onPoint(clamp((e.clientX - rect.left) / rect.width, 0, 1), clamp((e.clientY - rect.top) / rect.height, 0, 1))
  }

  return {
    ref,
    onPointerDown: (e) => {
      if (e.button !== 0) return
      active.current = true
      e.currentTarget.setPointerCapture(e.pointerId)
      point(e)
    },
    onPointerMove: (e) => {
      if (active.current) point(e)
    },
    onPointerUp: () => {
      active.current = false
    },
    onPointerCancel: () => {
      active.current = false
    },
  }
}

/**
 * `minV` sets the brightness limit (0 = none, for backgrounds), `palette`
 * replaces the first row of swatches with fixed hex values.
 */
export default function ColorPicker({ value, fallbackToken, fallbackHex, onChange, onReset, minV = MIN_V, palette }) {
  const [swatches] = useState(() => palette || SWATCH_TOKENS.map(tokenHex))
  const [neons] = useState(() => NEON_TOKENS.map(tokenHex))
  const current = (value || fallbackHex || tokenHex(fallbackToken)).toLowerCase()
  // The picker keeps its own state: the hue cannot be recovered from grey
  // (saturation 0), it would otherwise jump to red.
  const [hsv, setHsv] = useState(() => hexToHsv(current))
  const [text, setText] = useState(current)

  useEffect(() => {
    setText(current)
    setHsv((prev) => (hsvToHex(prev) === current ? prev : hexToHsv(current)))
  }, [current])

  function pick(next) {
    const merged = { ...hsv, ...next }
    merged.v = Math.max(minV, merged.v)
    setHsv(merged)
    onChange(hsvToHex(merged))
  }

  // Vertical: top v = 1, bottom v = minV.
  const span = 1 - minV
  const area = useDrag((x, y) => pick({ s: x, v: 1 - y * span }))
  const hue = useDrag((x) => pick({ h: Math.min(359.9, x * 360) }))

  // Arrow keys for both fields, so the picker works without a mouse.
  function areaKey(e) {
    const step = e.shiftKey ? 0.1 : 0.02
    const move = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, step], ArrowDown: [0, -step] }[e.key]
    if (!move) return
    e.preventDefault()
    e.stopPropagation()
    pick({ s: clamp(hsv.s + move[0], 0, 1), v: clamp(hsv.v + move[1], minV, 1) })
  }
  function hueKey(e) {
    const step = e.shiftKey ? 30 : 5
    const move = { ArrowLeft: -step, ArrowRight: step }[e.key]
    if (!move) return
    e.preventDefault()
    e.stopPropagation()
    pick({ h: (hsv.h + move + 360) % 360 })
  }

  function type(e) {
    const next = e.target.value.trim()
    setText(next)
    if (/^#[0-9a-f]{6}$/i.test(next)) onChange(next.toLowerCase())
  }

  const pure = 'hsl(' + Math.round(hsv.h) + ',100%,50%)'

  return (
    <div className="hud-color">
      <div className="hud-color__area" {...area} tabIndex={0} role="slider" aria-label={t('editor.color.area')}
        aria-valuetext={t('editor.color.areaValue', { s: Math.round(hsv.s * 100), v: Math.round(hsv.v * 100) })}
        onKeyDown={areaKey} style={{ backgroundColor: pure, '--cp-dark': span }}>
        <span className="hud-color__knob" style={{ left: hsv.s * 100 + '%', top: clamp((1 - hsv.v) / span, 0, 1) * 100 + '%', background: current }} />
      </div>
      <div className="hud-color__hue" {...hue} tabIndex={0} role="slider" aria-label={t('editor.color.hue')}
        aria-valuemin={0} aria-valuemax={359} aria-valuenow={Math.round(hsv.h)} onKeyDown={hueKey}>
        <span className="hud-color__knob" style={{ left: (hsv.h / 360) * 100 + '%', top: '50%', background: pure }} />
      </div>
      <div className="hud-color__row">
        <span className="hud-color__now" style={{ background: current }} aria-hidden="true" />
        <label className={'te-field te-field--num hud-color__hex' + (/^#[0-9a-f]{6}$/i.test(text) ? '' : ' te-field--invalid')}>
          <input value={text} onChange={type} maxLength={7} spellCheck="false" aria-label={t('editor.color.hex')} />
        </label>
        <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={onReset} disabled={!value}>
          <span>{t('editor.reset')}</span>
        </button>
      </div>
      <div className="hud-color__swatches">
        {swatches.map((hex) => (
          <button key={hex} type="button" className={'hud-swatch' + (hex === current ? ' is-active' : '')}
            style={{ background: hex }} aria-label={t('editor.color.swatch', { hex })} onClick={() => onChange(hex)} />
        ))}
      </div>
      <span className="te-label">{t('editor.color.neon')}</span>
      <div className="hud-color__swatches">
        {neons.map((hex) => (
          <button key={hex} type="button" className={'hud-swatch' + (hex === current ? ' is-active' : '')}
            style={{ background: hex }} aria-label={t('editor.color.neonSwatch', { hex })} onClick={() => onChange(hex)} />
        ))}
      </div>
    </div>
  )
}
