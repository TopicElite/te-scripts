import { createStore, useStore } from './createStore'

/**
 * The player's layout. The store is deliberately dumb: structure, presets and
 * migration live in hud/layoutModel.js, so displays can read the store
 * without importing the registry (and with it themselves).
 *
 * Changes are immutable (a new object per change) - only then do the
 * selectors return stable references.
 */
export const layoutStore = createStore({ v: 0, preset: '', g: {}, w: {} })

export function useLayout(selector) {
  return useStore(layoutStore, selector)
}

/** One value from the general settings. */
export function useG(key) {
  return useStore(layoutStore, (l) => l.g[key])
}
