import { useEffect, useRef, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { useEscape } from '../../hooks/useEscape'
import { Modal } from '../../components/ui'

/**
 * The workshop's confirmations (client/ui/dialog.lua). Used by: the estimate
 * at the customer, the priced roadside repair, rolling back the mileage and
 * the warning before scrapping.
 *
 * All texts come translated from Lua. Not a single sentence is here - the
 * language files are locales/<language>.lua.
 *
 * There is ALWAYS an answer: ESC and a click beside it report back too (with
 * 'confirmed: false'). Lua waits for that message, and without it the flow
 * there would stall with the mouse cursor on screen.
 */
export default function DialogPanel({ spec, onDone }) {
  const numeric = spec.kind === 'number'
  const field = spec.field ?? {}

  const [value, setValue] = useState(field.default ?? 0)
  // Against the double click: the main button sends exactly once. Without it
  // Lua would get a second answer nobody waits for any more.
  const sent = useRef(false)
  const input = useRef(null)

  useEffect(() => {
    if (numeric && input.current) input.current.focus()
  }, [numeric])

  function answer(confirmed) {
    if (sent.current) return
    sent.current = true

    fetchNui('dialogAnswer', {
      confirmed,
      value: numeric ? Number(value) : undefined,
    })
    onDone()
  }

  useEscape(() => answer(false))

  // The number has to fit the allowed range. A locked button says that better
  // than an error message after the click.
  const min = Number.isFinite(field.min) ? field.min : null
  const max = Number.isFinite(field.max) ? field.max : null
  const number = Number(value)
  const valid = !numeric || (
    Number.isFinite(number)
    && (min === null || number >= min)
    && (max === null || number <= max)
  )

  return (
    <Modal
      title={spec.title}
      desc={spec.text || undefined}
      onClose={() => answer(false)}
      actions={(
        <>
          {spec.cancel ? (
            <button className="te-btn te-btn--ghost" onClick={() => answer(false)}>
              <span>{spec.cancel}</span>
            </button>
          ) : null}
          <button
            className={`te-btn ${spec.danger ? 'te-btn--danger' : 'te-btn--primary'}`}
            disabled={!valid}
            onClick={() => answer(true)}
          >
            <span>{spec.confirm}</span>
          </button>
        </>
      )}
    >
      {Array.isArray(spec.lines) && spec.lines.length > 0 ? (
        <div className="mech-dialog__lines">
          {spec.lines.map((line, index) => (
            // The index as key is right here: the list comes finished from
            // Lua, is never reordered and only lives while the dialog is
            // open.
            // eslint-disable-next-line react/no-array-index-key
            <p key={index} className="mech-dialog__line">{line}</p>
          ))}
        </div>
      ) : null}

      {/* The bare <input> sits in a '.te-field' - the way the rest of the
          resource does it (DiscountPanel). Without the holder the browser
          would bring its own border, height and focus ring, and those belong
          to no design system. */}
      {numeric ? (
        <label className="mech-dialog__field">
          <span className="te-label">{field.label}</span>
          <div className={`te-field te-field--num ${valid ? '' : 'te-field--invalid'}`}>
            <input
              ref={input}
              type="number"
              value={value}
              min={min ?? undefined}
              max={max ?? undefined}
              onChange={(event) => setValue(event.target.value)}
              onKeyDown={(event) => {
                if (event.key === 'Enter' && valid) answer(true)
              }}
            />
          </div>
          {field.hint ? <span className="te-meta">{field.hint}</span> : null}
        </label>
      ) : null}
    </Modal>
  )
}
