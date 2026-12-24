import { useState } from 'react'
import { t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import ColorPicker, { brightest } from '../catalog/ColorPicker'

// The pattern editor for the underglow.
//
// A pattern is a sequence of steps: which tubes light up, in which colour,
// for how long - and how long everything is off afterwards. The format is
// kept compatible with older tuner scripts, so patterns built there keep
// working. It is saved in the tuning state ('rgb_profiles.custom_presets'),
// checked on the server (Tuning.neonPattern) - the limits here are only so
// they show while typing.
//
// Every driver with fitted lighting may do this: the customer designs his
// light himself, that is no workshop work.

// Order as in the catalog and in the switches above.
const ZONES = [
  { id: 'front', key: 'vehicle.zone_front' },
  { id: 'rear', key: 'vehicle.zone_rear' },
  { id: 'left', key: 'vehicle.zone_left' },
  { id: 'right', key: 'vehicle.zone_right' },
]

const FALLBACK_LIMITS = {
  maxSteps: 24,
  durationMs: { min: 50, max: 5000, default: 400 },
  pauseMs: { min: 0, max: 5000, default: 0 },
}

function clampMs(value, bounds) {
  const number = Math.round(Number(value))
  if (!Number.isFinite(number)) return bounds.default
  return Math.min(bounds.max, Math.max(bounds.min, number))
}

// A saved step as a draft. Copied so typing never changes the state from Lua
// that still counts as "saved".
function toDraft(step) {
  return {
    color: { ...(step.color ?? { r: 255, g: 255, b: 255 }) },
    zones: { ...(step.zones ?? {}) },
    durationMs: step.durationMs,
    pauseMs: step.pauseMs ?? 0,
  }
}

// What gets saved: times within their limits, colour at full brightness.
function toSaved(steps, limits) {
  return steps.map((step) => ({
    color: brightest(step.color),
    zones: {
      left: step.zones.left === true,
      right: step.zones.right === true,
      front: step.zones.front === true,
      rear: step.zones.rear === true,
    },
    durationMs: clampMs(step.durationMs, limits.durationMs),
    pauseMs: clampMs(step.pauseMs, limits.pauseMs),
  }))
}

function sameSteps(a, b) {
  return JSON.stringify(a) === JSON.stringify(b)
}

function MsField({ label, value, bounds, onChange }) {
  return (
    <label className="te-field te-field--num mech-pstep__ms" title={`${bounds.min}–${bounds.max} ms`}>
      <input
        inputMode="numeric"
        aria-label={label}
        value={value}
        onChange={(event) => onChange(event.target.value.replace(/[^0-9]/g, '').slice(0, 5))}
        onBlur={() => onChange(clampMs(value, bounds))}
      />
      <span className="te-meta">ms</span>
    </label>
  )
}

export default function NeonPatternEditor({ menu, neon, profiles, store, call, onBack }) {
  const limits = { ...FALLBACK_LIMITS, ...(menu.neonPatterns ?? {}) }
  const durations = limits.durationMs ?? FALLBACK_LIMITS.durationMs
  const pauses = limits.pauseMs ?? FALLBACK_LIMITS.pauseMs
  const slots = limits.slots?.length ? limits.slots : ['5', '6', '7', '8']

  const saved = profiles.custom_presets ?? {}

  const [slot, setSlot] = useState(slots[0])
  // Drafts per slot: whoever switches between patterns loses nothing.
  const [drafts, setDrafts] = useState({})
  const [current, setCurrent] = useState(0)
  const [note, setNote] = useState(null)
  const [busy, setBusy] = useState(false)

  const savedSteps = (saved[slot]?.steps ?? []).map(toDraft)
  const steps = drafts[slot] ?? savedSteps
  const dirty = drafts[slot] !== undefined
    && !sameSteps(toSaved(drafts[slot], limits), toSaved(savedSteps, limits))

  const previewing = menu.neonAnimation === 'preview'
  const neonOn = neon.enabled === true
  const full = steps.length >= limits.maxSteps
  const active = steps[current] ? current : 0

  function edit(next) {
    setDrafts({ ...drafts, [slot]: next })
    setNote(null)
  }

  function changeStep(index, fields) {
    edit(steps.map((step, position) => (position === index ? { ...step, ...fields } : step)))
  }

  function addStep() {
    if (full) return

    // The new step takes the selected one as a template - that is how a chaser
    // is built, by switching only the tube.
    const template = steps[active]
    const step = template
      ? toDraft(template)
      : {
        color: { ...(neon.color ?? { r: 255, g: 255, b: 255 }) },
        zones: { left: true, right: true, front: true, rear: true },
        durationMs: durations.default,
        pauseMs: pauses.default,
      }

    edit([...steps, step])
    setCurrent(steps.length)
  }

  function removeStep(index) {
    edit(steps.filter((_, position) => position !== index))
    setCurrent(Math.max(0, Math.min(active, steps.length - 2)))
  }

  function pickSlot(next) {
    setSlot(next)
    setCurrent(0)
    setNote(null)
  }

  async function togglePreview() {
    setNote(null)

    if (previewing) {
      await call('carNeonAnimation', {})
      return
    }

    const response = await call('carNeonPreview', {
      slot,
      pattern: { steps: toSaved(steps, limits) },
    })

    if (!response?.ok && response?.reason) setNote({ text: t(response.reason), bad: true })
  }

  async function save() {
    setBusy(true)
    setNote(null)

    // An empty pattern is a deleted one: the slot drops out of the list.
    const presets = { ...saved }
    if (steps.length > 0) {
      presets[slot] = { label: saved[slot]?.label ?? t('vehicle.pattern_slot', { n: slot }), steps: toSaved(steps, limits) }
    } else {
      delete presets[slot]
    }

    const response = await store({ rgb_profiles: { ...profiles, custom_presets: presets } })
    setBusy(false)

    if (response?.ok) {
      const next = { ...drafts }
      delete next[slot]
      setDrafts(next)
      setNote({ text: t('vehicle.pattern_saved'), bad: false })
    } else {
      setNote({ text: t('vehicle.pattern_save_failed'), bad: true })
    }
  }

  const selected = steps[active]

  return (
    <div className="mech-vdrawer__block mech-pattern">
      <div className="mech-pattern__head">
        <span className="te-label">{t('vehicle.patterns_edit')}</span>
        <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={onBack}>
          <span>{t('app.back')}</span>
        </button>
      </div>

      <div className="te-segment mech-opts" role="tablist">
        {slots.map((key) => {
          const count = (drafts[key] ?? saved[key]?.steps ?? []).length
          return (
            <button
              key={key}
              type="button"
              role="tab"
              aria-selected={slot === key}
              className={slot === key ? 'is-active' : ''}
              onClick={() => pickSlot(key)}
            >
              <span>{saved[key]?.label ?? t('vehicle.pattern_slot', { n: key })}</span>
              <span className="te-num mech-pattern__count">{count}</span>
            </button>
          )
        })}
      </div>

      <div className="mech-pattern__body">
        <div className="mech-pattern__steps">
          {steps.length > 0 && (
            <div className="mech-pstep mech-pstep--head" aria-hidden="true">
              <span />
              <span className="te-label">{t('vehicle.pattern_color')}</span>
              <span className="te-label">{t('vehicle.pattern_zones')}</span>
              <span className="te-label mech-pstep__numhead">{t('vehicle.pattern_on')}</span>
              <span className="te-label mech-pstep__numhead">{t('vehicle.pattern_pause')}</span>
              <span />
            </div>
          )}

          {steps.map((step, index) => (
            <div
              key={index}
              className={`mech-pstep ${index === active ? 'is-current' : ''}`}
            >
              <span className="te-num mech-pstep__index">{index + 1}</span>

              {/* The colour field selects the step: the colour picker next to
                  it always belongs to the selected one. */}
              <button
                type="button"
                className="mech-pstep__swatch"
                aria-label={t('vehicle.pattern_pick_color', { n: index + 1 })}
                aria-pressed={index === active}
                style={{ background: `rgb(${step.color.r}, ${step.color.g}, ${step.color.b})` }}
                onClick={() => setCurrent(index)}
              />

              <div className="te-segment mech-opts mech-pstep__zones">
                {ZONES.map((zone) => (
                  <button
                    key={zone.id}
                    type="button"
                    aria-pressed={step.zones[zone.id] === true}
                    className={step.zones[zone.id] ? 'is-active' : ''}
                    onClick={() => {
                      setCurrent(index)
                      changeStep(index, { zones: { ...step.zones, [zone.id]: !step.zones[zone.id] } })
                    }}
                  >
                    <span>{t(zone.key)}</span>
                  </button>
                ))}
              </div>

              <MsField
                label={t('vehicle.pattern_on')}
                value={step.durationMs}
                bounds={durations}
                onChange={(value) => changeStep(index, { durationMs: value })}
              />
              <MsField
                label={t('vehicle.pattern_pause')}
                value={step.pauseMs}
                bounds={pauses}
                onChange={(value) => changeStep(index, { pauseMs: value })}
              />

              <button
                type="button"
                className="te-btn te-btn--ghost te-btn--icon te-btn--sm"
                aria-label={t('vehicle.pattern_remove', { n: index + 1 })}
                title={t('vehicle.pattern_remove', { n: index + 1 })}
                onClick={() => removeStep(index)}
              >
                <Icon name="close" />
              </button>
            </div>
          ))}

          {steps.length === 0 && (
            <div className="te-empty mech-pattern__empty">
              <div className="te-empty__title">{t('vehicle.pattern_empty')}</div>
              <div className="te-empty__text">{t('vehicle.pattern_empty_text')}</div>
            </div>
          )}

          <button
            type="button"
            className="te-btn te-btn--secondary te-btn--sm mech-pattern__add"
            disabled={full}
            title={full ? t('vehicle.pattern_full', { n: limits.maxSteps }) : undefined}
            onClick={addStep}
          >
            <Icon name="plus" />
            <span className="te-btn__sep" />
            <span>{t('vehicle.pattern_add')}</span>
          </button>
        </div>

        {selected && (
          <div className="mech-pattern__picker">
            <span className="te-label">{t('vehicle.pattern_color_of', { n: active + 1 })}</span>
            <ColorPicker
              key={`${slot}-${active}`}
              bright
              rgb={selected.color}
              onChange={(color) => changeStep(active, { color })}
            />
          </div>
        )}
      </div>

      <div className="mech-pattern__foot">
        {(note || dirty || !neonOn) && (
          <span className={`te-meta mech-foot__note ${note?.bad ? 'mech-foot__note--bad' : ''}`}>
            {note?.text ?? (dirty ? t('editor.unsaved') : t('vehicle.neon_off_hint'))}
          </span>
        )}

        <button
          type="button"
          className="te-btn te-btn--secondary te-btn--sm"
          disabled={!previewing && (steps.length === 0 || !neonOn)}
          title={!neonOn ? t('vehicle.neon_off_hint') : undefined}
          onClick={togglePreview}
        >
          <span>{t(previewing ? 'vehicle.pattern_stop' : 'vehicle.pattern_play')}</span>
        </button>
        <button
          type="button"
          className="te-btn te-btn--primary te-btn--sm"
          disabled={busy || !dirty}
          onClick={save}
        >
          <span>{t('app.save')}</span>
        </button>
      </div>
    </div>
  )
}
