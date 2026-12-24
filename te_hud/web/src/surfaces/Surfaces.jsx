import { useEffect, useRef, useState } from 'react'
import { fetchNui, useNuiEvent } from '../hooks/useNui'
import Context from './Context'
import Menu from './Menu'
import Input from './Input'
import Alert from './Alert'
import Skill from './Skill'
import Radial from './Radial'
import { mountPreview } from './preview'
import './surfaces.css'

/**
 * The surfaces te_hud draws instead of ox_lib (NUI contract, web/NUI-CONTRACT.md,
 * section 6).
 *
 * A message opens and closes, a callback answers. Lua is the only source of
 * what is open: after an answer a window does NOT hide itself, it waits for
 * `open = false` (or for the next content). So a window can never be closed
 * while Lua still holds the focus - and vice versa.
 *
 * What is not open is not rendered (no DOM, nothing to draw, no running loop).
 */
const KINDS = {
  context: Context,
  menu: Menu,
  input: Input,
  alert: Alert,
  skill: Skill,
  radial: Radial,
}

// Order in the DOM = stacking. The dialogs lie on top because they demand an
// answer.
const ORDER = ['menu', 'context', 'radial', 'skill', 'input', 'alert']

// ox_lib closes the radial menu before every submenu and opens it again 100 ms
// later. Removed at once, the ring would flash at every step. So it stays for
// this time (faded out and without input); if the new content arrives in
// time, only the labels change.
const RADIAL_GRACE = 160

function copyToClipboard(value) {
  const previous = document.activeElement
  const node = document.createElement('textarea')

  node.value = value === undefined || value === null ? '' : String(value)
  node.setAttribute('readonly', '')
  node.className = 'sf-clipboard'
  document.body.appendChild(node)
  node.select()

  try {
    document.execCommand('copy')
  } catch (error) {
    // Without a clipboard nothing breaks, the text is just missing.
  }

  node.remove()
  if (previous && previous.focus) previous.focus()
}

export default function Surfaces() {
  const [open, setOpen] = useState({})
  const timers = useRef({})

  function remove(name) {
    setOpen((previous) => {
      if (!previous[name]) return previous
      const next = { ...previous }
      delete next[name]
      return next
    })
  }

  useNuiEvent('surface', (message) => {
    const name = message.name

    if (name === 'clipboard') {
      if (message.open) copyToClipboard(message.props && message.props.value)
      return
    }

    if (!KINDS[name]) return

    clearTimeout(timers.current[name])

    if (message.open) {
      setOpen((previous) => ({
        ...previous,
        [name]: { id: message.id, props: message.props || {}, leaving: false },
      }))
      return
    }

    if (name === 'radial') {
      setOpen((previous) => (
        previous[name] ? { ...previous, [name]: { ...previous[name], leaving: true } } : previous
      ))
      timers.current[name] = setTimeout(() => remove(name), RADIAL_GRACE)
      return
    }

    remove(name)
  })

  useEffect(() => {
    const pending = timers.current
    mountPreview()

    return () => {
      Object.keys(pending).forEach((name) => clearTimeout(pending[name]))
    }
  }, [])

  const names = ORDER.filter((name) => open[name])
  if (names.length === 0) return null

  return (
    <div className="sf-root">
      {names.map((name) => {
        const Kind = KINDS[name]
        const entry = open[name]

        // New id = new content = fresh state (selection, inputs). Only the ring
        // stays and changes inside, see RADIAL_GRACE.
        return (
          <Kind
            key={name === 'radial' ? name : `${name}-${entry.id}`}
            id={entry.id}
            props={entry.props}
            leaving={entry.leaving}
            emit={(event, value) => fetchNui('surface', { name, id: entry.id, event, value })}
          />
        )
      })}
    </div>
  )
}
