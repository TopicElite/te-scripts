import { useSyncExternalStore } from 'react'

/**
 * Small store outside of React.
 *
 * Subscriptions are per key: when `thirst` changes, only the listeners of
 * `thirst` run. That is the whole reason the HUD uses no React context and
 * no useState in App - a thirst value must not render the speedometer again.
 */

// Lua sends objects (voice, veh, mech ...) completely new on every change.
// Objects with the same content should still not trigger a rerender.
function same(a, b) {
  if (Object.is(a, b)) return true
  if (a && b && typeof a === 'object' && typeof b === 'object') {
    try {
      return JSON.stringify(a) === JSON.stringify(b)
    } catch (e) {
      return false
    }
  }
  return false
}

export function createStore(initial) {
  let state = initial
  const byKey = new Map()
  const all = new Set()

  function emit(key) {
    const set = byKey.get(key)
    if (set) set.forEach((fn) => fn())
  }

  return {
    get: () => state,
    getKey: (key) => state[key],

    set(partial) {
      let next = state
      const changed = []
      for (const key in partial) {
        if (same(state[key], partial[key])) continue
        if (next === state) next = { ...state }
        next[key] = partial[key]
        changed.push(key)
      }
      if (!changed.length) return
      state = next
      changed.forEach(emit)
      all.forEach((fn) => fn())
    },

    // Replaces the whole state (layout). There are no per-key listeners
    // there, so only the general ones.
    replace(next) {
      if (next === state) return
      state = next
      all.forEach((fn) => fn())
    },

    emit,

    subscribeKey(key, fn) {
      let set = byKey.get(key)
      if (!set) byKey.set(key, (set = new Set()))
      set.add(fn)
      return () => set.delete(fn)
    },

    subscribe(fn) {
      all.add(fn)
      return () => all.delete(fn)
    },
  }
}

/** Hook on a slice of a store. For the same state the selector must return
 *  the same reference or the same primitive value. */
export function useStore(store, selector) {
  return useSyncExternalStore(store.subscribe, () => selector(store.get()))
}
