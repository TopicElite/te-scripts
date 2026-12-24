import { useSyncExternalStore } from 'react'
import { createStore } from './createStore'
import { SAMPLE, SAMPLE_DRIVE } from '../hud/sample'
import { setDriveOverride } from '../hud/drive'
import { layoutStore } from './layout'

/**
 * The state of the HUD: everything Lua sends via `state`, plus the message
 * stacks and the switches of the interface itself (edit, sel).
 *
 * `visible` starts as false: until Lua has sent the first state, the HUD
 * renders nothing.
 */
export const hud = createStore({
  visible: false,
  cinema: false,
  health: 100,
  armor: 0,
  hunger: 100,
  thirst: 100,
  drunk: 0,
  high: 0,
  stress: 0,
  stamina: 100,
  underwater: false,
  down: false,
  id: 0,
  job: { label: '', grade: '' },
  cash: 0,
  bank: 0,
  black: 0,
  compass: { dir: 'N', deg: 0 },
  street: '',
  area: '',
  postal: false,
  voice: { plugin: 'IN_INGAME_CHANNEL', range: 2, ranges: 3, meters: 0, talking: false, muted: false, radio: false, radioTalking: false, megaphone: false },
  weapon: false,
  veh: false,
  mech: false,
  ext: {},

  // Interface
  notify: [],
  announce: [],
  ad: null,
  textui: false,
  progress: false,
  timer: false,
  aim: false,
  fade: false,
  edit: false,
  sel: null,
  // Server presets: false = no admin rights, otherwise { store: 'channel' | 'file' }; answer to the last action.
  presetAdmin: false,
  presetResult: null,
  // Bumped when the server presets change, so the editor lists them again.
  presetsRev: 0,
  config: { currency: '', locale: 'en', serverName: '', speedUnit: 'kmh', discord: '', teamspeak: '', logo: '', fadeLogo: '', disabled: [] },
})

// In edit mode the sample data lies over the real state.
let sample = null

function read(key) {
  return sample && key in sample ? sample[key] : hud.getKey(key)
}

/** One key of the state. Renders again only when exactly this key changes. */
export function useHud(key) {
  return useSyncExternalStore(
    (fn) => hud.subscribeKey(key, fn),
    () => read(key),
  )
}

/** Part of a key's value, e.g. only `compass.dir`. The selector must return
 *  a primitive value or a stable reference. */
export function useHudSel(key, selector) {
  return useSyncExternalStore(
    (fn) => hud.subscribeKey(key, fn),
    () => selector(read(key)),
  )
}

export function setEdit(open) {
  open = !!open
  if (hud.getKey('edit') === open) return
  sample = open ? SAMPLE : null
  setDriveOverride(open ? SAMPLE_DRIVE : null)
  hud.set({ edit: open, sel: null })
  // The overlaid keys have not changed in the store, but their listeners
  // must read again anyway.
  for (const key in SAMPLE) hud.emit(key)
}

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------
const MAX_NOTES = 5
const MAX_ANNOUNCE = 3
let seq = 0

export function pushNotify(d) {
  const list = hud.getKey('notify')
  const hasId = d.id !== undefined && d.id !== null && d.id !== false
  const key = hasId ? 'id:' + d.id : 'n' + ++seq
  const item = {
    key,
    rev: ++seq, // new rev = the countdown starts over
    kind: d.kind || d.type || 'info',
    title: d.title || '',
    text: d.text || '',
    duration: d.duration > 0 ? d.duration : 5000,
    leaving: false,
  }
  // A known id replaces the existing notification in its place.
  const at = list.findIndex((n) => n.key === key)
  if (at >= 0) {
    const next = list.slice()
    next[at] = item
    hud.set({ notify: next })
    return
  }
  hud.set({ notify: [item, ...list].slice(0, MAX_NOTES) })
}

/** Start the exit; removal happens after the fade (dropNotify). */
export function leaveNotify(key) {
  const list = hud.getKey('notify')
  if (!list.some((n) => n.key === key && !n.leaving)) return
  hud.set({ notify: list.map((n) => (n.key === key ? { ...n, leaving: true } : n)) })
}

export function dropNotify(key) {
  hud.set({ notify: hud.getKey('notify').filter((n) => n.key !== key) })
}

export function pushAnnounce(d) {
  const item = {
    key: 'a' + ++seq,
    title: d.title || '',
    text: d.text || '',
    duration: d.duration > 0 ? d.duration : 8000,
    leaving: false,
  }
  hud.set({ announce: [item, ...hud.getKey('announce')].slice(0, MAX_ANNOUNCE) })
}

export function leaveAnnounce(key) {
  hud.set({ announce: hud.getKey('announce').map((n) => (n.key === key ? { ...n, leaving: true } : n)) })
}

export function dropAnnounce(key) {
  hud.set({ announce: hud.getKey('announce').filter((n) => n.key !== key) })
}

// ---------------------------------------------------------------------------
// Adverts (Life Invader): only one at a time, the next ones wait in the
// queue. The time runs here and not in the display - even with the HUD
// hidden the queue moves on instead of piling up.
// How long an advert stays is chosen by every player (layout.g.adDur).
// ---------------------------------------------------------------------------
const MAX_ADS = 5
const AD_LEAVE_MS = 160
const adQueue = []

function adMs() {
  const sec = layoutStore.get().g.adDur
  return (Number.isFinite(sec) && sec > 0 ? sec : 20) * 1000
}

function nextAd() {
  const item = adQueue.shift()
  hud.set({ ad: item || null })
  if (!item) return
  setTimeout(() => {
    hud.set({ ad: { ...item, leaving: true } })
    setTimeout(nextAd, AD_LEAVE_MS)
  }, adMs())
}

export function pushAd(d) {
  if (adQueue.length >= MAX_ADS) return
  adQueue.push({
    key: 'w' + ++seq,
    from: d.from || '',
    title: d.title || '',
    text: d.text || '',
    logo: d.logo || '',
    bg: d.bg || '',
    titleColor: d.titleColor || '',
    labelColor: d.labelColor || '',
    round: !!d.round,
    leaving: false,
  })
  if (!hud.getKey('ad')) nextAd()
}
