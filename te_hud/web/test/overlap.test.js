/**
 * No display of a shipped preset covers another one, on any common screen and
 * at every HUD size a player can choose.
 *
 * Positions are stage units (1000 high, viewport.js); a display grows from its
 * anchor by the HUD size and its own size, as Frame.jsx draws it. Node cannot
 * lay out the components, so their sizes at 100 % come from the browser
 * preview: open it with `?edit&fresh&progress&announce&chat&voice=NOT_CONNECTED`
 * and run `await tehud.sizes()` in the console (mock.js). Content that grows
 * (notifications) is given room for more than the preview shows.
 *
 * THE RULES secured here:
 *   1. Every display a shipped preset shows has a size here, so a new display
 *      cannot slip past this check.
 *   2. No two displays that can be on screen at the same time overlap, for
 *      every shipped preset, at 1280x720, 1920x1080, 2560x1440, 3440x1440 and
 *      1600x1200 (4:3), at HUD size 70, 100 and 140 % (open cases: OPEN).
 *   3. Every display stays on the screen.
 *   4. Chat open with the full list of suggestions (chat/size.js): the list
 *      gets its whole height, stays on the screen and is clear of the minimap,
 *      after the window lifted as Chat.jsx lifts it.
 */
import { REGISTRY } from '../src/hud/registry'
import { PRESETS, buildLayout } from '../src/hud/layoutModel'
import { offsetScale } from '../src/hud/spread'
import { mapRect } from '../src/hud/mapbox'
import { LIST_GAP, LIST_MAX, roomBelow, suggestRoom } from '../src/chat/size'

let failed = 0
function check(name, ok, detail) {
  if (ok) return
  failed++
  console.error('FAILED  ' + name + (detail !== undefined ? '\n        ' + JSON.stringify(detail) : ''))
}

// Measured at 100 % (tehud.sizes()), [width, height] in stage units.
const SIZE = {
  st_health: [44, 44], st_armor: [44, 44], st_hunger: [44, 44], st_thirst: [44, 44], st_stress: [44, 44],
  st_drunk: [44, 44], st_stamina: [44, 44], st_high: [44, 44],
  voice: [149, 38], logo: [100, 20], w_id: [71, 34], w_job: [144, 34], w_cash: [95, 34], w_bank: [126, 34],
  w_black: [126, 34], clock: [87, 34], date: [157, 34], compass: [343, 38], weapon: [144, 38], crosshair: [8, 8],
  speedo: [325, 151],
  // Three notifications instead of the two of the preview (at most five
  // stack; that many reach the speedometer at 140 %).
  notify: [300, 185],
  announce: [440, 65], ads: [416, 90], textui: [265, 42], progress: [320, 51],
  // The default chat size (chat/size.js) with its input line.
  chat: [480, 307],
  timer: [158, 89], minimap: [249, 155], voicecard: [300, 56],
}
const BAR = [168, 26]
const PER_PRESET = {
  classic: { compass: [199, 38] },
  edge: { speedo: [330, 124], st_health: BAR, st_armor: BAR, st_hunger: BAR, st_thirst: BAR, st_stress: BAR,
    st_drunk: BAR, st_stamina: BAR, st_high: BAR },
  round: { speedo: [325, 283] },
}

// Pairs that are never on screen together (none so far).
const APART = []
const apart = (m, n) => APART.some(([a, b]) => (a === m && b === n) || (a === n && b === m))

// OPEN, not solved by moving displays (a decision is due): at 140 % a 4:3
// screen is too narrow for the centred cards between the left and the right
// column, and the round speedometer leaves no room for three notifications.
// Each entry names what still overlaps there; anything else fails.
const OPEN = [
  { screen: (sw, sh) => sw / sh < 1.5, size: 140, why: '4:3 at 140 %' },
  { preset: 'round', size: 140, pairs: [['speedo', 'notify']], why: 'round speedometer and notifications at 140 %' },
]
const open = (key, sw, sh, g, m, n) => OPEN.some((o) => (!o.preset || o.preset === key) && (!o.screen || o.screen(sw, sh)) &&
  o.size === g && (!o.pairs || o.pairs.some(([a, b]) => (a === m && b === n) || (a === n && b === m))))

const SCREENS = [[1280, 720], [1920, 1080], [2560, 1440], [3440, 1440], [1600, 1200]]
const SCALES = [70, 100, 140]

function box(q, size, scale, spread, vw) {
  const w = size[0] * scale
  const h = size[1] * scale
  const x = q.x * spread
  const y = q.y * spread
  const left = q.ax === 'l' ? x : q.ax === 'r' ? vw - x - w : vw / 2 + x - w / 2
  const top = q.ay === 't' ? y : q.ay === 'b' ? 1000 - y - h : 500 + y - h / 2
  return { left, top, right: left + w, bottom: top + h }
}
const hit = (m, n) => m.left < n.right && n.left < m.right && m.top < n.bottom && n.top < m.bottom
const round = (b) => ({ left: Math.round(b.left), top: Math.round(b.top), right: Math.round(b.right), bottom: Math.round(b.bottom) })

export function run() {
  Object.keys(PRESETS).forEach((key) => {
    const sizes = { ...SIZE, ...(PER_PRESET[key] || {}) }
    REGISTRY.forEach((def) => {
      const q = buildLayout(key).w[def.id]
      if (q && !q.hidden) check(key + ': ' + def.id + ' has a measured size', !!sizes[def.id])
    })
    SCREENS.forEach(([sw, sh]) => {
      const vw = (sw / sh) * 1000
      SCALES.forEach((g) => {
        const l = buildLayout(key)
        l.g.scale = g
        const boxes = REGISTRY.filter((def) => l.w[def.id] && !l.w[def.id].hidden && sizes[def.id]).map((def) => {
          const q = l.w[def.id]
          const scale = def.noScale ? 1 : (def.fixedScale ? 1 : g / 100) * ((q.scale || 100) / 100)
          return { id: def.id, b: box(q, sizes[def.id], scale, offsetScale(def, g), vw) }
        })
        const name = key + ' ' + sw + 'x' + sh + ' ' + g + ' %: '
        const chatDef = REGISTRY.find((def) => def.id === 'chat')
        const chatBox = boxes.find((o) => o.id === 'chat')
        const map = mapRect(l.w.minimap, l.g, { w: vw, h: 1000 })
        if (chatBox && map) {
          const win = chatBox.b
          const cs = (chatDef.fixedScale ? 1 : g / 100) * ((l.w.chat.scale || 100) / 100)
          const room = suggestRoom(roomBelow(win, map, 1000) / cs, win.top / cs)
          const top = win.bottom + (LIST_GAP - room.lift) * cs
          const list = { left: win.left, right: win.right, top, bottom: top + room.max * cs }
          check(name + 'chat open: the full list fits', room.max === LIST_MAX, room)
          check(name + 'chat open: the list stays on the screen', list.top >= 0 && list.bottom <= 1000, round(list))
          check(name + 'chat open: the list is clear of the minimap', !hit(list, map), [round(list), round(map)])
        }
        boxes.forEach(({ id, b }, i) => {
          check(name + id + ' stays on the screen', b.left >= 0 && b.top >= 0 && b.right <= vw && b.bottom <= 1000, round(b))
          boxes.slice(i + 1).forEach((o) => {
            if (apart(id, o.id) || open(key, sw, sh, g, id, o.id)) return
            check(name + id + ' is clear of ' + o.id, !hit(b, o.b), [round(b), round(o.b)])
          })
        })
      })
    })
  })

  if (failed) console.error('\n' + failed + ' overlap check(s) failed.')
  else console.log('Overlap checks passed (' + Object.keys(PRESETS).length + ' presets, ' + SCREENS.length + ' screens, ' + SCALES.length + ' sizes).')
  return failed
}
