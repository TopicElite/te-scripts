import { useCallback, useEffect, useRef, useState } from 'react'
import { t } from '../../hooks/useLocale'

// Hand-built instead of <input type="color">: that opens an OS colour dialog,
// which a CEF page inside the game cannot show. Saturation/value on the pad,
// hue on the slider - both plain pointer maths, no library.

function hsvToRgb(h, s, v) {
  const c = v * s
  const x = c * (1 - Math.abs(((h / 60) % 2) - 1))
  const m = v - c

  const [r, g, b] =
    h < 60 ? [c, x, 0] :
    h < 120 ? [x, c, 0] :
    h < 180 ? [0, c, x] :
    h < 240 ? [0, x, c] :
    h < 300 ? [x, 0, c] : [c, 0, x]

  return {
    r: Math.round((r + m) * 255),
    g: Math.round((g + m) * 255),
    b: Math.round((b + m) * 255),
  }
}

function rgbToHsv({ r, g, b }) {
  const rn = r / 255
  const gn = g / 255
  const bn = b / 255

  const max = Math.max(rn, gn, bn)
  const min = Math.min(rn, gn, bn)
  const delta = max - min

  let h = 0
  if (delta !== 0) {
    if (max === rn) h = 60 * (((gn - bn) / delta) % 6)
    else if (max === gn) h = 60 * ((bn - rn) / delta + 2)
    else h = 60 * ((rn - gn) / delta + 4)
  }
  if (h < 0) h += 360

  return { h, s: max === 0 ? 0 : delta / max, v: max }
}

export function rgbToHex(rgb) {
  if (!rgb) return ''
  const part = (channel) => channel.toString(16).padStart(2, '0')
  return `#${part(rgb.r)}${part(rgb.g)}${part(rgb.b)}`.toUpperCase()
}

export function hexToRgb(hex) {
  const match = /^#?([0-9a-f]{6})$/i.exec(String(hex).trim())
  if (!match) return null

  const value = parseInt(match[1], 16)
  return { r: (value >> 16) & 255, g: (value >> 8) & 255, b: value & 255 }
}

function clamp01(value) {
  return Math.min(1, Math.max(0, value))
}

/**
 * The same colour at full brightness: the brightest channel at 255, hue and
 * saturation stay. Black has no hue and becomes white.
 *
 * For light (neon): the tube knows no brightness, a darker red there is only
 * a weaker light. The server does the same calculation (Tuning.neonColor) -
 * it is here so the field and the vehicle show the same.
 */
export function brightest(rgb) {
  const top = Math.max(rgb.r, rgb.g, rgb.b)
  if (top <= 0) return { r: 255, g: 255, b: 255 }

  const factor = 255 / top
  return {
    r: Math.min(255, Math.round(rgb.r * factor)),
    g: Math.min(255, Math.round(rgb.g * factor)),
    b: Math.min(255, Math.round(rgb.b * factor)),
  }
}

/**
 * 'bright' is the picker for light: brightness is fixed at full, the field
 * only chooses the saturation (white on the left, the full hue on the right).
 * Before, the vertical axis delivered a brightness too, and whoever did not
 * click at the very top got a neon that glowed weaker.
 */
export default function ColorPicker({ rgb, onChange, bright = false }) {
  const [hsv, setHsv] = useState(() => {
    const start = rgbToHsv(rgb ?? { r: 255, g: 0, b: 0 })
    return bright ? { ...start, v: 1 } : start
  })
  const [hexDraft, setHexDraft] = useState(rgbToHex(rgb))
  const padRef = useRef(null)
  const dragging = useRef(null)

  // The vehicle repaints on every change, so dragging is throttled - otherwise
  // one drag sends a few hundred callbacks into the game.
  const lastSent = useRef(0)
  const pending = useRef(null)

  // onChange is a new function on every render. As a dependency the cleanup
  // below would run on EVERY render and send the last dragged colour again -
  // an old drag would then overwrite every factory colour chosen later. So it
  // lives in a ref.
  const latest = useRef(onChange)
  latest.current = onChange

  const push = useCallback((next, force) => {
    const now = Date.now()
    pending.current = next

    if (!force && now - lastSent.current < 90) return

    lastSent.current = now
    pending.current = null
    latest.current(next)
  }, [])

  useEffect(() => {
    return () => {
      if (pending.current) latest.current(pending.current)
    }
  }, [])

  function apply(wanted, force) {
    const nextHsv = bright ? { ...wanted, v: 1 } : wanted
    setHsv(nextHsv)

    const next = hsvToRgb(nextHsv.h, nextHsv.s, nextHsv.v)
    setHexDraft(rgbToHex(next))
    push(next, force)
  }

  function padPosition(event) {
    const rect = padRef.current.getBoundingClientRect()
    return {
      s: clamp01((event.clientX - rect.left) / rect.width),
      v: 1 - clamp01((event.clientY - rect.top) / rect.height),
    }
  }

  useEffect(() => {
    function onMove(event) {
      if (dragging.current !== 'pad') return
      const { s, v } = padPosition(event)
      apply({ ...hsv, s, v })
    }

    function onUp() {
      if (dragging.current) {
        dragging.current = null

        if (pending.current) {
          const flush = pending.current
          pending.current = null
          latest.current(flush)
        }
      }
    }

    window.addEventListener('mousemove', onMove)
    window.addEventListener('mouseup', onUp)
    return () => {
      window.removeEventListener('mousemove', onMove)
      window.removeEventListener('mouseup', onUp)
    }
  }, [hsv])

  const current = hsvToRgb(hsv.h, hsv.s, hsv.v)
  const hueColor = rgbToHex(hsvToRgb(hsv.h, 1, 1))

  return (
    <div className={`mech-picker ${bright ? 'mech-picker--bright' : ''}`}>
      <div
        ref={padRef}
        className="mech-picker__pad"
        style={{ backgroundColor: hueColor }}
        onMouseDown={(event) => {
          dragging.current = 'pad'
          const { s, v } = padPosition(event)
          apply({ ...hsv, s, v })
        }}
      >
        <span
          className="mech-picker__dot"
          style={{ left: `${hsv.s * 100}%`, top: bright ? '50%' : `${(1 - hsv.v) * 100}%` }}
        />
      </div>

      <label className="te-slider mech-picker__hue">
      <input
        type="range"
        min="0"
        max="359"
        value={Math.round(hsv.h)}
        onChange={(event) => apply({ ...hsv, h: Number(event.target.value) }, true)}
      />
      </label>

      <div className="mech-picker__row">
        <span className="mech-picker__preview" style={{ background: rgbToHex(current) }} />
        <label className="te-field te-field--num">
        <input
          value={hexDraft}
          maxLength={7}
          placeholder={t('catalog.hex_input')}
          onChange={(event) => {
            setHexDraft(event.target.value)

            const typed = hexToRgb(event.target.value)
            if (typed) {
              const parsed = bright ? brightest(typed) : typed
              setHsv(rgbToHsv(parsed))
              push(parsed, true)
            }
          }}
        />
        </label>
      </div>
    </div>
  )
}
