import { useSyncExternalStore } from 'react'

/**
 * The HUD stage is always 1000 units high and as wide as the aspect ratio
 * makes it (16:9 = 1778, 21:9 = 2333). It is scaled by screen height / 1000:
 * 1080p = 1.08x, 4K = 2.16x.
 *
 * A position "24 units from the right edge" therefore sits at the same spot
 * relative to the corner on every screen.
 *
 * WHY 1000 AND NOT 720: the preview runs in a 1280x720 box, and with 720 the
 * HUD would come out one and a half times as large on 1080p as drawn there -
 * far too large in game. With 1000, one unit on 1080p is almost exactly one
 * pixel of the preview.
 */
export const STAGE_H = 1000

let snap = measure()
const listeners = new Set()

function measure() {
  const h = window.innerHeight || 1080
  const w = window.innerWidth || 1920
  const zoom = h / STAGE_H
  return { zoom, w: w / zoom, h: STAGE_H }
}

window.addEventListener('resize', () => {
  const next = measure()
  if (next.zoom === snap.zoom && next.w === snap.w) return
  snap = next
  listeners.forEach((fn) => fn())
})

function subscribe(fn) {
  listeners.add(fn)
  return () => listeners.delete(fn)
}

export function getViewport() {
  return snap
}

export function useViewport() {
  return useSyncExternalStore(subscribe, getViewport)
}
