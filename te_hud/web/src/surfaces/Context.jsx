import { useEffect, useRef, useState } from 'react'
import { Bar, Glyph, ItemIcon, WindowHead, hasIcon, trapTab, useKeydown } from './parts'
import { inline, toList } from './rich'
import { t } from '../i18n'

/**
 * Context menu (lib.registerContext / lib.showContext).
 *
 * A list with mouse AND keyboard: arrows move, Enter picks, ESC closes,
 * Backspace goes to the parent menu. The extra details of an entry
 * ('metadata', 'image') stand in a card next to the window - in the row itself
 * they would stretch a vehicle list to three times its height.
 *
 * What a click does is up to ox_lib. Only the key of the entry goes back from
 * here.
 */
function usable(option) {
  return Boolean(option) && !option.disabled && !option.readOnly
}

function firstUsable(options) {
  const index = options.findIndex(usable)
  return index === -1 ? 0 : index
}

// 'metadata' comes in three forms: text, list (texts or { label, value,
// progress }) or named values.
function metadataRows(metadata) {
  if (metadata === undefined || metadata === null || metadata === false) return []
  if (typeof metadata !== 'object') return [{ value: String(metadata) }]

  if (Array.isArray(metadata)) {
    return metadata.map((entry) => {
      if (entry === null || typeof entry !== 'object') return { value: String(entry) }
      return { label: entry.label, value: entry.value, progress: entry.progress }
    })
  }

  return Object.keys(metadata).map((key) => ({ label: key, value: metadata[key] }))
}

function show(value) {
  if (value === undefined || value === null) return ''
  if (typeof value === 'boolean') return value ? t('surfaces.yes') : t('surfaces.no')
  return String(value)
}

export default function Context({ props, emit }) {
  const options = toList(props.options)
  const canClose = props.canClose !== false
  const hasParent = Boolean(props.menu)

  const [active, setActive] = useState(() => firstUsable(options))
  const win = useRef(null)

  function focusRow(index) {
    const node = win.current && win.current.querySelector(`[data-index="${index}"]`)
    if (node) node.focus()
  }

  // The keyboard should work at once, without the mouse touching the window first.
  useEffect(() => {
    focusRow(firstUsable(options))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  function move(step) {
    if (!options.some(usable)) return

    let index = active
    for (let tries = 0; tries < options.length; tries += 1) {
      index = (index + step + options.length) % options.length
      if (usable(options[index])) break
    }

    setActive(index)
    focusRow(index)
  }

  useKeydown((event) => {
    if (event.key === 'Escape') {
      if (canClose) {
        event.preventDefault()
        emit('close')
      }
    } else if (event.key === 'ArrowDown') {
      event.preventDefault()
      move(1)
    } else if (event.key === 'ArrowUp') {
      event.preventDefault()
      move(-1)
    } else if (event.key === 'Backspace' && hasParent) {
      event.preventDefault()
      emit('back')
    } else {
      trapTab(event, win.current)
    }
  })

  // If one entry has an icon, all get the space for it: otherwise the titles
  // stand on two different edges.
  const iconColumn = options.some((option) => hasIcon(option.icon))

  const current = options[active]
  const details = current ? metadataRows(current.metadata) : []
  const image = current && typeof current.image === 'string' ? current.image : null

  return (
    <div className="sf-context">
      {details.length > 0 || image ? (
        <aside className="sf-detail" aria-live="polite">
          {image ? <img className="sf-detail__image" src={image} alt="" /> : null}
          {details.length > 0 ? (
            <dl className="sf-detail__list">
              {details.map((row, index) => (
                // The index as key is right here: the details come finished
                // from Lua and are never reordered.
                // eslint-disable-next-line react/no-array-index-key
                <div key={index} className="sf-detail__row">
                  {row.label !== undefined && row.label !== null ? <dt>{show(row.label)}</dt> : null}
                  <dd>{show(row.value)}</dd>
                  {row.progress !== undefined && row.progress !== null ? <Bar value={row.progress} /> : null}
                </div>
              ))}
            </dl>
          ) : null}
        </aside>
      ) : null}

      <div className="sf-win" ref={win} role="menu" aria-label={show(props.title)}>
        <WindowHead
          title={show(props.title)}
          onBack={hasParent ? () => emit('back') : null}
          onClose={canClose ? () => emit('close') : null}
        />

        <ul className="sf-list">
          {options.map((option, index) => {
            const enabled = usable(option)
            const classes = ['sf-row']
            if (index === active && enabled) classes.push('is-active')
            if (option.disabled) classes.push('is-disabled')
            if (option.readOnly) classes.push('is-readonly')

            return (
              <li key={String(option.key)}>
                {/* 'aria-disabled' instead of 'disabled': a disabled button
                    reports no mouse movement, but the card with the extra
                    details should also appear for disabled entries. */}
                <button
                  type="button"
                  role="menuitem"
                  className={classes.join(' ')}
                  data-index={index}
                  aria-disabled={!enabled}
                  tabIndex={enabled ? 0 : -1}
                  // The focus follows the pointer: so highlight and keyboard
                  // are always on the same row.
                  onMouseEnter={(event) => {
                    setActive(index)
                    if (enabled) event.currentTarget.focus({ preventScroll: true })
                  }}
                  onFocus={() => setActive(index)}
                  onClick={() => {
                    if (enabled) emit('select', option.key)
                  }}
                >
                  {iconColumn ? (
                    <span className="sf-row__icon"><ItemIcon icon={option.icon} /></span>
                  ) : null}
                  <span className="sf-row__main">
                    <span className="sf-row__title">{inline(option.title)}</span>
                    {option.description ? (
                      <span className="sf-row__desc">{inline(option.description)}</span>
                    ) : null}
                    {option.progress !== undefined && option.progress !== null ? (
                      <Bar value={option.progress} />
                    ) : null}
                  </span>
                  {option.arrow ? <Glyph name="right" className="sf-row__arrow" /> : null}
                </button>
              </li>
            )
          })}
        </ul>
      </div>
    </div>
  )
}
