import { useEffect, useState } from 'react'
import { Icon } from './Icon'
import { t } from '../hooks/useLocale'

/**
 * The shared components of the views built on TE UI.
 *
 * Nothing is invented here: every component combines the system classes
 * from te-ui.css. Where a view needs something the system does not have, it
 * is a modifier class of its own in app.css - never a redefined system class
 * (ch. 09).
 */

/* ---------------------------------------------------------------------------
   Stage and window
   --------------------------------------------------------------------------- */

/**
 * The area a panel lies on. Fixed on screen, without taking the mouse
 * itself - otherwise it catches the clicks that belong to the game.
 */
export function Scene({ align = 'center', children }) {
  return <div className={`mech-scene mech-scene--${align}`}>{children}</div>
}

/**
 * Entry following the TE UI pattern (ch. 06): the element renders with
 * `te-enter`, two frames later `te-enter--in` is added. Via state instead of
 * classList, because React rewrites the class list on every render.
 */
export function useEntered() {
  const [entered, setEntered] = useState(false)

  useEffect(() => {
    let inner = 0
    const outer = requestAnimationFrame(() => {
      inner = requestAnimationFrame(() => setEntered(true))
    })

    // Emergency exit. The panel starts at opacity:0 and only becomes visible
    // through this state - if requestAnimationFrame never fires, it stays
    // invisible, permanently. That is exactly what happens as soon as the page
    // is not painted from the browser's point of view; it is reproducible in
    // the headless preview. A timer as a second path costs nothing: if the
    // frame runs first, it just sets the same state again.
    const escape = setTimeout(() => setEntered(true), 150)

    return () => {
      cancelAnimationFrame(outer)
      cancelAnimationFrame(inner)
      clearTimeout(escape)
    }
  }, [])

  return entered
}

/** A window. The fade is short: the tablet opens often (ch. 06). */
export function Panel({ className = '', children }) {
  const entered = useEntered()

  return (
    <div className={`te-panel te-enter ${entered ? 'te-enter--in' : ''} ${className}`}>
      {children}
    </div>
  )
}

/**
 * Header. The scale is the first child, otherwise the grey part of the mark
 * is missing. Only the main panel carries the accent tile (`accent`), not
 * every dialog (ch. 09).
 */
/**
 * The header.
 *
 * 'onBack' and 'onClose' are called WITHOUT AN ARGUMENT - '() => onClose()'
 * and not 'onClose'. That is not cosmetic:
 *
 * Otherwise React passes the click event through, and several callers read
 * the first argument as "already answered" ('onClose={(answered) => { if
 * (!answered) fetchNui(...) }}', see App.jsx). An event object is truthy -
 * the call to Lua would never happen, 'SetNuiFocus' stay on, and the player
 * sit with a dead cursor in front of an empty screen.
 *
 * At the root and not at every call site: otherwise every new caller has to
 * know it again.
 */
export function Masthead({ icon = 'case', accent, title, sub, onBack, onClose, children }) {
  return (
    <header className="te-masthead">
      <span className="te-masthead__scale" aria-hidden="true" />
      {/* The way back stands on the LEFT, in place of the brand tile: it leads
          out of this view, and that is the reading direction. */}
      {onBack ? (
        <button
          type="button"
          className="te-btn te-btn--ghost te-btn--icon mech-back"
          aria-label={t('app.back')}
          title={t('app.back')}
          onClick={() => onBack()}
        >
          <Icon name="chevron" />
        </button>
      ) : (
        <Icon name={icon} className={`te-mark ${accent ? 'te-mark--accent' : ''}`} />
      )}
      <div className="te-masthead__titles">
        <h1 className="te-h3 te-truncate" title={title}>{title}</h1>
        {sub && <span className="te-masthead__sub">{sub}</span>}
      </div>
      {(children || onClose) && (
        <div className="te-masthead__right">
          {children}
          {onClose && (
            <button
              type="button"
              className="te-btn te-btn--ghost te-btn--icon"
              aria-label={t('app.close')}
              title={`${t('app.close')} (ESC)`}
              onClick={() => onClose()}
            >
              <Icon name="close" />
            </button>
          )}
        </div>
      )}
    </header>
  )
}

/** Key value in the header, right of the title. */
export function HeadValue({ label, children }) {
  return (
    <div className="te-masthead__ctx">
      <span className="te-label">{label}</span>
      <span className="te-masthead__ctx-val">{children}</span>
    </div>
  )
}

/* ---------------------------------------------------------------------------
   Navigation
   --------------------------------------------------------------------------- */

/**
 * Tabs. Next to the primary button, the active tab is the only second green
 * surface in the window (ch. 02).
 */
export function Tabs({ tabs, active, onSelect, className = '' }) {
  if (!tabs || tabs.length < 2) return null

  return (
    <nav className={`te-tabs ${className}`} role="tablist">
      {tabs.map((tab) => (
        <button
          key={tab.id}
          type="button"
          role="tab"
          aria-selected={tab.id === active}
          className={`te-tab ${tab.id === active ? 'is-active' : ''}`}
          onClick={() => onSelect(tab.id)}
        >
          {tab.label}
          {tab.count != null && <span className="te-tab__count">{tab.count}</span>}
        </button>
      ))}
    </nav>
  )
}

/** Search field above a list. */
export function SearchField({ value, onChange, placeholder, count, autoFocus }) {
  const filtered = value.trim() !== ''

  return (
    <label className="te-field">
      <Icon name="search" />
      <input
        type="search"
        value={value}
        placeholder={placeholder}
        autoFocus={autoFocus}
        onChange={(event) => onChange(event.target.value)}
        onKeyDown={(event) => {
          if (event.key === 'Escape' && filtered) {
            event.stopPropagation()
            onChange('')
          }
        }}
      />
      {count != null && <span className="te-label">{count}</span>}
    </label>
  )
}

/* ---------------------------------------------------------------------------
   State and numbers
   --------------------------------------------------------------------------- */

/**
 * State chip in one of the system's three levels.
 *
 * The views here historically know 'good' and 'bad'. 4.0 has no green
 * "all fine": a state that is right is the normal case and gets the neutral
 * chip. Only transition (warn) and critical (alert) are coloured (ch. 05).
 */
export function StatusChip({ tone, title, children }) {
  const mod = tone === 'warn'
    ? ' te-status--warn'
    : (tone === 'bad' || tone === 'alert') ? ' te-status--alert' : ''

  return (
    <span className={`te-status${mod}`} title={title}>
      <span className="te-status__dot" />
      {children}
    </span>
  )
}

/**
 * Condition bar. The fill shows severity, not status.
 *
 * The grade normally follows the value. Where the server decides it itself -
 * the vehicle HUD gets 'critical'/'worn' from Lua -, `tone` sets it:
 * otherwise the value would have to be bent so the colour is right.
 */
export function Gauge({ label, percent, value, tone }) {
  const pct = Math.max(0, Math.min(100, Math.round(percent)))
  const mod = tone ?? (pct < 25 ? 'crit' : pct < 55 ? 'warn' : 'ok')

  return (
    <div className="te-gauge">
      <span className="te-label te-gauge__label">{label}</span>
      <div className="te-gauge__track">
        <div className={`te-gauge__fill te-gauge__fill--${mod}`} style={{ width: `${pct}%` }} />
      </div>
      <span className="te-gauge__value">{value ?? `${pct} %`}</span>
    </div>
  )
}

/**
 * Progress. Filled neutrally - green would be a false signal here, because
 * progress is not success (ch. 05).
 */
export function Progress({ title, note, percent, running }) {
  const pct = Math.max(0, Math.min(100, Math.round(percent)))

  return (
    <div className={`te-progress ${running ? 'te-progress--running' : ''}`}>
      <div className="te-progress__head">
        <span className="te-row-title">{title}</span>
        <span className="te-progress__time">{pct} %</span>
      </div>
      <div className="te-progress__track">
        <div className="te-progress__fill" style={{ width: `${pct}%` }} />
      </div>
      {note && <span className="te-meta">{note}</span>}
    </div>
  )
}

/* ---------------------------------------------------------------------------
   Inputs
   --------------------------------------------------------------------------- */

/**
 * On/off switch.
 *
 * The system has none (ch. 05). The segment filter does not fit: it chooses
 * between values, it switches nothing - "Xenon light" as a single highlighted
 * button in a filter bar read like a choice, not like "on". The on state is
 * NEUTRAL (bright knob, right): green is reserved for the primary button and
 * the active tab, not for status.
 */
export function Switch({ checked, disabled, label, title, onChange }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked === true}
      disabled={disabled}
      title={title}
      className={`mech-switch ${checked ? 'is-on' : ''}`}
      onClick={() => onChange(!checked)}
    >
      <span className="mech-switch__label">{label}</span>
      <span className="mech-switch__track" aria-hidden="true">
        <span className="mech-switch__knob" />
      </span>
    </button>
  )
}

/**
 * Range slider with two handles: from - to.
 *
 * Built from two system sliders (.te-slider) on ONE track instead of a
 * drawing of its own: handle, focus ring and keyboard control are the
 * system's. The range draws the track itself so the fill can stand between
 * the handles.
 *
 * If both handles lie on top of each other, the lower one has to stay
 * grabbable: if it is in the upper half, it lies on top - otherwise it could
 * never be pulled away from the upper one again.
 */
export function RangeSlider({ label, min, max, step, value, format, onChange }) {
  const [low, high] = value
  const span = max - min || 1
  const from = ((low - min) / span) * 100
  const to = ((high - min) / span) * 100
  const show = format ?? ((entry) => String(entry))

  return (
    <div className="te-slider mech-range">
      <span className="te-slider__head">
        <span className="te-label">{label}</span>
        <span className="te-num">{show(low)} – {show(high)}</span>
      </span>
      <div className="mech-range__body">
        <span className="mech-range__track" aria-hidden="true" />
        <span className="mech-range__rail" aria-hidden="true">
          <span className="mech-range__fill" style={{ left: `${from}%`, width: `${to - from}%` }} />
        </span>
        <input
          type="range"
          className={from > 50 ? 'is-top' : ''}
          aria-label={t('app.range_from', { label })}
          min={min}
          max={max}
          step={step}
          value={low}
          onChange={(event) => onChange([Math.min(Number(event.target.value), high), high])}
        />
        <input
          type="range"
          aria-label={t('app.range_to', { label })}
          min={min}
          max={max}
          step={step}
          value={high}
          onChange={(event) => onChange([low, Math.max(Number(event.target.value), low)])}
        />
      </div>
    </div>
  )
}

/** Empty state: names what is missing and how it gets there. */
export function Empty({ icon = 'box', title, text }) {
  return (
    <div className="te-empty">
      <Icon name={icon} />
      {title && <div className="te-empty__title">{title}</div>}
      {text && <div className="te-empty__text">{text}</div>}
    </div>
  )
}

/* ---------------------------------------------------------------------------
   Dialog
   --------------------------------------------------------------------------- */

/** Confirmation or small choice above the view. */
export function Modal({ title, desc, onClose, children, actions }) {
  const entered = useEntered()

  return (
    <div className={`te-scrim te-enter ${entered ? 'te-enter--in' : ''}`} onMouseDown={onClose}>
      <div
        className={`te-modal te-enter ${entered ? 'te-enter--in' : ''}`}
        onMouseDown={(event) => event.stopPropagation()}
      >
        <div className="te-modal__head">
          <div className="te-h3">{title}</div>
          {desc && <p className="te-modal__desc">{desc}</p>}
        </div>
        {children && <div className="te-modal__body">{children}</div>}
        {actions && <div className="te-modal__foot">{actions}</div>}
      </div>
    </div>
  )
}

/** Footer of a panel: a message on the left, the actions on the right. */
export function Foot({ note, bad, children }) {
  return (
    <footer className="mech-foot">
      {note != null && (
        <span className={`te-meta mech-foot__note ${bad ? 'mech-foot__note--bad' : ''}`}>
          {note}
        </span>
      )}
      {children}
    </footer>
  )
}

/**
 * A button for something that cannot be taken back: the first click only asks,
 * the second within four seconds does it.
 */
export function ConfirmButton({ className = '', disabled, label, question, onConfirm }) {
  const [asking, setAsking] = useState(false)

  useEffect(() => {
    if (!asking) return undefined
    const timer = setTimeout(() => setAsking(false), 4000)
    return () => clearTimeout(timer)
  }, [asking])

  return (
    <button
      type="button"
      className={`te-btn te-btn--danger ${className}`}
      disabled={disabled}
      onClick={() => {
        setAsking(!asking)
        if (asking) onConfirm()
      }}
    >
      <span>{asking ? question : label}</span>
    </button>
  )
}
