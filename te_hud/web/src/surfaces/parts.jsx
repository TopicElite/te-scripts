import { useEffect, useRef } from 'react'
import { ICONS } from '../hud/icons'
import { t } from '../i18n'

/**
 * Building blocks shared by several surfaces: glyphs, key badge, window head,
 * key hook.
 */

// Control glyphs of the windows. Deliberately separate from the HUD icon set:
// that one is for content (fuel, heart, radio), these are for the mechanics of
// a window.
const GLYPHS = {
  right: 'M9 6l6 6-6 6',
  left: 'M15 6l-6 6 6 6',
  down: 'M6 9l6 6 6-6',
  back: 'M11 6l-6 6 6 6M5 12h14',
  close: 'M6 6l12 12M18 6L6 18',
  check: 'M5 12l5 5 9-10',
  more: 'M6 12h.01M12 12h.01M18 12h.01',
}

export function Glyph({ name, className }) {
  return (
    <svg
      className={className}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.75"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d={GLYPHS[name]} />
    </svg>
  )
}

// ox_lib scripts name icons after Font Awesome ('fa-solid fa-car', 'car',
// { 'fas', 'car' }). That font is not available here - it would be a new
// dependency and a second icon style. The shared set (te-icons.js from
// te_bridge/ui, loaded by index.html) maps the names; what it cannot map is
// dropped (in a data row the name is the identifier, the icon is decoration).
// Two names of the shared set have a different name in the HUD set.
const HUD_NAME = { check: 'ok', search: 'magnifying-glass' }

function sharedIcons() {
  return typeof window !== 'undefined' && window.TEIcons ? window.TEIcons : null
}

const IMAGE = /^(https?:|nui:|data:image\/)|\.(png|webp|jpe?g|gif|svg)(\?.*)?$/i

/** HUD icon name and, without one, the shared icon's markup; null when neither knows it. */
function resolveIcon(icon) {
  const raw = Array.isArray(icon) ? icon.join(' ') : icon
  if (typeof raw !== 'string') return null

  const set = sharedIcons()
  const name = set ? set.resolve(raw) : raw.trim().split(/\s+/).pop().replace(/^fa-/, '')
  if (!name) return null
  const hud = HUD_NAME[name] || name
  if (ICONS[hud]) return { hud }
  const svg = set ? set.get(name) : ''
  return svg ? { svg } : null
}

/** Icon of an ox_lib entry: image address, known name or nothing. */
export function ItemIcon({ icon, className }) {
  if (typeof icon === 'string' && IMAGE.test(icon)) {
    return <img className={`sf-icon sf-icon--img ${className || ''}`} src={icon} alt="" />
  }

  const found = resolveIcon(icon)
  if (!found) return null
  if (found.svg) {
    // Markup of the shared set: static strings from te-icons.js, never user input.
    return <span className={`sf-icon sf-icon--set ${className || ''}`} dangerouslySetInnerHTML={{ __html: found.svg }} />
  }

  return (
    <svg
      className={`sf-icon ${className || ''}`}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.75"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d={ICONS[found.hud]} />
    </svg>
  )
}

/** Does the entry have a displayable icon? (decides whether a list reserves an icon column) */
export function hasIcon(icon) {
  return (typeof icon === 'string' && IMAGE.test(icon)) || resolveIcon(icon) !== null
}

export function isImageIcon(icon) {
  return typeof icon === 'string' && IMAGE.test(icon)
}

/** Path of the HUD set only: the radial menu draws into one SVG and cannot embed the shared markup. */
export function iconPath(icon) {
  const found = resolveIcon(icon)
  return found && found.hud ? ICONS[found.hud] : null
}

/**
 * Head of a window: scale piece at the top edge (the one accent), title, on
 * the right the key that closes. The badge is a button - whoever has the mouse
 * in hand clicks it.
 */
export function WindowHead({ title, onBack, onClose, closeKey = 'ESC' }) {
  return (
    <header className="sf-head">
      {onBack ? (
        <button type="button" className="sf-head__back" onClick={onBack} aria-label={t('surfaces.back')}>
          <Glyph name="back" />
        </button>
      ) : null}
      <h2 className="sf-head__title te-h3">{title}</h2>
      {onClose ? (
        <button type="button" className="sf-key" onClick={onClose} aria-label={t('surfaces.close')}>
          {closeKey}
        </button>
      ) : null}
    </header>
  )
}

/**
 * Key hook for a window. Hangs on `window`, not on an element: menu, skill
 * check and radial have no mouse cursor and thus no focused element that
 * would get the key.
 */
export function useKeydown(handler) {
  const saved = useRef(handler)
  saved.current = handler

  useEffect(() => {
    function onKey(event) {
      saved.current(event)
    }

    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [])
}

/** Narrow bar 0-100. Static, hence width instead of transform. */
export function Bar({ value }) {
  const percent = Math.max(0, Math.min(100, Number(value) || 0))
  return (
    <span className="sf-bar" role="progressbar" aria-valuenow={percent} aria-valuemin={0} aria-valuemax={100}>
      <span className="sf-bar__fill" style={{ width: `${percent}%` }} />
    </span>
  )
}

/** Keep the focus on the controls of a window (Tab). */
export function trapTab(event, container) {
  if (event.key !== 'Tab' || !container) return

  const nodes = container.querySelectorAll(
    'button:not([disabled]), input:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])',
  )
  if (nodes.length === 0) return

  const first = nodes[0]
  const last = nodes[nodes.length - 1]
  const active = document.activeElement

  if (!container.contains(active)) {
    event.preventDefault()
    first.focus()
  } else if (event.shiftKey && active === first) {
    event.preventDefault()
    last.focus()
  } else if (!event.shiftKey && active === last) {
    event.preventDefault()
    first.focus()
  }
}
