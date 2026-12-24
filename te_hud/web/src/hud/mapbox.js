// Home position and size of the GTA minimap in stage units (1080p, 16:9),
// measured on a screenshot from the dev server. Own file, because both the
// display (widgets/Misc.jsx) and the layout model need it.
export const MAP_BOX = { left: 20, bottom: 30, w: 249, h: 155 }

/**
 * Where the game draws the minimap, in stage units from the top left; null
 * while it is off. `box` is the layout entry of the minimap, `g` the global
 * settings, `vp` the stage (viewport.js). Round maps get the whole window: the
 * circle stands in it.
 */
export function mapRect(box, g, vp) {
  if (!box || box.hidden || (g && g.mapMode === 'off')) return null
  const k = ((g && g.mapScale) || 100) / 100
  const w = MAP_BOX.w * k
  const h = MAP_BOX.h * k
  const left = box.ax === 'l' ? box.x : box.ax === 'r' ? vp.w - box.x - w : vp.w / 2 + box.x - w / 2
  const top = box.ay === 't' ? box.y : box.ay === 'b' ? vp.h - box.y - h : vp.h / 2 + box.y - h / 2
  return { left, top, right: left + w, bottom: top + h }
}
