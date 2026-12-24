/**
 * How far a display's offset from its anchor grows with the HUD size. Above
 * 100 % the offsets grow with the displays, so displays stacked at one corner
 * grow apart instead of into each other; below, they keep their place and
 * shrink towards their anchor. A display of fixed size moves along with the
 * ones around it; only the minimap (drawn by GTA at its own size) stays put.
 */
export function offsetScale(def, globalScale) {
  if (def.noScale) return 1
  return Math.max(1, (globalScale || 100) / 100)
}
