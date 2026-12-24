import { useCallback, useEffect, useRef } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'

// The view buttons sit in the panel (StageControls), not here: the
// stage is the game scene, and everything clickable belongs in the interface.
export default function Stage() {
  const dragging = useRef(false)
  const last = useRef({ x: 0, y: 0 })
  const queued = useRef({ x: 0, y: 0 })
  const timer = useRef(null)

  // One callback per mouse event would be a few hundred per drag. The deltas
  // are summed up and sent on a frame-ish interval instead.
  const flush = useCallback(() => {
    const { x, y } = queued.current
    queued.current = { x: 0, y: 0 }
    timer.current = null

    if (x || y) fetchNui('orbitTurn', { x, y })
  }, [])

  const push = useCallback((dx, dy) => {
    queued.current.x += dx
    queued.current.y += dy

    if (!timer.current) timer.current = setTimeout(flush, 30)
  }, [flush])

  useEffect(() => {
    function onMove(event) {
      if (!dragging.current) return

      push(event.clientX - last.current.x, event.clientY - last.current.y)
      last.current = { x: event.clientX, y: event.clientY }
    }

    function onUp() {
      dragging.current = false
    }

    window.addEventListener('mousemove', onMove)
    window.addEventListener('mouseup', onUp)
    return () => {
      window.removeEventListener('mousemove', onMove)
      window.removeEventListener('mouseup', onUp)
      if (timer.current) clearTimeout(timer.current)
    }
  }, [push])

  return (
    <div
      className="mech-stage"
      onMouseDown={(event) => {
        dragging.current = true
        last.current = { x: event.clientX, y: event.clientY }
      }}
      onWheel={(event) => {
        fetchNui('orbitZoom', { steps: event.deltaY > 0 ? 1 : -1 })
      }}
    >
      <div className="te-hint mech-stage__hint">{t('catalog.look_hint')}</div>
    </div>
  )
}
