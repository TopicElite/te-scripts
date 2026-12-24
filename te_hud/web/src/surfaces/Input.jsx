import { useEffect, useRef, useState } from 'react'
import Select from './Select'
import { WindowHead, trapTab, useKeydown } from './parts'
import { toList } from './rich'
import { getLanguage, t } from '../i18n'
import {
  colorOutput,
  dateOutput,
  hexToHsl,
  hslToHex,
  isHex,
  normalizeHex,
  timeOutput,
  toDateField,
  toTimeField,
} from './values'

/**
 * Input dialog (lib.inputDialog).
 *
 * All row types of ox_lib: input, number, checkbox, select, multi-select,
 * slider, color, date, date-range, time, textarea. Back goes a list with one
 * value per row, in the same form as before (see values.js); an empty field is
 * `null`.
 *
 * Checks run on submit, not while typing: an error message under a field one
 * is just filling in is noise.
 *
 * There is ALWAYS exactly one answer ('submit' or 'cancel'). Lua waits for it;
 * without it the mouse cursor would stay on screen.
 */
const SIZES = ['xs', 'sm', 'md', 'lg', 'xl']

function number(value) {
  return window.TEUI.fmt.number(Number(value), { locale: window.TEUI.current().numberLocale || (getLanguage() === 'de' ? 'de-DE' : 'en-US') })
}

function optionList(row) {
  return toList(row.options).map((option) => {
    if (option === null || typeof option !== 'object') return { value: option, label: String(option) }
    return { value: option.value, label: String(option.label === undefined || option.label === null ? option.value : option.label) }
  })
}

function initial(row) {
  switch (row.type) {
    case 'checkbox':
      return row.checked === true
    case 'slider':
      return Number(row.default === undefined || row.default === null ? (row.min || 0) : row.default)
    case 'select':
      return row.default === undefined ? null : row.default
    case 'multi-select':
      return toList(row.default)
    case 'color':
      return typeof row.default === 'string' ? row.default : ''
    case 'date':
      return toDateField(row.default)
    case 'date-range': {
      const pair = toList(row.default)
      return [toDateField(pair[0]), toDateField(pair[1])]
    }
    case 'time':
      return toTimeField(row.default)
    default:
      return row.default === undefined || row.default === null ? '' : String(row.default)
  }
}

function output(row, value) {
  switch (row.type) {
    case 'checkbox':
      return value === true
    case 'number':
      return value === '' ? null : Number(value)
    case 'slider':
      return Number(value)
    case 'select':
      return value === undefined || value === '' ? null : value
    case 'multi-select':
      return value.length > 0 ? value : null
    case 'color':
      return value ? colorOutput(value, row.format) : null
    case 'date':
      return dateOutput(value, row)
    case 'date-range': {
      const from = dateOutput(value[0], row)
      const to = dateOutput(value[1], row)
      return from === null || to === null ? null : [from, to]
    }
    case 'time':
      return timeOutput(value, row)
    default:
      return value === '' ? null : value
  }
}

// Names the problem and the way out, never just "invalid".
function check(row, value) {
  const type = row.type

  let empty = value === '' || value === null || value === undefined
  if (type === 'checkbox') empty = value !== true
  if (type === 'multi-select') empty = value.length === 0
  if (type === 'date-range') empty = !value[0] && !value[1]

  if (empty) {
    if (!row.required) return null
    return type === 'checkbox' ? t('surfaces.input.mustCheck') : t('surfaces.input.required')
  }

  if (type === 'number') {
    const parsed = Number(value)
    if (!Number.isFinite(parsed)) return t('surfaces.input.notNumber')
    if (typeof row.min === 'number' && parsed < row.min) return t('surfaces.input.tooSmall', { min: number(row.min) })
    if (typeof row.max === 'number' && parsed > row.max) return t('surfaces.input.tooLarge', { max: number(row.max) })
  }

  if (type === 'input' || type === undefined) {
    if (typeof row.min === 'number' && value.length < row.min) return t('surfaces.input.tooShort', { min: row.min })
    if (typeof row.max === 'number' && value.length > row.max) return t('surfaces.input.tooLong', { max: row.max })
  }

  if (type === 'color' && !isHex(value)) return t('surfaces.input.notColor')

  if (type === 'date-range') {
    if (!value[0] || !value[1]) return t('surfaces.input.rangeBoth')
    if (value[0] > value[1]) return t('surfaces.input.rangeOrder')
  }

  return null
}

function ColorField({ id, index, value, disabled, invalid, onChange }) {
  const [open, setOpen] = useState(false)
  const valid = isHex(value)
  const hsl = valid ? hexToHsl(value) : { h: 0, s: 0, l: 50 }

  function setPart(part, amount) {
    onChange(hslToHex({ ...hsl, [part]: Number(amount) }))
  }

  return (
    <div className="sf-color">
      <div className="sf-color__line">
        <button
          type="button"
          className="sf-color__swatch"
          disabled={disabled}
          aria-expanded={open}
          aria-label={open ? t('surfaces.input.colorClose') : t('surfaces.input.colorOpen')}
          onClick={() => setOpen(!open)}
        >
          {/* The swatch shows the entered value - data, not decoration. */}
          <span className="sf-color__fill" style={valid ? { background: normalizeHex(value) } : undefined} />
        </button>
        <div className={`te-field te-field--num sf-color__hex ${invalid ? 'te-field--invalid' : ''}`}>
          <input
            id={id}
            data-field={index}
            type="text"
            value={value}
            placeholder="#RRGGBB"
            maxLength={7}
            spellCheck={false}
            disabled={disabled}
            onChange={(event) => onChange(event.target.value.trim())}
          />
        </div>
      </div>

      {open ? (
        <div className="sf-color__sliders">
          {[
            ['h', t('surfaces.input.hue'), 360, '°'],
            ['s', t('surfaces.input.saturation'), 100, ' %'],
            ['l', t('surfaces.input.lightness'), 100, ' %'],
          ].map(([part, label, max, unit]) => (
            <label key={part} className="te-slider">
              <span className="te-slider__head">
                <span className="te-label">{label}</span>
                <span className="te-num sf-slider__value">{Math.round(hsl[part])}{unit}</span>
              </span>
              <input
                type="range"
                min={0}
                max={max}
                step={1}
                value={Math.round(hsl[part])}
                disabled={disabled}
                onChange={(event) => setPart(part, event.target.value)}
              />
            </label>
          ))}
        </div>
      ) : null}
    </div>
  )
}

function Field({ row, index, value, error, onChange }) {
  const id = `sf-field-${index}`
  const invalid = Boolean(error)
  const disabled = row.disabled === true
  const [revealed, setRevealed] = useState(false)
  const area = useRef(null)

  // 'autosize': the height follows the text up to the limit 'max' (lines).
  useEffect(() => {
    const node = area.current
    if (!node || !row.autosize) return

    node.style.height = 'auto'
    const line = parseFloat(getComputedStyle(node).lineHeight) || 20
    const limit = typeof row.max === 'number' ? row.max * line : Infinity
    node.style.height = `${Math.min(node.scrollHeight, limit)}px`
  }, [value, row.autosize, row.max])

  const fieldClass = (extra) => `te-field ${extra || ''} ${invalid ? 'te-field--invalid' : ''}`

  switch (row.type) {
    case 'checkbox':
      return (
        <label className="sf-checkline">
          <input
            id={id}
            data-field={index}
            type="checkbox"
            className="sf-checkbox"
            checked={value === true}
            disabled={disabled}
            onChange={(event) => onChange(event.target.checked)}
          />
          <span>{row.label}{row.required ? <span className="sf-label__req" aria-hidden="true"> *</span> : null}</span>
        </label>
      )

    case 'number':
      return (
        <div className={fieldClass('te-field--num')}>
          <input
            id={id}
            data-field={index}
            type="number"
            value={value}
            placeholder={row.placeholder}
            min={row.min}
            max={row.max}
            step={row.step || 'any'}
            disabled={disabled}
            onChange={(event) => onChange(event.target.value)}
          />
        </div>
      )

    case 'select':
    case 'multi-select':
      return (
        <Select
          id={id}
          fieldIndex={index}
          options={optionList(row)}
          value={value}
          multiple={row.type === 'multi-select'}
          placeholder={row.placeholder}
          disabled={disabled}
          invalid={invalid}
          searchable={row.searchable === true}
          clearable={row.clearable === true}
          max={row.maxSelectedValues}
          onChange={onChange}
        />
      )

    case 'slider':
      return (
        <div className="te-slider">
          <input
            id={id}
            data-field={index}
            type="range"
            min={row.min === undefined ? 0 : row.min}
            max={row.max === undefined ? 100 : row.max}
            step={row.step || 1}
            value={value}
            disabled={disabled}
            onChange={(event) => onChange(Number(event.target.value))}
          />
        </div>
      )

    case 'color':
      return (
        <ColorField id={id} index={index} value={value} disabled={disabled} invalid={invalid} onChange={onChange} />
      )

    case 'date':
      return (
        <div className={fieldClass('te-field--num sf-native')}>
          <input
            id={id}
            data-field={index}
            type="date"
            value={value}
            min={toDateField(row.min) || undefined}
            max={toDateField(row.max) || undefined}
            disabled={disabled}
            onChange={(event) => onChange(event.target.value)}
          />
        </div>
      )

    case 'date-range':
      return (
        <div className="sf-range">
          <div className={fieldClass('te-field--num sf-native')}>
            <input
              id={id}
              data-field={index}
              type="date"
              aria-label={t('surfaces.input.rangeStart', { label: row.label })}
              value={value[0]}
              disabled={disabled}
              onChange={(event) => onChange([event.target.value, value[1]])}
            />
          </div>
          <span className="sf-range__to">{t('surfaces.input.rangeTo')}</span>
          <div className={fieldClass('te-field--num sf-native')}>
            <input
              type="date"
              aria-label={t('surfaces.input.rangeEnd', { label: row.label })}
              value={value[1]}
              min={value[0] || undefined}
              disabled={disabled}
              onChange={(event) => onChange([value[0], event.target.value])}
            />
          </div>
        </div>
      )

    case 'time':
      return (
        <div className={fieldClass('te-field--num sf-native')}>
          <input
            id={id}
            data-field={index}
            type="time"
            value={value}
            disabled={disabled}
            onChange={(event) => onChange(event.target.value)}
          />
        </div>
      )

    case 'textarea':
      return (
        <div className={fieldClass('sf-area')}>
          <textarea
            id={id}
            data-field={index}
            ref={area}
            rows={typeof row.min === 'number' ? row.min : 3}
            value={value}
            placeholder={row.placeholder}
            disabled={disabled}
            onChange={(event) => onChange(event.target.value)}
          />
        </div>
      )

    default:
      return (
        <div className={fieldClass()}>
          <input
            id={id}
            data-field={index}
            type={row.password && !revealed ? 'password' : 'text'}
            value={value}
            placeholder={row.placeholder}
            maxLength={typeof row.max === 'number' ? row.max : undefined}
            disabled={disabled}
            autoComplete="off"
            spellCheck={false}
            onChange={(event) => onChange(event.target.value)}
          />
          {row.password ? (
            <button type="button" className="sf-reveal" onClick={() => setRevealed(!revealed)}>
              {revealed ? t('surfaces.input.hide') : t('surfaces.input.show')}
            </button>
          ) : null}
        </div>
      )
  }
}

export default function Input({ props, emit }) {
  const rows = toList(props.rows).map((row) => (typeof row === 'string' ? { type: 'input', label: row } : row || {}))
  const allowCancel = props.allowCancel !== false
  const size = SIZES.indexOf(props.size) === -1 ? 'xs' : props.size

  const [values, setValues] = useState(() => rows.map(initial))
  const [errors, setErrors] = useState({})

  // Against the double click: exactly one answer goes to Lua.
  const sent = useRef(false)
  const win = useRef(null)

  useEffect(() => {
    const node = win.current && win.current.querySelector('[data-field]:not([disabled])')
    if (node) node.focus()
  }, [])

  function change(index, value) {
    setValues((previous) => {
      const next = previous.slice()
      next[index] = value
      return next
    })

    if (errors[index]) {
      setErrors((previous) => {
        const next = { ...previous }
        delete next[index]
        return next
      })
    }
  }

  function submit(event) {
    if (event) event.preventDefault()
    if (sent.current) return

    const found = {}
    rows.forEach((row, index) => {
      if (row.disabled) return
      const message = check(row, values[index])
      if (message) found[index] = message
    })

    const wrong = Object.keys(found)
    if (wrong.length > 0) {
      setErrors(found)
      const node = win.current && win.current.querySelector(`[data-field="${wrong[0]}"]`)
      if (node) node.focus()
      return
    }

    sent.current = true
    emit('submit', rows.map((row, index) => output(row, values[index])))
  }

  function cancel() {
    if (!allowCancel || sent.current) return
    sent.current = true
    emit('cancel')
  }

  useKeydown((event) => {
    if (event.key === 'Escape') {
      // An open selection list has already used up the key.
      if (!event.defaultPrevented) cancel()
    } else {
      trapTab(event, win.current)
    }
  })

  return (
    <div className="sf-modal">
      <form
        className={`sf-win sf-win--${size} sf-pop`}
        ref={win}
        role="dialog"
        aria-modal="true"
        aria-label={String(props.heading || '')}
        noValidate
        onSubmit={submit}
      >
        <WindowHead title={String(props.heading || '')} onClose={allowCancel ? cancel : null} />

        <div className="sf-body">
          {rows.map((row, index) => {
            const checkbox = row.type === 'checkbox'
            const slider = row.type === 'slider'

            return (
              // The index as key is right here: the rows come finished from
              // Lua, and the answer is ordered by position.
              // eslint-disable-next-line react/no-array-index-key
              <div key={index} className="sf-field">
                {checkbox ? null : (
                  <div className="sf-field__head">
                    <label className="sf-label" htmlFor={`sf-field-${index}`}>
                      {row.label}
                      {row.required ? <span className="sf-label__req" aria-hidden="true"> *</span> : null}
                    </label>
                    {slider ? <span className="te-num sf-slider__value">{number(values[index])}</span> : null}
                  </div>
                )}

                <Field
                  row={row}
                  index={index}
                  value={values[index]}
                  error={errors[index]}
                  onChange={(value) => change(index, value)}
                />

                {row.description ? <span className="sf-hint">{row.description}</span> : null}
                {errors[index] ? <span className="sf-error" role="alert">{errors[index]}</span> : null}
              </div>
            )
          })}
        </div>

        <div className="sf-actions">
          {allowCancel ? (
            <button type="button" className="te-btn te-btn--ghost" onClick={cancel}>
              <span>{t('surfaces.cancel')}</span>
            </button>
          ) : null}
          <button type="submit" className="te-btn te-btn--primary">
            <span>{t('surfaces.confirm')}</span>
          </button>
        </div>
      </form>
    </div>
  )
}
