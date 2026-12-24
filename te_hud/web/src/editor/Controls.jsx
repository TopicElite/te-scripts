import { setG } from '../hud/layoutModel'
import { useG, useLayout } from '../store/layout'
import ColorPicker from './ColorPicker'

/**
 * Controls of the settings window in TE UI 4.0 style.
 * Everything here is neutral: in the window only the active tab and the one
 * primary button are green (rules 1 and 2).
 */

export function Segment({ value, choices, onChange, label }) {
  return (
    <div className="te-segment hud-seg" role="group" aria-label={label}>
      {choices.map(([key, text]) => (
        <button key={key} type="button" className={key === value ? 'is-active' : undefined} aria-pressed={key === value} onClick={() => onChange(key)}>
          {text}
        </button>
      ))}
    </div>
  )
}

/** Switch. The design system has none; it sits on the tokens of the slider. */
export function Toggle({ value, onChange, label, ariaLabel }) {
  return (
    <button type="button" className="hud-toggle" role="switch" aria-checked={!!value} aria-label={ariaLabel} onClick={() => onChange(!value)}>
      <span className="hud-toggle__track" aria-hidden="true">
        <span className="hud-toggle__thumb" />
      </span>
      <span className="hud-toggle__label">{label}</span>
    </button>
  )
}

export function Slider({ value, min, max, step, unit, label, onChange }) {
  return (
    <label className="te-slider">
      <span className="te-slider__head">
        <span className="te-label">{label}</span>
        <span className="te-num te-meta">
          {value}
          {unit ? ' ' + unit : ''}
        </span>
      </span>
      <input type="range" min={min} max={max} step={step} value={value} onChange={(e) => onChange(Number(e.target.value))} />
    </label>
  )
}

export function Group({ title, children }) {
  return (
    <section className="hud-group">
      <h2 className="hud-group__title">{title}</h2>
      {children}
    </section>
  )
}

/**
 * Draws an option from hud/options.js or from the registry. Reads and writes
 * by itself, so a changed setting renders only its own control again.
 */
export function OptionControl({ opt }) {
  if (opt.type === 'action') {
    return (
      <button type="button" className="te-btn te-btn--secondary te-btn--sm hud-action" onClick={opt.run}>
        <span>{opt.label}</span>
      </button>
    )
  }
  return <GlobalOption opt={opt} />
}

function GlobalOption({ opt }) {
  const value = useG(opt.key)
  const shown = useLayout((l) => (opt.when ? !!opt.when(l.g) : true))
  if (!shown) return null
  const set = (next) => setG(opt.key, next)

  if (opt.type === 'toggle') return <Toggle value={value} label={opt.label} onChange={set} />
  if (opt.type === 'color') {
    return (
      <div className="hud-opt">
        <span className="te-label">{opt.label}</span>
        <ColorPicker key={opt.key} value={value === opt.fallback ? undefined : value} fallbackHex={opt.fallback}
          onChange={set} onReset={() => set(opt.fallback)} />
      </div>
    )
  }
  if (opt.type === 'slider') {
    return <Slider value={value} min={opt.min} max={opt.max} step={opt.step} unit={opt.unit} label={opt.label} onChange={set} />
  }
  if (opt.type === 'list') {
    // Every row is set in its own font, so you see what you pick.
    return (
      <div className="hud-opt">
        <span className="te-label">{opt.label}</span>
        <div className="hud-list" role="radiogroup" aria-label={opt.label}>
          {opt.choices.map(([key, label, family]) => (
            <button key={key} type="button" role="radio" aria-checked={value === key}
              className={'hud-list__row' + (value === key ? ' is-on' : '')} onClick={() => set(key)}>
              <span style={family ? { fontFamily: family } : undefined}>{label}</span>
              <span className="hud-list__sample" style={family ? { fontFamily: family } : undefined}>128 km/h</span>
            </button>
          ))}
        </div>
      </div>
    )
  }
  return (
    <div className="hud-opt">
      <span className="te-label">{opt.label}</span>
      <Segment value={value} choices={opt.choices} label={opt.label} onChange={set} />
    </div>
  )
}
