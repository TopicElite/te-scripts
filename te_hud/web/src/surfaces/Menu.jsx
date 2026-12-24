import { useEffect, useRef, useState } from 'react'
import { Bar, Glyph, ItemIcon, WindowHead, hasIcon, useKeydown } from './parts'
import { toList } from './rich'

/**
 * List menu (lib.registerMenu / lib.showMenu).
 *
 * Pure keyboard menu without a mouse cursor, the game keeps running behind:
 *   Arrow up/down       change entry (wraps around at the end)
 *   Arrow left/right    change the value of an entry with 'values'
 *   Enter               confirm, on a checkbox: toggle
 *   Space               toggle checkbox
 *   ESC / Backspace     close, if 'canClose' allows it
 *
 * The messages to Lua follow ox_lib down to its quirks, because scripts rely
 * on them: 'select' also comes right after opening, all three change messages
 * are debounced by 100 ms, and Enter on a checkbox only toggles and does not
 * confirm.
 */
const DEBOUNCE = 100

function hasValues(item) {
  return Boolean(item) && toList(item.values).length > 0
}

function hasCheck(item) {
  return Boolean(item) && item.checked !== undefined && item.checked !== null
}

function clamp(index, length) {
  if (length <= 0) return 0
  return Math.max(0, Math.min(length - 1, Math.floor(Number(index) || 0)))
}

function valueLabel(value) {
  if (value !== null && typeof value === 'object') return String(value.label === undefined ? '' : value.label)
  return String(value)
}

export default function Menu({ props, emit }) {
  const items = toList(props.items)
  const canClose = props.canClose !== false

  const [selected, setSelected] = useState(() => clamp(props.startIndex, items.length))
  // 'defaultIndex' is 1-based, as it is written in the script.
  const [scroll, setScroll] = useState(() => items.map((item) => (
    hasValues(item) ? clamp((Number(item.defaultIndex) || 1) - 1, toList(item.values).length) : 0
  )))
  const [checked, setChecked] = useState(() => items.map((item) => item.checked === true))

  // Until the first key the state counts as "as opened": neither 'scroll' nor
  // 'check' is reported then.
  const untouched = useRef(true)
  const list = useRef(null)

  const item = items[selected]

  useEffect(() => {
    const node = list.current && list.current.querySelector(`[data-index="${selected}"]`)
    if (node) node.scrollIntoView({ block: 'nearest' })
    if (!item) return undefined

    const timer = setTimeout(() => {
      emit('select', {
        index: selected,
        scroll: hasValues(item) ? scroll[selected] : undefined,
        checked: hasCheck(item) ? checked[selected] : undefined,
      })
    }, DEBOUNCE)

    return () => clearTimeout(timer)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selected])

  useEffect(() => {
    if (untouched.current || !hasValues(item)) return undefined

    const timer = setTimeout(() => {
      emit('scroll', { index: selected, scroll: scroll[selected] })
    }, DEBOUNCE)

    return () => clearTimeout(timer)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [scroll])

  useEffect(() => {
    if (untouched.current || !hasCheck(item)) return undefined

    const timer = setTimeout(() => {
      emit('check', { index: selected, checked: checked[selected] })
    }, DEBOUNCE)

    return () => clearTimeout(timer)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [checked])

  function step(delta) {
    setSelected((index) => (index + delta + items.length) % items.length)
  }

  function side(delta) {
    if (!hasValues(item)) return
    const count = toList(item.values).length

    setScroll((previous) => {
      const next = previous.slice()
      next[selected] = (previous[selected] + delta + count) % count
      return next
    })
  }

  function toggle() {
    setChecked((previous) => {
      const next = previous.slice()
      next[selected] = !previous[selected]
      return next
    })
  }

  useKeydown((event) => {
    if (items.length === 0) return

    const code = event.code

    if (code === 'Escape' || code === 'Backspace') {
      event.preventDefault()
      if (canClose) emit('close', code)
      return
    }

    const handled = ['ArrowDown', 'ArrowUp', 'ArrowLeft', 'ArrowRight', 'Enter', 'NumpadEnter', 'Space']
    if (handled.indexOf(code) === -1) return

    event.preventDefault()
    untouched.current = false

    if (code === 'ArrowDown') step(1)
    else if (code === 'ArrowUp') step(-1)
    else if (code === 'ArrowRight') side(1)
    else if (code === 'ArrowLeft') side(-1)
    else if (code === 'Space') {
      if (hasCheck(item) && !hasValues(item)) toggle()
    } else if (!event.repeat && item) {
      if (hasCheck(item) && !hasValues(item)) {
        toggle()
      } else {
        emit('confirm', {
          index: selected,
          scroll: hasValues(item) ? scroll[selected] : undefined,
          checked: hasCheck(item) ? checked[selected] : undefined,
        })
      }
    }
  })

  // The description stands in a fixed footer: a box next to the row (as in
  // ox_lib) would lie over the game scene and jump along.
  const describes = items.some((entry) => (
    entry.description || toList(entry.values).some((value) => value && typeof value === 'object' && value.description)
  ))

  // If one entry has an icon, all get the space for it.
  const iconColumn = items.some((entry) => hasIcon(entry.icon))

  let description = null
  if (item) {
    const value = hasValues(item) ? toList(item.values)[scroll[selected]] : null
    description = (value && typeof value === 'object' && value.description) || item.description || null
  }

  const position = ['top-left', 'top-right', 'bottom-left', 'bottom-right'].indexOf(props.position) === -1
    ? 'top-left'
    : props.position

  return (
    <div className="sf-menu" data-position={position}>
      <div className="sf-win" role="listbox" aria-label={String(props.title || '')}>
        <WindowHead
          title={String(props.title || '')}
          onClose={canClose ? () => emit('close', 'Escape') : null}
        />

        <ul className="sf-list" ref={list}>
          {items.map((entry, index) => {
            const values = toList(entry.values)
            const withValues = values.length > 0
            const withCheck = hasCheck(entry) && !withValues

            return (
              // The index as key is right here: the list comes finished from
              // Lua, and Lua only reports positions back.
              // eslint-disable-next-line react/no-array-index-key
              <li key={index}>
                <div
                  className={`sf-row sf-row--static ${index === selected ? 'is-active' : ''}`}
                  data-index={index}
                  role="option"
                  aria-selected={index === selected}
                >
                  {iconColumn ? (
                    <span className="sf-row__icon"><ItemIcon icon={entry.icon} /></span>
                  ) : null}
                  <span className="sf-row__main">
                    <span className="sf-row__title">{String(entry.label === undefined ? '' : entry.label)}</span>
                    {entry.progress !== undefined && entry.progress !== null ? (
                      <Bar value={entry.progress} />
                    ) : null}
                  </span>

                  {withValues ? (
                    <span className="sf-row__values">
                      <Glyph name="left" className="sf-row__step" />
                      <span className="sf-row__value">{valueLabel(values[scroll[index]])}</span>
                      <Glyph name="right" className="sf-row__step" />
                      <span className="sf-row__count te-num">{scroll[index] + 1}/{values.length}</span>
                    </span>
                  ) : null}

                  {withCheck ? (
                    <span className={`sf-check ${checked[index] ? 'is-on' : ''}`} role="checkbox" aria-checked={checked[index]}>
                      {checked[index] ? <Glyph name="check" /> : null}
                    </span>
                  ) : null}
                </div>
              </li>
            )
          })}
        </ul>

        {describes ? (
          <p className="sf-foot" aria-live="polite">{description}</p>
        ) : null}
      </div>
    </div>
  )
}
