import { useCallback, useEffect, useRef, useState } from 'react'
import { useNuiEvent } from '../../hooks/useNui'
import { Icon } from '../../components/Icon'

/**
 * The workshop's notifications (client/core/notify.lua).
 *
 * The text is still translated in Lua - only WHAT is shown arrives here, not
 * which key is behind it. That is intended: the game texts live in
 * locales/<language>.lua, and a second set of the same texts in the web would
 * be a source that drifts apart.
 *
 * Takes NO focus. A notification does not interrupt, it reports - whoever
 * learns while driving that his order is done should not have the mouse on
 * screen. So the whole thing stands next to the panels and not in one of
 * their branches (App.jsx).
 */

// How long a message stays. An error needs longer than a confirmation:
// "done" is read in passing, "that did not work, because ..." is not.
const LIFETIME = {
  success: 4500,
  inform: 5000,
  warning: 6500,
  error: 7500,
}

// The system set has no warning and error glyph of its own - both are
// 'alert', told apart by the variant class of the tile. 'wrench' for the
// neutral case: it is the workshop reporting.
const ICON = {
  success: 'success',
  inform: 'wrench',
  warning: 'alert',
  error: 'alert',
}

const VARIANT = {
  warning: 'te-toast--warn',
  error: 'te-toast--error',
}

// Nobody reads more than four tiles stacked, and the lowest would already be
// gone when it appears. The oldest gives way.
const MAX_STACK = 4

function Toast({ kind, title, text, onDone }) {
  // Two paints, not one: a tile that hangs in its place right away has
  // nothing to animate - it would be there before it is drawn.
  const [shown, setShown] = useState(false)

  useEffect(() => {
    const frame = requestAnimationFrame(() => requestAnimationFrame(() => setShown(true)))
    return () => cancelAnimationFrame(frame)
  }, [])

  useEffect(() => {
    const timer = setTimeout(onDone, LIFETIME[kind] ?? LIFETIME.inform)
    return () => clearTimeout(timer)
  }, [kind, onDone])

  return (
    <div className={`te-toast te-enter ${shown ? 'te-enter--in' : ''} ${VARIANT[kind] ?? ''}`}>
      <span className="te-toast__icon">
        <Icon name={ICON[kind] ?? ICON.inform} />
      </span>
      <div>
        <div className="te-toast__title">{title}</div>
        {text ? <div className="te-toast__text">{text}</div> : null}
      </div>
    </div>
  )
}

export default function Toasts() {
  const [list, setList] = useState([])
  // A number of its own per tile. The text is no good as a key: the same
  // message twice in a row is perfectly normal (two parts missing in
  // storage), and React would swallow the second.
  const next = useRef(0)

  const push = useCallback((data) => {
    if (!data || typeof data.title !== 'string') return

    next.current += 1
    const entry = {
      id: next.current,
      kind: data.kind ?? 'inform',
      title: data.title,
      text: data.text || null,
    }

    setList((prev) => [...prev, entry].slice(-MAX_STACK))
  }, [])

  useNuiEvent('notify', push)

  const drop = useCallback((id) => {
    setList((prev) => prev.filter((entry) => entry.id !== id))
  }, [])

  if (list.length === 0) return null

  return (
    <div className="te-toasts mech-toasts">
      {list.map((entry) => (
        <Toast
          key={entry.id}
          kind={entry.kind}
          title={entry.title}
          text={entry.text}
          onDone={() => drop(entry.id)}
        />
      ))}
    </div>
  )
}
