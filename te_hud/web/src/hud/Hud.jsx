import { useMemo } from 'react'
import { REGISTRY, extDef } from './registry'
import { Cinema } from './widgets/Misc'
import { useViewport } from './viewport'
import { useHud, useHudSel } from '../store/hud'
import { isDisabled } from './disabled'
import { useG, useLayout } from '../store/layout'
import { fontVars } from './fonts'

/**
 * One display. Hidden means: not rendered - no DOM, no subscriptions, no
 * timers ("hidden does not mean off").
 */
function Slot({ def }) {
  const hidden = useLayout((l) => !!(l.w[def.id] && l.w[def.id].hidden))
  // Switched off in the config: for the player the display does not exist.
  const off = useHudSel('config', (c) => isDisabled(def.module, c.disabled))
  if (off) return null
  // Required displays (registry.js, 'required') ignore 'hidden'.
  if (hidden && !def.required) return null
  const Component = def.component
  return <Component def={def} />
}

/** Displays of other resources: appear as soon as they are registered. */
function ExtSlots() {
  const ext = useHud('ext')
  const defs = useMemo(() => {
    if (!ext || typeof ext !== 'object') return []
    return Object.keys(ext)
      .sort()
      .map((id, index) => extDef(id, index, ext[id]))
  }, [ext])
  return defs.map((def) => <Slot key={def.id} def={def} />)
}

// Displays that also live while the HUD is hidden (registry.js, 'always').
const ALWAYS = REGISTRY.filter((def) => def.always)

function Stage({ only }) {
  const vp = useViewport()
  const edit = useHud('edit')
  const shape = useG('shape')
  const bg = useG('bg')
  const grid = useG('grid')
  const gridSize = useG('gridSize')
  const font = useG('font')

  return (
    <div className="hud-root">
      <div
        className={'hud-stage' + (edit ? ' is-edit' : '')}
        data-shape={shape}
        style={{ width: vp.w + 'px', transform: 'scale(' + vp.zoom + ')', '--hud-a': bg / 100, ...fontVars(font) }}
      >
        {edit && !only && (
          <div className={'hud-grid' + (grid ? ' is-on' : '')} style={{ '--g': gridSize + 'px' }}>
            <i className="hud-grid__v" />
            <i className="hud-grid__h" />
          </div>
        )}
        {(only ? ALWAYS : REGISTRY).map((def) => (
          <Slot key={def.id} def={def} />
        ))}
        {!only && <ExtSlots />}
      </div>
    </div>
  )
}

/**
 * The HUD. While it is invisible (pause menu, HideHud, not loaded yet), only
 * the 'always' displays exist (the chat), which render nothing while idle. In
 * edit mode sample data lies over the state; there `visible` and `cinema`
 * are fixed.
 */
export default function Hud() {
  const visible = useHud('visible')
  const cinema = useHud('cinema')

  // One tree for every case, so the chat (an 'always' display) is not mounted
  // anew - and loses what the player is typing - when the HUD hides.
  return (
    <>
      {cinema && <Cinema />}
      <Stage only={cinema || !visible} />
    </>
  )
}
