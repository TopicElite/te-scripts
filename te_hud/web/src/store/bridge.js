import { hud, leaveNotify, pushAd, pushAnnounce, pushNotify, setEdit } from './hud'
import { pushDrive, resetDrive } from '../hud/drive'
import { saveLayout } from '../editor/persist'
import { markServerPreset, setAdsWanted, updateServerPresets } from '../hud/layoutModel'
import { handleChat } from '../chat/store'

/**
 * Messages from Lua (NUI contract, web/NUI-CONTRACT.md, sections 2 to 5).
 *
 * ONE listener for all actions of the HUD, outside of React. `veh` arrives
 * 15 times per second; with one useNuiEvent per action every one of these
 * messages would run through half a dozen comparisons in components. Here it
 * goes straight into drive.js and never touches React.
 *
 * `surface` belongs to the surfaces (src/surfaces) and is not touched
 * here.
 */
let seq = 0

/** Server presets and default (NUI contract, section 5a): with 'ready', and whenever an admin or the panel changes them. */
export function takePresets(msg) {
  if (!msg || typeof msg !== 'object') return
  updateServerPresets(msg.presets, msg.default)
  hud.set({
    presetsRev: hud.getKey('presetsRev') + 1,
    presetAdmin: msg.admin === true ? { store: msg.store === 'channel' ? 'channel' : 'file' } : false,
  })
}

// The keys Lua may write. Any other is dropped without a message (test/state.test.js compares both sides).
export const STATE_KEYS = {}
'visible cinema health armor hunger thirst drunk high stress stamina underwater down id job cash bank black compass street area postal voice weapon veh mech ext'
  .split(' ')
  .forEach((key) => {
    STATE_KEYS[key] = true
  })

const HANDLERS = {
  veh: pushDrive,

  // The chat keeps its own store (chat/store.js, NUI contract section 9).
  chat: handleChat,

  state(msg) {
    const data = msg.data
    if (!data || typeof data !== 'object') return
    if ('veh' in data && !data.veh) resetDrive()
    // Only keys from the contract. The interface's own keys (edit,
    // notify ...) live in the same store and must not be overwritten this
    // way.
    const next = {}
    for (const key in data) if (STATE_KEYS[key]) next[key] = data[key]
    hud.set(next)
  },

  notify: pushNotify,

  notifyRemove(msg) {
    leaveNotify('id:' + msg.id)
  },

  announce: pushAnnounce,

  ad: pushAd,

  adsPref(msg) {
    if (setAdsWanted(msg.on !== false) && !hud.getKey('edit')) saveLayout()
  },

  textui(msg) {
    hud.set({ textui: msg.show === false || !msg.text ? false : { text: msg.text, key: msg.key || '' } })
  },

  progress(msg) {
    if (msg.show === false) {
      hud.set({ progress: false })
      return
    }
    hud.set({
      progress: {
        rev: ++seq,
        label: msg.label || '',
        duration: msg.duration > 0 ? msg.duration : 1000,
        canCancel: !!msg.canCancel,
        cancelKey: msg.cancelKey,
        style: msg.style === 'circle' ? 'circle' : 'bar',
      },
    })
  },

  // Crosshair: only the change, Lua sends it without batching (modules/frame.lua).
  aim(msg) {
    hud.set({ aim: !!msg.on })
  },

  // Fade with logo (modules/fade.lua).
  fade(msg) {
    hud.set({ fade: !!msg.on })
  },

  // Several countdowns at once, one per id.
  // The order is the one in which they first arrived.
  timer(msg) {
    const id = msg.id == null ? 'default' : String(msg.id)
    const list = (hud.getKey('timer') || []).filter((t) => t.id !== id)
    if (msg.show === false) {
      hud.set({ timer: list.length ? list : false })
      return
    }
    const entry = {
      id,
      rev: ++seq,
      label: msg.label || '',
      remaining: Math.max(0, Number(msg.remaining) || 0),
      at: performance.now(),
      paused: !!msg.paused,
      warn: msg.warn || '',
    }
    const old = (hud.getKey('timer') || []).findIndex((t) => t.id === id)
    if (old >= 0) list.splice(old, 0, entry)
    else list.push(entry)
    hud.set({ timer: list })
  },

  presets: takePresets,

  // Answer to savePreset / setDefault / deletePreset of an admin. `message` is a result code, the text is ours.
  presetResult(msg) {
    const code = /^[a-zA-Z]{1,20}$/.test(String(msg.message)) ? String(msg.message) : 'failed'
    hud.set({ presetResult: { ok: msg.ok === true, code, snippet: typeof msg.snippet === 'string' ? msg.snippet : '' } })
    // The layout just saved now is that preset.
    if (msg.ok === true && code === 'saved' && typeof msg.id === 'string') markServerPreset(msg.id)
  },

  edit(msg) {
    const open = msg.open !== false
    // If Lua closes on its own (death, resource restart), the player's work
    // must not get lost.
    if (!open && hud.getKey('edit')) saveLayout()
    setEdit(open)
  },
}

let started = false

export function startBridge() {
  if (started) return
  started = true
  window.addEventListener('message', (event) => {
    const msg = event.data
    if (!msg || typeof msg.action !== 'string') return
    const handler = HANDLERS[msg.action]
    if (handler) handler(msg)
  })
}
