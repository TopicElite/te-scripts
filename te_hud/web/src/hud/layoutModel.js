import { REGISTRY, STATS } from './registry'
import { layoutStore } from '../store/layout'
import { getViewport } from './viewport'
import { MAP_BOX, mapRect } from './mapbox'
import { FONT_KEYS } from './fonts'
import { isDisabled } from './disabled'
import { offsetScale } from './spread'
import { t } from '../i18n'

/**
 * Data model of the layout: structure, base layouts, migration, deriving the
 * `settings` for Lua, export and import.
 *
 *   { v: 1,
 *     preset: 'strip',                      chosen base layout
 *     sp?: 'police',                        server preset it came from (only shown in the editor)
 *     g: { shape, bg, scale, stat, ... },   general settings (flat)
 *     w: { <id>: { ax, ay, x, y,            anchor and offset
 *                  hidden?, scale?, color?, glow?,
 *                  w?, h?,                own size (only displays with `size`, the chat)
 *                  bgA?, bgColor?, bgGlow? } } }      own background (0-100, #rrggbb)
 *
 * The JSON string belongs to the interface alone (NUI contract
 * (web/NUI-CONTRACT.md), section 5).
 *
 * Preset keys ('classic', 'strip', 'edge', 'round', 'minimal') are stored in
 * saved layouts; their display names come from the texts. Renaming one needs
 * an entry in LEGACY_PRESETS (and Layouts.LEGACY in server/layouts.lua), or
 * saved layouts and server presets lose their base.
 *
 * NEW VERSION: raise LAYOUT_VERSION and append a function to MIGRATIONS that
 * converts the state before it. A new field in `g` or a new display needs NO
 * new version - missing fields get their default in clean(), unknown ones are
 * dropped.
 */
export const LAYOUT_VERSION = 3
export const DEFAULT_PRESET = 'strip'

// Earlier ids of the built-in base layouts, still found in saved layouts (KVP),
// pasted codes and server presets. They load as the current ones.
export const LEGACY_PRESETS = { bisher: 'classic', leiste: 'strip', kante: 'edge', rund: 'round' }

/** The current id of a built-in base layout, or the value unchanged. */
export function presetId(key) {
  return typeof key === 'string' && Object.prototype.hasOwnProperty.call(LEGACY_PRESETS, key) ? LEGACY_PRESETS[key] : key
}

const isBuiltIn = (key) => Object.prototype.hasOwnProperty.call(PRESETS, presetId(key))

const BY_ID = Object.fromEntries(REGISTRY.map((def) => [def.id, def]))

// MIGRATIONS[n] lifts a layout from version n to n + 1.
const MIGRATIONS = {
  // 1 -> 2: the stage is 1000 instead of 720 units high (viewport.js). Old
  // positions would then be off relative to the minimap, so they are dropped
  // and come anew from the base layout. Colours, visibility and size per
  // display stay.
  1: (layout) => {
    const w = {}
    const old = layout.w && typeof layout.w === 'object' ? layout.w : {}
    for (const id in old) {
      const src = old[id]
      if (!src || typeof src !== 'object' || id.indexOf('ext:') === 0) continue
      w[id] = { hidden: src.hidden, scale: src.scale, color: src.color, glow: src.glow }
    }
    const g = { ...(layout.g || {}) }
    delete g.statAt
    return { ...layout, g, w }
  },
  // 2 -> 3: above 100 % HUD size the offsets grow with the displays
  // (offsetScale). Stored offsets were screen offsets; dividing them by the
  // size keeps every display exactly where the player put it.
  2: (layout) => {
    const g = layout.g && typeof layout.g === 'object' ? layout.g : {}
    const size = Number.isFinite(g.scale) ? Math.min(140, g.scale) : 100
    if (offsetScale({}, size) === 1) return layout
    const shrink = (q, k) => (isPos(q) ? { ...q, x: Math.round(q.x / k), y: Math.round(q.y / k) } : q)
    const w = {}
    const old = layout.w && typeof layout.w === 'object' ? layout.w : {}
    for (const id in old) w[id] = shrink(old[id], offsetScale(BY_ID[id] || {}, size))
    return { ...layout, g: { ...g, statAt: shrink(g.statAt, offsetScale({}, size)) }, w }
  },
}

const p = (ax, ay, x, y) => ({ ax, ay, x, y })

// Displays that cannot be hidden (registry.js, 'required').
const REQUIRED = Object.fromEntries(REGISTRY.filter((def) => def.required).map((def) => [def.id, true]))

// Displays with an own width and height (registry.js, 'size').
const SIZES = Object.fromEntries(REGISTRY.filter((def) => def.size).map((def) => [def.id, def.size]))

// Defaults of all general settings. Whatever a base layout does not name
// comes from here.
const DEFAULT_G = {
  shape: 'soft',
  bg: 72,
  scale: 100,
  stat: 'ring',
  statDir: 'row',
  statAt: p('l', 'b', 310, 24),
  nums: false,
  lowOnly: false,
  lowAt: 80,
  speedo: 'digital',
  unit: 'kmh',
  spPass: true,
  iconSide: 'auto',
  logoMode: 'both',
  mOdo: true,
  mWear: true,
  mNos: true,
  mMode: true,
  cDir: true,
  cDeg: true,
  cStreet: true,
  cArea: true,
  cPostal: true,
  mapShape: 'soft',
  mapMode: 'always',
  mapScale: 100,
  font: 'fira',
  hideGtaBars: true,
  tuiDir: 'row',
  adDur: 20,
  chatMode: 'fade',
  radColor: '#3dff5f',
  radScale: 100,
  radPos: 'center',
  tgtColor: '#00b600',
  tgtScale: 100,
  xhShape: 'dot',
  xhOutline: true,
  grid: true,
  gridSize: 20,
}

// Allowed values per field: list = choice, [min, max] as a number pair with
// num:true, otherwise the type of the default value.
const RULES = {
  shape: ['sharp', 'soft', 'round'],
  stat: ['ring', 'fill', 'bar'],
  statDir: ['row', 'col'],
  speedo: ['digital', 'round', 'bar'],
  unit: ['kmh', 'mph'],
  iconSide: ['auto', 'l', 'r'],
  logoMode: ['both', 'mark', 'word'],
  mapShape: ['sharp', 'soft', 'round'],
  mapMode: ['always', 'vehicle', 'off'],
  xhShape: ['dot', 'cross', 'ring', 'ringdot'],
  tuiDir: ['row', 'col'],
  adDur: [12, 20, 30, 45],
  chatMode: ['fade', 'always', 'never'],
  radPos: ['center', 'right'],
  radScale: { min: 70, max: 140 },
  tgtScale: { min: 70, max: 160 },
  mapScale: { min: 60, max: 160 },
  font: FONT_KEYS,
  bg: { min: 0, max: 100 },
  scale: { min: 70, max: 140 },
  lowAt: { min: 10, max: 95 },
  gridSize: { min: 5, max: 40 },
}

export const PRESETS = {
  classic: {
    get label() { return t('hud.preset.classic') },
    g: { shape: 'soft', stat: 'ring', statDir: 'row', speedo: 'digital', bg: 22, nums: false, lowOnly: false,
      cDir: false, cDeg: false, cPostal: false, statAt: p('l', 'b', 24, 226) },
  },
  strip: {
    get label() { return t('hud.preset.strip') },
    g: { shape: 'soft', stat: 'ring', statDir: 'row', speedo: 'digital', bg: 72, nums: false, lowOnly: false,
      statAt: p('l', 'b', 310, 24) },
  },
  edge: {
    get label() { return t('hud.preset.edge') },
    g: { shape: 'sharp', stat: 'bar', statDir: 'col', speedo: 'bar', bg: 84, nums: true, lowOnly: false,
      statAt: p('l', 'b', 24, 226) },
  },
  round: {
    get label() { return t('hud.preset.round') },
    g: { shape: 'round', stat: 'ring', statDir: 'row', speedo: 'round', bg: 60, nums: true, lowOnly: false,
      statAt: p('c', 'b', 0, 24) },
  },
  minimal: {
    get label() { return t('hud.preset.minimal') },
    g: { shape: 'soft', stat: 'fill', statDir: 'row', speedo: 'digital', bg: 34, nums: false, lowOnly: true,
      statAt: p('l', 'b', 310, 24) },
  },
}

// ---------------------------------------------------------------------------
// Presets and the default layout (NUI contract, section 5a)
// ---------------------------------------------------------------------------
// One list: the presets te_hud ships (one per base layout above) with what config.lua and the config channel of
// te_bridge change, hide or add. The layering happens in Lua (server/layouts.lua); the server sends the visible list
// and the default, here they are only cleaned. Until the server answers, the shipped presets stand alone.

const SERVER_ID = /^[A-Za-z0-9_-]{1,32}$/

let presets = null              // [{ id, label, shipped, changed, layout }], layout migrated; label '' = from the texts
let serverDefault = null        // the default as the server sent it, resolved on use
let following = false           // the player has no layout of their own and follows the default
let followUnit = null           // unit of the player while following (from Lua, not part of the default)

// The layout is built when used, not when the list arrives: switched-off displays (config) can come later and change
// where the status values sit.
function entryOf(id, label, shipped, changed, raw) {
  return { id, label, shipped, changed, get layout() { return { ...migrate(raw), sp: id } } }
}

function shippedList() {
  return Object.keys(PRESETS).map((id) => entryOf(id, '', true, false, { v: LAYOUT_VERSION, preset: id }))
}

function list() {
  if (!presets) presets = shippedList()
  return presets
}

/** Takes the list and the default from the server. Invalid entries drop away silently; an empty list = shipped. */
export function setServerPresets(entries, def) {
  const seen = {}
  const out = (Array.isArray(entries) ? entries : []).flatMap((entry) => {
    if (!entry || typeof entry !== 'object') return []
    const id = presetId(entry.id)
    if (!SERVER_ID.test(String(id)) || seen[id]) return []
    const raw = entry.layout && typeof entry.layout === 'object' && !Array.isArray(entry.layout) ? entry.layout : null
    if (!raw || !migrate(raw)) return []
    seen[id] = true
    const label = typeof entry.label === 'string' && entry.label.trim() ? entry.label.trim().slice(0, 40) : ''
    return [entryOf(id, label, entry.shipped === true, entry.changed === true, raw)]
  })
  presets = out.length ? out : shippedList()
  serverDefault = def && typeof def === 'object' && !Array.isArray(def) ? def : null
}

export function getPresets() {
  return list()
}

/** Name of a preset in the current language: its own label, else the text of the shipped preset, else the id. */
export function presetLabel(entry) {
  if (!entry) return ''
  if (entry.label) return entry.label
  return PRESETS[entry.id] ? PRESETS[entry.id].label : entry.id
}

/** [id, label] pairs of the list for the editor, read when shown so the names follow the language. */
export function presetChoices() {
  return list().map((entry) => [entry.id, presetLabel(entry)])
}

/** Id of the preset new players get, or null when the default is a layout of its own. */
export function defaultPresetId() {
  if (!serverDefault) return list().some((entry) => entry.id === DEFAULT_PRESET) ? DEFAULT_PRESET : (list()[0] || {}).id || null
  return typeof serverDefault.use === 'string' ? presetId(serverDefault.use) : null
}

/**
 * The preset the layout came from: its marker `sp`, or for a layout saved before there were markers its base layout
 * when that shipped preset is still unchanged. Null when it is the player's own (or the preset is gone).
 */
export function presetOf(layout) {
  if (!layout) return null
  if (layout.sp) return list().find((entry) => entry.id === layout.sp) || null
  return list().find((entry) => entry.shipped && !entry.changed && entry.id === layout.preset) || null
}

/**
 * The layout a player without one of their own gets. `use` names a preset of the list; otherwise the default is a
 * layout of its own. Nothing usable = the first preset, else the built-in default.
 */
export function resolveDefault() {
  const def = serverDefault
  const id = defaultPresetId()
  if (id) {
    const hit = list().find((entry) => entry.id === id)
    if (hit) return JSON.parse(JSON.stringify(hit.layout))
    if (isBuiltIn(id)) return buildLayout(id)
  }
  if (def && (def.g || def.w || def.preset)) {
    const layout = migrate(def)
    if (layout) return layout
  }
  if (list()[0]) return JSON.parse(JSON.stringify(list()[0].layout))
  return buildLayout(DEFAULT_PRESET)
}

function defaultForPlayer() {
  const layout = resolveDefault()
  if (followUnit) layout.g.unit = followUnit
  return applyAds(layout)
}

/** True while the player has no layout of their own. */
export function followsDefault() {
  return following
}

/**
 * What to store: false while the player still follows the default unchanged, so a later change of the default
 * reaches them; otherwise the layout.
 */
export function layoutToSave(layout) {
  if (following && JSON.stringify(layout) === JSON.stringify(defaultForPlayer())) return false
  following = false
  return layout
}

/** The current layout is the server preset `id` (an admin just saved it). */
export function markServerPreset(id) {
  const l = layoutStore.get()
  if (SERVER_ID.test(id) && l.sp !== id) layoutStore.replace({ ...l, sp: id })
}

/** New presets or a new default from the server; a player who follows the default gets it right away. */
export function updateServerPresets(list, def) {
  setServerPresets(list, def)
  if (following) layoutStore.replace(defaultForPlayer())
}

// ---------------------------------------------------------------------------
// Structure
// ---------------------------------------------------------------------------

/** Positions of the status values from the starting point, as a row or column. */
export function statPositions(at, dir, style) {
  const n = STATS.length
  const bar = style === 'bar'
  const col = dir === 'col'
  const step = col ? (bar ? 32 : 52) : bar ? 176 : 52
  const out = {}
  // Switched-off values (Config.Disabled) get the places at the very end,
  // otherwise a gap would stay in the row.
  const order = STATS.filter((s) => !isDisabled(s.key)).concat(STATS.filter((s) => isDisabled(s.key)))
  order.forEach((s, i) => {
    let x = at.x
    let y = at.y
    if (col) y = at.y + (at.ay === 'b' ? n - 1 - i : i) * step
    else x = at.ax === 'c' ? (i - (n - 1) / 2) * step : at.x + (at.ax === 'r' ? n - 1 - i : i) * step
    out['st_' + s.key] = p(at.ax, at.ay, x, y)
  })
  return out
}

function isHiddenIn(def, preset) {
  return def.hidden === true || (Array.isArray(def.hidden) && def.hidden.indexOf(preset) >= 0)
}

/**
 * Fresh layout from a base layout. `keep` is the previous layout: colours,
 * unit, grid and the displays of other resources are kept on the switch -
 * whoever switches the layout does not want to lose their colours.
 */
export function buildLayout(presetKey, keep) {
  const key = isBuiltIn(presetKey) ? presetId(presetKey) : DEFAULT_PRESET
  const preset = PRESETS[key]
  const g = { ...DEFAULT_G, ...preset.g, mapShape: preset.g.shape }
  if (keep && keep.g) {
    ;['unit', 'grid', 'gridSize', 'mapMode', 'mapScale', 'hideGtaBars', 'lowAt', 'font', 'adDur', 'chatMode'].forEach((k) => {
      if (keep.g[k] !== undefined) g[k] = keep.g[k]
    })
  }

  const stats = statPositions(g.statAt, g.statDir, g.stat)
  const w = {}
  REGISTRY.forEach((def) => {
    const pos = def.stat !== undefined ? stats[def.id] : (def.pos && def.pos[key]) || def.fallback
    const entry = { ...pos }
    if (isHiddenIn(def, key)) entry.hidden = true
    const old = keep && keep.w && keep.w[def.id]
    if (old && old.color) entry.color = old.color
    if (old && old.glow) entry.glow = true
    if (old && Number.isFinite(old.bgA)) entry.bgA = old.bgA
    if (old && old.bgColor) entry.bgColor = old.bgColor
    if (old && old.bgGlow) entry.bgGlow = true
    w[def.id] = entry
  })
  if (keep && keep.w) {
    for (const id in keep.w) if (id.indexOf('ext:') === 0) w[id] = keep.w[id]
  }
  return { v: LAYOUT_VERSION, preset: key, g, w }
}

// ---------------------------------------------------------------------------
// Migration
// ---------------------------------------------------------------------------
const isPos = (q) =>
  q && (q.ax === 'l' || q.ax === 'c' || q.ax === 'r') && (q.ay === 't' || q.ay === 'c' || q.ay === 'b') &&
  Number.isFinite(q.x) && Number.isFinite(q.y)

function cleanValue(key, value, fallback) {
  const rule = RULES[key]
  if (Array.isArray(rule)) return rule.indexOf(value) >= 0 ? value : fallback
  if (rule) return Number.isFinite(value) ? Math.max(rule.min, Math.min(rule.max, value)) : fallback
  if (key === 'radColor' || key === 'tgtColor') return typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value) ? value.toLowerCase() : fallback
  if (key === 'statAt') return isPos(value) ? p(value.ax, value.ay, value.x, value.y) : fallback
  return typeof value === typeof fallback ? value : fallback
}

function cleanWidget(raw, base, required, size) {
  const out = isPos(raw) ? p(raw.ax, raw.ay, raw.x, raw.y) : base ? p(base.ax, base.ay, base.x, base.y) : null
  if (!out) return null
  const src = raw && typeof raw === 'object' ? raw : {}
  const hidden = typeof src.hidden === 'boolean' ? src.hidden : !!(base && base.hidden)
  // Required displays stay visible, even if an old or pasted layout has hidden
  // them.
  if (hidden && !required) out.hidden = true
  if (Number.isFinite(src.scale) && src.scale !== 100) out.scale = Math.max(25, Math.min(200, src.scale)) // 25: smallest lower limit of a display (crosshair, registry minScale)
  if (size) for (const key of ['w', 'h']) {
    if (Number.isFinite(src[key])) out[key] = Math.round(Math.max(size[key].min, Math.min(size[key].max, src[key])))
  }
  if (typeof src.color === 'string' && /^#[0-9a-f]{6}$/i.test(src.color)) out.color = src.color
  if (src.glow === true) out.glow = true
  // Own background; if missing, g.bg and the base colour apply.
  if (Number.isFinite(src.bgA)) out.bgA = Math.round(Math.max(0, Math.min(100, src.bgA)))
  if (typeof src.bgColor === 'string' && /^#[0-9a-f]{6}$/i.test(src.bgColor)) out.bgColor = src.bgColor.toLowerCase()
  if (src.bgGlow === true) out.bgGlow = true
  return out
}

/**
 * Turns anything that could be stored into a valid layout of the current
 * version. Never throws: unreadable data gives the default layout, unknown
 * fields are dropped, missing ones get their default.
 */
/**
 * A status value the saved layout does not know yet (e.g. "high") goes right
 * behind the last value of the player's row - not to
 * the place of the base layout. If the player has moved their row, it would
 * otherwise land somewhere beside it or on top of another one. Switched-off
 * values (Config.Disabled) are skipped so no gap stays.
 */
function placeNewStats(rawW, w, g) {
  const slots = statPositions(g.statAt, g.statDir, g.stat)
  STATS.forEach((s, i) => {
    const id = 'st_' + s.key
    if (isPos(rawW[id]) || !w[id] || i === 0) return
    for (let j = i - 1; j >= 0; j--) {
      const prevId = 'st_' + STATS[j].key
      if (isDisabled(STATS[j].key) || !isPos(rawW[prevId])) continue
      // Spacing as between the two in the fresh row (there they stand right
      // next to each other, switched-off values lie at the end).
      const a = slots[prevId]
      const b = slots[id]
      const prev = w[prevId]
      w[id] = { ...w[id], ax: prev.ax, ay: prev.ay, x: prev.x + (b.x - a.x), y: prev.y + (b.y - a.y) }
      return
    }
  })
}

export function migrate(raw) {
  let data = raw
  if (typeof data === 'string') {
    try {
      data = JSON.parse(data)
    } catch (e) {
      data = null
    }
  }
  if (!data || typeof data !== 'object' || Array.isArray(data)) return null

  let version = Number(data.v) || 0
  while (version < LAYOUT_VERSION && MIGRATIONS[version]) {
    data = MIGRATIONS[version](data)
    version++
  }

  const base = buildLayout(data.preset)
  const rawG = data.g && typeof data.g === 'object' ? data.g : {}
  const rawW = data.w && typeof data.w === 'object' ? data.w : {}

  const g = {}
  for (const key in base.g) g[key] = cleanValue(key, rawG[key], base.g[key])

  const w = {}
  for (const id in base.w) w[id] = cleanWidget(rawW[id], base.w[id], REQUIRED[id], SIZES[id])
  placeNewStats(rawW, w, g)
  for (const id in rawW) {
    if (id.indexOf('ext:') !== 0 || id.length > 80) continue
    const entry = cleanWidget(rawW[id], null)
    if (entry) w[id] = entry
  }
  const out = { v: LAYOUT_VERSION, preset: base.preset, g, w }
  if (typeof data.sp === 'string' && SERVER_ID.test(data.sp)) out.sp = data.sp
  return out
}

// ---------------------------------------------------------------------------
// For Lua
// ---------------------------------------------------------------------------

/** The part of the layout Lua must know (NUI contract (web/NUI-CONTRACT.md), section 5). */
export function deriveSettings(layout) {
  const g = layout.g
  const modules = {}
  REGISTRY.forEach((def) => {
    modules[def.module] = !isDisabled(def.module) && (!!def.required || !(layout.w[def.id] && layout.w[def.id].hidden))
  })
  // The voice server notice reads the state of the voice plugin. Lua must
  // deliver it even when the "Voice and radio" display is off.
  modules.voice = true
  // Finer than "display visible": workshop data and postal code cost their
  // own queries in Lua and have their own switches.
  modules.mech = modules.speedo && (g.mOdo || g.mWear || g.mNos || g.mMode)
  modules.postal = modules.compass && g.cPostal
  // Offset of the minimap from its home position at the bottom left, as a
  // share of the screen width or height. The frame can be anchored at any
  // edge, so first convert to "distance from the left / from the bottom".
  const vp = getViewport()
  const box = layout.w.minimap
  let minimapX = 0
  let minimapY = 0
  const rect = mapRect(box ? { ...box, hidden: false } : null, { mapScale: g.mapScale }, vp)
  if (rect) {
    minimapX = Math.round(((rect.left - MAP_BOX.left) / vp.w) * 10000) / 10000
    minimapY = Math.round(((vp.h - rect.bottom - MAP_BOX.bottom) / vp.h) * 10000) / 10000
  }

  return {
    minimapX,
    minimapY,
    minimapScale: (g.mapScale || 100) / 100,
    minimapShape: g.mapShape,
    minimapMode: g.mapMode,
    hideGtaBars: g.hideGtaBars,
    speedUnit: g.unit,
    // For ox_target (client/modules/target.lua passes it on).
    targetColor: g.tgtColor,
    targetScale: (g.tgtScale || 100) / 100,
    speedoPassenger: g.spPass !== false,
    modules,
  }
}

// ---------------------------------------------------------------------------
// Export and import: Base64 over JSON
// ---------------------------------------------------------------------------
const PREFIX = 'TEHUD'

export function encodeLayout(layout) {
  // btoa only handles Latin-1; the detour lets umlauts in names of other
  // resources survive.
  return PREFIX + LAYOUT_VERSION + ':' + btoa(unescape(encodeURIComponent(JSON.stringify(layout))))
}

/** Returns the layout, or null if the code is not readable. */
export function decodeLayout(code) {
  try {
    let text = String(code || '').replace(/\s+/g, '')
    const cut = text.indexOf(':')
    if (text.indexOf(PREFIX) === 0 && cut > 0) text = text.slice(cut + 1)
    if (!text) return null
    return migrate(decodeURIComponent(escape(atob(text))))
  } catch (e) {
    return null
  }
}

// ---------------------------------------------------------------------------
// Changes
// ---------------------------------------------------------------------------

let adsWanted = null

function applyAds(layout) {
  const cur = layout.w.ads
  if (adsWanted === null || !cur || !cur.hidden === adsWanted) return layout
  const ads = { ...cur }
  if (adsWanted) delete ads.hidden
  else ads.hidden = true
  return { ...layout, w: { ...layout.w, ads } }
}

export function setAdsWanted(on) {
  adsWanted = !!on
  const l = layoutStore.get()
  const next = applyAds(l)
  if (next === l) return false
  layoutStore.replace(next)
  return true
}

export function initLayout(raw, config) {
  let layout = migrate(raw)
  following = !layout
  if (!layout) {
    followUnit = config && (config.speedUnit === 'mph' || config.speedUnit === 'kmh') ? config.speedUnit : null
    layout = defaultForPlayer()
  } else {
    layout = applyAds(layout)
  }
  layoutStore.replace(layout)
  return layout
}

/**
 * A preset is a whole look (positions, colours and font included); only the player's unit, grid and the displays
 * of other resources stay. A bare base layout (browser preview) keeps the colours as well.
 */
export function applyPreset(key) {
  const keep = layoutStore.get()
  const entry = list().find((item) => item.id === presetId(key))
  if (!entry) {
    layoutStore.replace(buildLayout(key, keep))
    return
  }
  const next = JSON.parse(JSON.stringify(entry.layout))
  if (keep && keep.g) ['unit', 'grid', 'gridSize'].forEach((k) => {
    if (keep.g[k] !== undefined) next.g[k] = keep.g[k]
  })
  if (keep && keep.w) for (const id in keep.w) if (id.indexOf('ext:') === 0) next.w[id] = keep.w[id]
  layoutStore.replace(applyAds(next))
}

/** Everything back to the start, colours too: the player follows the server's default again. */
export function resetLayout() {
  const unit = layoutStore.get() && layoutStore.get().g.unit
  following = true
  followUnit = unit === 'mph' || unit === 'kmh' ? unit : followUnit
  layoutStore.replace(defaultForPlayer())
}

export function setG(key, value) {
  const l = layoutStore.get()
  if (l.g[key] === value) return
  const g = { ...l.g, [key]: value }
  let w = l.w

  // Row/column rearranges the status values. So does switching between bar
  // and tile, because a bar is four times as wide.
  const restat = key === 'statDir' || (key === 'stat' && (value === 'bar') !== (l.g.stat === 'bar'))
  if (restat) {
    const stats = statPositions(g.statAt, g.statDir, g.stat)
    w = { ...w }
    for (const id in stats) w[id] = { ...w[id], ...stats[id] }
  }
  layoutStore.replace({ ...l, g, w })
}
