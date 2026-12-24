/**
 * Size of the chat window and the room for the command suggestions, without
 * React (test: test/chat.test.js). All values in stage units (hud/viewport.js).
 *
 * The layout entry of the chat carries `w` (width) and `h` (height of the
 * message lines, without the input). Missing = the default, so layouts and
 * codes without a size look as they always did.
 */
export const CHAT_SIZE = {
  w: { min: 280, max: 900, value: 480 },
  h: { min: 80, max: 600, value: 264 },
}

// Input line with its gap, a little more than it measures in any font.
const INPUT = 46
// Distance to the screen edge.
const EDGE = 10
// Gap between input and suggestions.
export const LIST_GAP = 6
// Suggestions: six entries with a help line each (format.js suggest() gives no
// more), and what stays visible when even lifting has no room for them (about
// three, the rest scrolls).
export const LIST_MAX = 276
const LIST_MIN = 130

/**
 * The size that is drawn. A size of the player's own never reaches past the
 * screen edge the window grows towards (another monitor, a larger HUD).
 */
export function chatSize(entry, scale, vp) {
  const pos = entry || {}
  const pick = (key, room) => {
    const rule = CHAT_SIZE[key]
    if (!Number.isFinite(pos[key])) return rule.value
    return Math.round(Math.max(rule.min, Math.min(rule.max, pos[key], room / scale)))
  }
  const roomW = (pos.ax === 'c' ? vp.w - EDGE : vp.w - pos.x) - EDGE
  const roomH = (pos.ay === 'c' ? vp.h - EDGE : vp.h - pos.y) - EDGE - INPUT * scale
  return { w: pick('w', roomW), h: pick('h', roomH) }
}

/**
 * Free room below the chat window, in stage units: to the bottom of the screen,
 * or to the minimap when it stands below the window and the list would run
 * into it. `win` and `map` are rects from the top left (mapbox.js mapRect).
 */
export function roomBelow(win, map, stageH) {
  const screen = stageH - win.bottom
  if (!map || map.right <= win.left || map.left >= win.right || map.top < win.bottom) return screen
  return Math.min(screen, map.top - win.bottom)
}

/**
 * Where the suggestions go. `below`: free space from the input to the bottom
 * of the screen or the minimap (roomBelow), `above`: from its top to the window. They always stand below
 * the input. With too little room the whole window is lifted once, when the
 * input opens, for the longest list there can be - so the input stands still
 * while the player types, however many suggestions come and go.
 */
export function suggestRoom(below, above) {
  const free = below - LIST_GAP - EDGE
  const lift = Math.round(Math.max(0, LIST_MIN - free, Math.min(LIST_MAX - free, above - EDGE)))
  return { lift, max: Math.round(Math.min(LIST_MAX, free + lift)) }
}
