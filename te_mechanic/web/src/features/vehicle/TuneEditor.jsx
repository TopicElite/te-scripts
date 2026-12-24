import { useCallback, useEffect, useRef, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Empty, Foot, Masthead, Panel, RangeSlider, Scene } from '../../components/ui'
import Stage from '../catalog/Stage'

// The four editors share this frame because they ask the same question:
// adjust, see right away, then save. The vehicle stands free in the picture -
// camera and stage are the same as in the catalog.
//
// The interface holds the values itself. Before, a slider's value came from
// the state Lua last sent - and Lua sent nothing back while dragging. So the
// slider jumped back to the old value on every step, and a lock against
// double clicks also discarded every movement while the previous call ran.

// How far one step goes. Coarse to get there, fine to hit it - an exhaust
// pipe is not hit in centimetre steps. Rotations in degrees.
const STEPS = [
  { id: 'coarse', move: 0.05, turn: 5, key: 'step_coarse' },
  { id: 'fine', move: 0.01, turn: 1, key: 'step_fine' },
]

// How often a dragged slider reaches Lua at most (ms). Always the LAST value
// is sent - the same pattern as turning in the stage.
const SEND_INTERVAL = 40

// The suspension sliders. 'source' says where the current value stands in
// the profile - the track width is one slider per axle and lies mirrored in
// two fields.
// 'part' says which suspension service unlocks this slider. Three services
// share the column but not the sliders: whoever only bought the tyre profile
// only sees its two.
// 'step' is the fine step (Shift), the arrow keys go five of them.
const SLIDERS = [
  { field: 'height', part: 'height', limit: 'height', step: 0.005, source: (s) => s.height },
  { field: 'offsetfront', part: 'offsets', limit: 'wheelOffset', step: 0.01,
    source: (s) => s.wheeloffsetfront?.['1'] },
  { field: 'offsetrear', part: 'offsets', limit: 'wheelOffset', step: 0.01,
    source: (s) => s.wheeloffsetrear?.['3'] },
  { field: 'camberfront', part: 'camber', limit: 'wheelRotation', step: 0.01,
    source: (s) => s.wheelrotationfront?.['0'] },
  { field: 'camberrear', part: 'camber', limit: 'wheelRotation', step: 0.01,
    source: (s) => s.wheelrotationrear?.['2'] },
  { field: 'wheelwidth', part: 'wheels', limit: 'wheelWidth', step: 0.01, source: (s) => s.wheelwidth },
  { field: 'wheelsize', part: 'wheels', limit: 'wheelSize', step: 0.01, source: (s) => s.wheelsize },
]

const COARSE = 5

// The five sliders of a point, axes as in the data model. The keys for them:
// left/right moves X, up/down Y, page up/down Z.
const POINT_AXES = [
  { axis: 'x', turn: false },
  { axis: 'y', turn: false },
  { axis: 'z', turn: false },
  { axis: 'rotX', turn: true },
  { axis: 'rotY', turn: true },
]

const POINT_KEYS = {
  ArrowLeft: ['x', -1],
  ArrowRight: ['x', 1],
  ArrowUp: ['y', 1],
  ArrowDown: ['y', -1],
  PageUp: ['z', 1],
  PageDown: ['z', -1],
}

// The salvo. Two fields per range in the saved state.
const BURST = [
  { id: 'pops', low: 'MinPops', high: 'MaxPops', limit: 'pops', step: 1,
    fallback: { min: 2, max: 10 }, format: (v) => String(v) },
  { id: 'delay', low: 'MinDelayMs', high: 'MaxDelayMs', limit: 'delay', step: 5,
    fallback: { min: 140, max: 350 }, format: (v) => String(v), unit: 'ms' },
  { id: 'jitter', low: 'ScaleJitterMin', high: 'ScaleJitterMax', limit: 'jitter', step: 0.05,
    fallback: { min: 0.85, max: 2 }, format: (v) => v.toFixed(2) },
  // The RPM stands in the state as a share of the maximum RPM. As a percent
  // it reads, as 0.55 it does not.
  { id: 'rpm', low: 'MinRPM', high: 'MaxRPM', limit: 'rpm', step: 0.01,
    fallback: { min: 0.1, max: 1 }, format: (v) => String(Math.round(v * 100)), unit: '%' },
]

const VIEWS = ['front', 'left', 'right', 'rear']

function clamp(value, bounds) {
  return Math.max(bounds.min, Math.min(bounds.max, value))
}

// Round floating point to the step: 0.1 + 0.2 should be 0.3, not
// 0.30000000000000004 - otherwise the saved profile contains noise.
function round(value) {
  return Math.round(value * 1000) / 1000
}

/**
 * Throttled sending to Lua: per key only the last value, at most every
 * SEND_INTERVAL ms. 'flush' sends whatever still waits right away - before
 * every call that relies on the current state (save, add point), so Lua does
 * not work with a value from 40 ms ago.
 */
function useThrottledNui() {
  const pending = useRef(new Map())
  const timer = useRef(null)

  const flush = useCallback(() => {
    if (timer.current) clearTimeout(timer.current)
    timer.current = null

    const calls = [...pending.current.values()]
    pending.current.clear()
    calls.forEach(({ name, data }) => fetchNui(name, data))
  }, [])

  const send = useCallback((key, name, data) => {
    pending.current.set(key, { name, data })
    if (!timer.current) timer.current = setTimeout(flush, SEND_INTERVAL)
  }, [flush])

  useEffect(() => () => {
    if (timer.current) clearTimeout(timer.current)
  }, [])

  return { send, flush }
}

/** The keys that apply right now, as a footnote. */
function Keys({ items }) {
  return (
    <span className="mech-editor__keys">
      {items.map(([key, label]) => (
        <span key={key} className="mech-editor__key">
          <kbd className="te-key">{key}</kbd>
          {label}
        </span>
      ))}
    </span>
  )
}

/**
 * View. The camera is turned with the mouse on the stage; the four buttons
 * jump to where you would otherwise drag for a long time - the exhaust, say.
 */
function Views({ initial }) {
  const [view, setView] = useState(initial)

  return (
    <div className="te-segment mech-opts">
      {VIEWS.map((entry) => (
        <button
          key={entry}
          type="button"
          className={view === entry ? 'is-active' : ''}
          onClick={() => {
            setView(entry)
            fetchNui('orbitFocus', { view: entry })
          }}
        >
          {t(`catalog.view_${entry}`)}
        </button>
      ))}
    </div>
  )
}

function Slider({ label, value, bounds, step, digits = 2, unit, disabled, current, note,
  onChange, onFocus }) {
  return (
    <div
      className={`mech-knob ${current ? 'is-current' : ''}`}
      onPointerDown={disabled ? undefined : onFocus}
    >
      <label className="te-slider">
        <span className="te-slider__head">
          <span className="te-label">{label}</span>
          {/* Degrees without a space (5°), metres with one (0.43 m) - as written. */}
          <span className="te-num">{value.toFixed(digits)}{unit === '°' ? unit : unit ? ` ${unit}` : ''}</span>
        </span>
        <input
          type="range"
          min={bounds.min}
          max={bounds.max}
          step={step}
          value={value}
          disabled={disabled}
          onFocus={onFocus}
          onChange={(event) => onChange(Number(event.target.value))}
        />
      </label>
      {note && <span className="te-meta mech-knob__note">{note}</span>}
    </div>
  )
}

// ── Suspension ─────────────────────────────────────────────────────────────

function stancerValues(editor) {
  const stancer = editor.stancer ?? {}
  const values = {}

  SLIDERS.forEach((entry) => {
    values[entry.field] = Number(entry.source(stancer) ?? 0)
  })

  return values
}

function StancerFields({ editor, send, onDirty }) {
  const [values, setValues] = useState(() => stancerValues(editor))
  const [current, setCurrent] = useState(0)

  useEffect(() => setValues(stancerValues(editor)), [editor])

  const limits = editor.limits ?? {}
  const unlocked = editor.unlocked ?? {}
  const wheels = editor.wheels ?? 'ok'

  // Width and size only work with tuning rims. If the model's wheel system is
  // broken, they never work - then do not show them at all instead of putting
  // up a slider that does nothing.
  const sliders = SLIDERS.filter((entry) =>
    unlocked[entry.part] && !(entry.part === 'wheels' && wheels === 'none'))

  const locked = (entry) => entry.part === 'wheels' && wheels === 'stock'
  const usable = sliders.filter((entry) => !locked(entry))

  const change = useCallback((entry, raw) => {
    const value = round(clamp(raw, limits[entry.limit] ?? { min: -1, max: 1 }))

    setValues((prev) => ({ ...prev, [entry.field]: value }))
    send(entry.field, 'tuneEditorField', { field: entry.field, value })
    onDirty()
  }, [limits, send, onDirty])

  // Arrow keys: up/down selects the slider, left/right adjusts it. On the
  // window and not on the slider, so it works without clicking first. The
  // browser also adjusts a focused slider itself - that is caught here,
  // otherwise every key press would count twice.
  const state = useRef({ values, current, usable })
  state.current = { values, current, usable }

  useEffect(() => {
    function onKey(event) {
      const { values: now, current: index, usable: list } = state.current
      if (list.length === 0) return

      if (event.key === 'ArrowUp' || event.key === 'ArrowDown') {
        event.preventDefault()
        const delta = event.key === 'ArrowUp' ? -1 : 1
        setCurrent(Math.max(0, Math.min(list.length - 1, index + delta)))
        return
      }

      if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return
      event.preventDefault()

      const entry = list[Math.min(index, list.length - 1)]
      const step = event.shiftKey ? entry.step : entry.step * COARSE
      const sign = event.key === 'ArrowRight' ? 1 : -1

      change(entry, now[entry.field] + sign * step)
    }

    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [change])

  if (sliders.length === 0) {
    return <Empty icon="lock" title={t('editor.nothing_unlocked')} />
  }

  const active = usable[Math.min(current, usable.length - 1)]

  return (
    <div className="mech-editor__sliders">
      {sliders.map((entry) => (
        <Slider
          key={entry.field}
          label={t(`editor.${entry.field}`)}
          value={values[entry.field]}
          bounds={limits[entry.limit] ?? { min: -1, max: 1 }}
          step={entry.step}
          disabled={locked(entry)}
          note={locked(entry) && entry.field === 'wheelsize' ? t('editor.wheels_stock') : null}
          current={entry === active}
          onFocus={() => setCurrent(usable.indexOf(entry))}
          onChange={(value) => change(entry, value)}
        />
      ))}
    </div>
  )
}

// ── Points ───────────────────────────────────────────────────────────────

function PointFields({ editor, send, flush, onDirty }) {
  const [points, setPoints] = useState(editor.offsets ?? [])
  const [selected, setSelected] = useState(editor.selected ?? 0)
  const [step, setStep] = useState(STEPS[0])

  // Adding, copying, mirroring and removing come back from Lua as a new state.
  // Moving does not - the interface holds that itself.
  useEffect(() => {
    setPoints(editor.offsets ?? [])
    setSelected(editor.selected ?? 0)
  }, [editor])

  const bounds = editor.bounds ?? {}
  const max = editor.maxPoints ?? 1
  const full = points.length >= max
  const point = points[selected] ?? points[0]

  const boundsOf = useCallback((axis) => (axis === 'rotX' || axis === 'rotY')
    ? (bounds.rot ?? { min: -180, max: 180 })
    : (bounds[axis] ?? { min: -8, max: 8 }), [bounds])

  const change = useCallback((axis, raw) => {
    const value = round(clamp(raw, boundsOf(axis)))

    setPoints((prev) => prev.map((entry, index) =>
      index === selected ? { ...entry, [axis]: value } : entry))
    send(`${selected}:${axis}`, 'tuneEditorSetPoint', { index: selected, axis, value })
    onDirty()
  }, [boundsOf, selected, send, onDirty])

  // Arrow keys as for the suspension, only with fixed axes: a point has three
  // directions, and each gets its pair of keys.
  const state = useRef({ point, step })
  state.current = { point, step }

  useEffect(() => {
    function onKey(event) {
      const binding = POINT_KEYS[event.key]
      const { point: now, step: size } = state.current
      if (!binding || !now) return

      event.preventDefault()

      const [axis, sign] = binding
      const delta = event.shiftKey ? STEPS[1].move : size.move

      change(axis, now[axis] + sign * delta)
    }

    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [change])

  // Everything that rebuilds the list only goes out once the dragged values
  // have arrived - otherwise Lua copies a point from 40 ms ago.
  function structural(name, data) {
    flush()
    fetchNui(name, data ?? {})
    if (name !== 'tuneEditorSelect') onDirty()
  }

  if (!point) return null

  return (
    <>
      <section className="mech-section">
        <div className="te-segment mech-opts">
          {points.map((entry, index) => (
            <button
              key={index}
              type="button"
              className={index === selected ? 'is-active' : ''}
              onClick={() => {
                setSelected(index)
                structural('tuneEditorSelect', { index })
              }}
            >
              {t('editor.point_n', { n: index + 1 })}
            </button>
          ))}
        </div>

        <div className="mech-detail__row">
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={full}
            title={full ? t('editor.points_full', { n: max }) : undefined}
            onClick={() => structural('tuneEditorAdd')}>
            <span>{t('editor.add')}</span>
          </button>
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={full}
            title={full ? t('editor.points_full', { n: max }) : undefined}
            onClick={() => structural('tuneEditorCopy')}>
            <span>{t('editor.copy')}</span>
          </button>
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={full}
            title={full ? t('editor.points_full', { n: max }) : t('editor.mirror_hint')}
            onClick={() => structural('tuneEditorMirror')}>
            <span>{t('editor.mirror')}</span>
          </button>
          <button type="button" className="te-btn te-btn--danger te-btn--sm"
            disabled={points.length <= 1}
            onClick={() => structural('tuneEditorRemove')}>
            <span>{t('editor.remove')}</span>
          </button>
        </div>
      </section>

      {/* The step size is a choice between two values - exactly the system's
          segment filter (ch. 05). It applies to sliders and arrow keys. */}
      <section className="mech-section mech-editor__step">
        <span className="te-label">{t('editor.step')}</span>
        <div className="te-segment mech-opts">
          {STEPS.map((entry) => (
            <button
              key={entry.id}
              type="button"
              className={step.id === entry.id ? 'is-active' : ''}
              onClick={() => setStep(entry)}
            >
              {t(`editor.${entry.key}`)}
            </button>
          ))}
        </div>
      </section>

      <section className="mech-section">
        <div className="mech-editor__sliders">
          {POINT_AXES.map((entry) => (
            <Slider
              key={entry.axis}
              label={t(`editor.axis_${entry.axis}`)}
              value={Number(point[entry.axis] ?? 0)}
              bounds={boundsOf(entry.axis)}
              step={entry.turn ? step.turn : step.move}
              digits={entry.turn ? 0 : 2}
              unit={entry.turn ? '°' : 'm'}
              onChange={(value) => change(entry.axis, value)}
            />
          ))}
        </div>
      </section>
    </>
  )
}

// ── Backfires ───────────────────────────────────────────────────────

function BurstFields({ burst, limits, onChange }) {
  return (
    <div className="mech-editor__sliders">
      {BURST.map((entry) => {
        const bounds = limits[entry.limit] ?? entry.fallback
        const label = t(`editor.burst_${entry.id}`)

        return (
          <div key={entry.id} className="mech-knob">
            <RangeSlider
              label={entry.unit ? `${label} (${entry.unit})` : label}
              min={bounds.min}
              max={bounds.max}
              step={entry.step}
              value={[Number(burst[entry.low]), Number(burst[entry.high])]}
              format={entry.format}
              onChange={([low, high]) => onChange({
                ...burst,
                [entry.low]: round(low),
                [entry.high]: round(high),
              })}
            />
          </div>
        )
      })}
    </div>
  )
}

// ── Editor ───────────────────────────────────────────────────────────────

export default function TuneEditor({ editor, onClose }) {
  const [dirty, setDirty] = useState(false)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState(null)
  const [burst, setBurst] = useState(editor.burst ?? {})
  const { send, flush } = useThrottledNui()

  useEscape(onClose)

  // Another editor is a new start: nothing adjusted, no message.
  useEffect(() => {
    setDirty(false)
    setError(null)
  }, [editor.mode])

  useEffect(() => {
    if (editor.burst) setBurst(editor.burst)
  }, [editor])

  const markDirty = useCallback(() => {
    setDirty(true)
    setError(null)
  }, [])

  const mode = editor.mode
  const points = mode === 'exhaust' || mode === 'purge'

  async function preview() {
    flush()
    await fetchNui('tuneEditorPreview', mode === 'burst' ? { burst } : {})
  }

  // The lock only guards saving: a save sent twice would write to the database
  // twice. The sliders stay free.
  async function save() {
    if (saving) return

    flush()
    setSaving(true)
    const response = await fetchNui('tuneEditorSave', mode === 'burst' ? { burst } : {})
    setSaving(false)

    if (!response?.ok) setError(response?.reason ?? 'editor.save_failed')
  }

  // The footnote says which keys apply right now - or what went wrong.
  let note = null
  if (error) {
    note = t(error)
  } else if (mode === 'stancer') {
    note = (
      <Keys items={[
        ['↑ ↓', t('editor.key_slider')],
        ['← →', t('editor.key_value')],
        ['Shift', t('editor.key_fine')],
      ]} />
    )
  } else if (points) {
    note = (
      <Keys items={[
        ['← →', 'X'],
        ['↑ ↓', 'Y'],
        [t('editor.key_page'), 'Z'],
        ['Shift', t('editor.key_fine')],
      ]} />
    )
  }

  return (
    <>
      {/* The same stage as in the catalog: dragging turns the camera, the
          wheel zooms. It also brings the hint for it - so it does not stand
          in the footer a second time. */}
      <Stage />

      <Scene align="left">
        <Panel className="te-panel--card mech-editor">
          <Masthead
            icon="edit"
            title={t(`editor.title_${mode}`)}
            sub={t(dirty ? 'editor.unsaved' : 'editor.saved_state')}
            onClose={onClose}
          />

          <div className="mech-editor__controls">
            <Views key={mode} initial={mode === 'stancer' ? null : 'rear'} />
          </div>

          <div className="mech-scroll">
            {mode === 'stancer' && (
              <div className="mech-section">
                <StancerFields editor={editor} send={send} onDirty={markDirty} />
              </div>
            )}

            {points && (
              <PointFields editor={editor} send={send} flush={flush} onDirty={markDirty} />
            )}

            {mode === 'burst' && (
              <div className="mech-section">
                <BurstFields
                  burst={burst}
                  limits={editor.limits ?? {}}
                  onChange={(next) => {
                    setBurst(next)
                    markDirty()
                  }}
                />
              </div>
            )}
          </div>

          <Foot note={note} bad={Boolean(error)}>
            <div className="mech-foot__actions">
              {mode !== 'stancer' && (
                <button type="button" className="te-btn te-btn--secondary te-btn--sm"
                  onClick={preview}>
                  <span>{t(mode === 'burst' ? 'editor.test' : 'editor.preview_button')}</span>
                </button>
              )}
              <button
                type="button"
                className="te-btn te-btn--primary te-btn--sm"
                disabled={saving}
                onClick={save}
              >
                <span>{t('app.save')}</span>
              </button>
            </div>
          </Foot>
        </Panel>
      </Scene>
    </>
  )
}
