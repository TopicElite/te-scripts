import { useRef } from 'react'
import { hud, useHud, useHudSel } from '../store/hud'
import { layoutStore, useG, useLayout } from '../store/layout'
import { getViewport } from './viewport'
import { offsetScale } from './spread'
import { t } from '../i18n'

/**
 * The frame of every display: position, size, colour - and in edit mode the
 * dragging.
 *
 * A display returns `<Frame def={def}>…</Frame>`, or `null` when it has
 * nothing to show right now. It needs to know nothing more about positions.
 *
 * Position = anchor + offset: `ax` l|c|r and `ay` t|c|b say from which edge
 * (or from the centre) it is measured, `x`/`y` are the offset in stage
 * units. A display "24 from the right edge" thus stays in its corner on 21:9
 * as well.
 */

// How close to the screen centre a display must be to get anchored to the
// centre (share of the stage).
const CENTER_ZONE = 0.12
// At least this much of a display stays on screen.
const KEEP = 30

export function placeStyle(pos, scale, spread = 1) {
  const style = {}
  const x = pos.x * spread
  const y = pos.y * spread
  if (pos.ax === 'l') style.left = x + 'px'
  else if (pos.ax === 'r') style.right = x + 'px'
  else style.left = 'calc(50% + ' + x + 'px)'

  if (pos.ay === 't') style.top = y + 'px'
  else if (pos.ay === 'b') style.bottom = y + 'px'
  else style.top = 'calc(50% + ' + y + 'px)'

  style.transformOrigin =
    (pos.ax === 'l' ? 'left' : pos.ax === 'r' ? 'right' : 'center') + ' ' +
    (pos.ay === 't' ? 'top' : pos.ay === 'b' ? 'bottom' : 'center')
  style.transform =
    'translate(' + (pos.ax === 'c' ? '-50%' : '0') + ',' + (pos.ay === 'c' ? '-50%' : '0') + ')' +
    (scale === 1 ? '' : ' scale(' + scale + ')')
  return style
}

function luma(hex) {
  const n = parseInt(hex.slice(1), 16)
  return (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255
}

function hexRgb(hex) {
  const n = parseInt(hex.slice(1), 16)
  return (n >> 16) + ',' + ((n >> 8) & 255) + ',' + (n & 255)
}

function limit(pos, spread) {
  const vp = getViewport()
  const mx = (pos.ax === 'c' ? vp.w / 2 - KEEP : vp.w - KEEP) / spread
  const my = (pos.ay === 'c' ? vp.h / 2 - KEEP : vp.h - KEEP) / spread
  pos.x = Math.max(pos.ax === 'c' ? -mx : 0, Math.min(mx, pos.x))
  pos.y = Math.max(pos.ay === 'c' ? -my : 0, Math.min(my, pos.y))
  return pos
}

/**
 * After letting go: move the anchor to the nearest edge (or the centre)
 * without the display moving. Whoever drags a display from bottom left to
 * top right wants it at the top right edge afterwards - on a wider screen
 * too.
 */
function reanchor(el, spread) {
  const vp = getViewport()
  const r = el.getBoundingClientRect()
  const left = r.left / vp.zoom
  const right = r.right / vp.zoom
  const top = r.top / vp.zoom
  const bottom = r.bottom / vp.zoom
  const cx = (left + right) / 2
  const cy = (top + bottom) / 2

  const ax = Math.abs(cx - vp.w / 2) < vp.w * CENTER_ZONE ? 'c' : cx < vp.w / 2 ? 'l' : 'r'
  const ay = Math.abs(cy - vp.h / 2) < vp.h * CENTER_ZONE ? 'c' : cy < vp.h / 2 ? 't' : 'b'
  return {
    ax,
    ay,
    x: Math.round((ax === 'l' ? left : ax === 'r' ? vp.w - right : cx - vp.w / 2) / spread),
    y: Math.round((ay === 't' ? top : ay === 'b' ? vp.h - bottom : cy - vp.h / 2) / spread),
  }
}

export function setWidget(id, patch, fallback) {
  const l = layoutStore.get()
  const base = l.w[id] || fallback || { ax: 'l', ay: 't', x: 24, y: 24 }
  layoutStore.replace({ ...l, w: { ...l.w, [id]: { ...base, ...patch } } })
}

/**
 * Handle at the free corner (the one away from the anchor) of a display with
 * `size`: dragging it changes width and height, the anchored corner stays.
 */
function ResizeHandle({ def, pos, scale, spread }) {
  const drag = useRef(null)
  // The room left to the screen edge counts on screen, where the offset has grown.
  const onScreen = { ...pos, x: pos.x * spread, y: pos.y * spread }
  const left = pos.ax === 'r'
  const top = pos.ay === 'b'

  function onDown(e) {
    if (e.button !== 0) return
    e.preventDefault()
    e.stopPropagation()
    const now = def.size.fit(onScreen, scale, getViewport())
    drag.current = { x: e.clientX, y: e.clientY, w: now.w, h: now.h }
    e.currentTarget.setPointerCapture(e.pointerId)
    hud.set({ sel: def.id })
  }

  function onMove(e) {
    const d = drag.current
    if (!d) return
    e.stopPropagation()
    const vp = getViewport()
    // Centred: both sides move, so the corner follows with twice the change.
    const dx = ((e.clientX - d.x) / vp.zoom / scale) * (left ? -1 : 1) * (pos.ax === 'c' ? 2 : 1)
    const dy = ((e.clientY - d.y) / vp.zoom / scale) * (top ? -1 : 1) * (pos.ay === 'c' ? 2 : 1)
    const g = layoutStore.get().g
    const snap = (v) => (g.grid ? Math.round(v / g.gridSize) * g.gridSize : Math.round(v))
    const clamp = (v, rule) => Math.max(rule.min, Math.min(rule.max, v))
    const next = { w: clamp(snap(d.w + dx), def.size.w), h: clamp(snap(d.h + dy), def.size.h) }
    setWidget(def.id, def.size.fit({ ...onScreen, ...next }, scale, vp), def.fallback)
  }

  function onUp(e) {
    if (!drag.current) return
    e.stopPropagation()
    drag.current = null
  }

  return (
    <span
      className={'hud-resize' + (left ? ' is-left' : '') + (top ? ' is-top' : '')}
      title={t('editor.widget.resize')}
      onPointerDown={onDown}
      onPointerMove={onMove}
      onPointerUp={onUp}
      onPointerCancel={onUp}
    />
  )
}

export default function Frame({ def, className, children }) {
  const id = def.id
  const stored = useLayout((l) => l.w[id])
  const globalScale = useG('scale')
  const globalBg = useG('bg')
  const edit = useHud('edit')
  const selected = useHudSel('sel', (sel) => sel === id)
  const ref = useRef(null)
  const drag = useRef(null)

  const preset = useLayout((l) => l.preset)
  let pos = stored || def.fallback
  // Fixed displays (registry.js, 'locked') always stand at the place of their
  // base layout - even if an old or pasted layout had them elsewhere. Size
  // and colour from the layout still apply.
  if (def.locked) {
    const home = (def.pos && (def.pos[preset] || def.pos.base)) || def.fallback
    pos = { ...pos, ax: home.ax, ay: home.ay, x: home.x, y: home.y }
  }
  const scale = def.noScale ? 1 : (def.fixedScale ? 1 : globalScale / 100) * ((pos.scale || 100) / 100)
  const spread = offsetScale(def, globalScale)
  const style = placeStyle(pos, scale, spread)
  // The player colour applies only inside the display. It sits as --c on the
  // frame itself, not on the stage - changing a variable on the parent
  // element recomputes the styles of all children.
  const color = pos.color || def.suggest || (def.color ? 'var(' + def.color + ')' : null)
  if (color) style['--c'] = color
  // Text on a surface in --c (key cap): dark on light, light on dark player
  // colours.
  if (pos.color) style['--c-ink'] = luma(pos.color) > 0.55 ? 'var(--te-bark-950)' : 'var(--te-chalk-100)'
  // Own background: --hud-bg is computed on the stage from --hud-a and is
  // inherited as a finished value. A different --hud-a here would therefore
  // have no effect - so the finished colour goes straight onto the frame.
  if (!def.noBg && (pos.bgColor || Number.isFinite(pos.bgA))) {
    const rgb = pos.bgColor ? hexRgb(pos.bgColor) : 'var(--hud-bg-rgb)'
    const a = (Number.isFinite(pos.bgA) ? pos.bgA : globalBg) / 100
    style['--hud-bg'] = 'rgba(' + rgb + ',' + a + ')'
    // The ring status is opaque inside, otherwise the fill would shine through.
    if (pos.bgColor) style['--hud-ring-bg'] = pos.bgColor
  }
  // Glowing background: in the own background colour, else in the colour of
  // the display - the dark base colour would glow invisibly.
  const bgNeon = !def.noBg && pos.bgGlow
  if (bgNeon) style['--hud-glow'] = pos.bgColor || color || 'var(--te-chalk-100)'

  let cls = 'hud-w'
  if (className) cls += ' ' + className
  if (selected) cls += ' is-sel'
  if (pos.glow && color) cls += ' is-neon'
  if (bgNeon) cls += ' is-bgneon'
  if (def.locked) cls += ' is-locked'

  if (!edit) {
    return (
      <div ref={ref} className={cls} style={style}>
        {children}
      </div>
    )
  }

  function onDown(e) {
    if (e.button !== 0) return
    e.preventDefault()
    if (def.locked) {
      // Selecting yes (size, colour), dragging no.
      hud.set({ sel: id })
      return
    }
    drag.current = { sx: e.clientX, sy: e.clientY, ox: pos.x, oy: pos.y, q: { ax: pos.ax, ay: pos.ay, x: pos.x, y: pos.y }, moved: false }
    ref.current.setPointerCapture(e.pointerId)
    hud.set({ sel: id })
  }

  // While dragging, the position is written straight into the DOM. Only
  // letting go goes into the store - otherwise every mouse move renders.
  function onMove(e) {
    const d = drag.current
    if (!d) return
    const vp = getViewport()
    const g = layoutStore.get().g
    const dx = (e.clientX - d.sx) / vp.zoom
    const dy = (e.clientY - d.sy) / vp.zoom
    if (!d.moved && Math.abs(dx) < 2 && Math.abs(dy) < 2) return
    d.moved = true

    let x = d.ox + (d.q.ax === 'r' ? -dx : dx) / spread
    let y = d.oy + (d.q.ay === 'b' ? -dy : dy) / spread
    if (g.grid) {
      x = Math.round(x / g.gridSize) * g.gridSize
      y = Math.round(y / g.gridSize) * g.gridSize
    }
    d.q.x = x
    d.q.y = y
    limit(d.q, spread)

    const el = ref.current
    const next = placeStyle(d.q, scale, spread)
    el.style.left = next.left || ''
    el.style.right = next.right || ''
    el.style.top = next.top || ''
    el.style.bottom = next.bottom || ''
    el.classList.add('is-drag')
  }

  function onUp() {
    const d = drag.current
    if (!d) return
    drag.current = null
    const el = ref.current
    el.classList.remove('is-drag')
    if (d.moved) setWidget(id, reanchor(el, spread), def.fallback)
  }

  return (
    <div
      ref={ref}
      className={cls}
      style={style}
      data-name={def.name}
      data-id={id}
      onPointerDown={onDown}
      onPointerMove={onMove}
      onPointerUp={onUp}
      onPointerCancel={onUp}
    >
      {children}
      {def.size && <ResizeHandle def={def} pos={pos} scale={scale} spread={spread} />}
    </div>
  )
}
