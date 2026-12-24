/**
 * Saved layouts and profile codes must survive every HUD update.
 *
 * These checks run before every build (`npm run build`). Whoever adds or
 * removes a display or changes a setting and breaks old layouts in doing so
 * gets an error here instead of a complaint from players.
 *
 * THE RULES secured here:
 *   1. An old layout never throws and never results in "no layout", as long
 *      as it is readable JSON.
 *   2. What the player has set stays: position, size, colour, glow,
 *      visibility per display and every general setting whose value still
 *      exists.
 *   3. A new display appears at its default place without anything else
 *      changing.
 *   4. A removed display or setting drops away silently.
 *   5. A value that no longer exists (e.g. a removed speedometer style)
 *      falls back to the default - only that one.
 *   6. Profile codes of older versions can still be pasted.
 *
 * NEW LAYOUT VERSION: add an example of the old version below as a FIXTURE
 * (the way it is saved for players) and write the expectation for it. Never
 * delete old fixtures.
 */
import { REGISTRY } from '../src/hud/registry'
import { LAYOUT_VERSION, PRESETS, buildLayout, decodeLayout, encodeLayout, migrate, deriveSettings } from '../src/hud/layoutModel'
import { setDisabled } from '../src/hud/disabled'

let failed = 0
function check(name, ok, detail) {
  if (ok) return
  failed++
  console.error('FAILED  ' + name + (detail !== undefined ? '\n        ' + JSON.stringify(detail) : ''))
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

// ---------------------------------------------------------------------------
// FIXTURES: layouts as they are stored for players
// ---------------------------------------------------------------------------

// Version 1: stage 720 high, still without date, minimap handle,
// stress, font, minimap size, glow.
const V1 = {
  v: 1,
  preset: 'round',
  g: { shape: 'sharp', bg: 40, scale: 120, stat: 'bar', statDir: 'col', nums: true, lowOnly: true, lowAt: 60,
    speedo: 'bar', unit: 'mph', iconSide: 'l', logoMode: 'mark', mOdo: false, cPostal: false,
    mapShape: 'round', mapMode: 'vehicle', hideGtaBars: false, grid: false, gridSize: 10,
    statAt: { ax: 'l', ay: 'b', x: 230, y: 24 } },
  w: {
    st_health: { ax: 'l', ay: 'b', x: 400, y: 300, color: '#ff00aa', scale: 150 },
    w_bank: { ax: 'r', ay: 't', x: 24, y: 132, hidden: true },
    speedo: { ax: 'r', ay: 'b', x: 24, y: 24, color: '#00e5ff' },
    'ext:myscript:nitro': { ax: 'c', ay: 'c', x: 10, y: -20, color: '#39ff14' },
  },
}

// Version 2: still without font, glow, stress.
const V2 = {
  v: 2,
  preset: 'classic',
  g: { shape: 'round', bg: 10, scale: 85, speedo: 'round', unit: 'kmh', mapShape: 'soft', mapScale: 130,
    statAt: { ax: 'c', ay: 'b', x: 0, y: 40 } },
  w: {
    st_thirst: { ax: 'c', ay: 't', x: -120, y: 200, color: '#2979ff', scale: 80 },
    clock: { ax: 'r', ay: 'b', x: 300, y: 12 },
    weapon: { ax: 'l', ay: 't', x: 24, y: 400, hidden: true },
    minimap: { ax: 'l', ay: 'b', x: 120, y: 90 },
  },
}

// Version 2 with a larger HUD: offsets were screen offsets then; version 3
// lets them grow with the HUD size, so they are divided by it.
const V2_LARGE = {
  v: 2,
  preset: 'strip',
  g: { scale: 125, statAt: { ax: 'l', ay: 'b', x: 400, y: 50 } },
  w: {
    clock: { ax: 'r', ay: 't', x: 250, y: 100 },
    minimap: { ax: 'l', ay: 'b', x: 120, y: 90 },
    'ext:myscript:nitro': { ax: 'l', ay: 'c', x: 50, y: 25 },
  },
}

// What a layout from a LATER version would look like that a player pastes
// into an older one (or after the server was rolled back).
const FUTURE = {
  v: 99,
  preset: 'doesnotexist',
  g: { shape: 'hexagon', bg: 55, newSetting: true, speedo: 'hologram', font: 'comic-sans' },
  w: { st_health: { ax: 'l', ay: 'b', x: 50, y: 60, newField: 1 }, newDisplay: { ax: 'l', ay: 't', x: 1, y: 2 } },
}

const ALL_IDS = REGISTRY.map((def) => def.id)

function validLayout(name, layout) {
  check(name + ': yields a layout', !!layout && typeof layout === 'object')
  if (!layout) return
  check(name + ': carries the current version', layout.v === LAYOUT_VERSION, layout.v)
  ALL_IDS.forEach((id) => {
    const entry = layout.w[id]
    const ok = entry && 'lcr'.indexOf(entry.ax) >= 0 && 'tcb'.indexOf(entry.ay) >= 0 &&
      Number.isFinite(entry.x) && Number.isFinite(entry.y)
    check(name + ': display ' + id + ' has a valid position', ok, entry)
  })
  const fresh = buildLayout(layout.preset)
  Object.keys(fresh.g).forEach((key) => {
    check(name + ': setting ' + key + ' is set', layout.g[key] !== undefined)
  })
  let settings
  try {
    settings = deriveSettings(layout)
  } catch (e) {
    settings = null
  }
  check(name + ': delivers settings for Lua', !!settings && typeof settings.modules === 'object')
}

export function run() {
  // 1 -- nothing throws, unreadable input yields null (then the default layout applies)
  ;[undefined, null, false, '', 'not json', '[]', '42', '{"v":1}', '{"w":"x","g":7}', 12, []].forEach((bad) => {
    let result
    let threw = false
    try {
      result = migrate(bad)
    } catch (e) {
      threw = true
    }
    check('Unreadable does not throw: ' + JSON.stringify(bad), !threw)
    if (result) validLayout('Unreadable ' + JSON.stringify(bad), result)
  })

  // 2 -- Version 1
  const a = migrate(JSON.stringify(V1))
  validLayout('V1', a)
  if (a) {
    check('V1: base layout stays', a.preset === 'round', a.preset)
    check('V1: general settings stay', a.g.shape === 'sharp' && a.g.bg === 40 && a.g.scale === 120 &&
      a.g.stat === 'bar' && a.g.statDir === 'col' && a.g.nums === true && a.g.lowOnly === true && a.g.lowAt === 60 &&
      a.g.speedo === 'bar' && a.g.unit === 'mph' && a.g.iconSide === 'l' && a.g.logoMode === 'mark' &&
      a.g.mOdo === false && a.g.cPostal === false && a.g.mapShape === 'round' && a.g.mapMode === 'vehicle' &&
      a.g.hideGtaBars === false && a.g.grid === false && a.g.gridSize === 10, a.g)
    check('V1: colour and size per display stay', a.w.st_health.color === '#ff00aa' && a.w.st_health.scale === 150, a.w.st_health)
    check('V1: speedometer colour stays', a.w.speedo.color === '#00e5ff', a.w.speedo)
    check('V1: hidden stays hidden', a.w.w_bank.hidden === true, a.w.w_bank)
    // The one deliberate exception: with version 2 the stage got bigger, old
    // positions would sit wrong relative to the minimap and are reset.
    check('V1: positions come from the base layout', same([a.w.st_health.x, a.w.st_health.y], [buildLayout('round').w.st_health.x, buildLayout('round').w.st_health.y]), a.w.st_health)
    check('V1: new settings have their default', a.g.font === 'fira' && a.g.mapScale === 100, [a.g.font, a.g.mapScale])
  }

  // 3 -- version 2: everything stays, new things are added
  const b = migrate(JSON.stringify(V2))
  validLayout('V2', b)
  if (b) {
    check('V2: position stays exactly', same([b.w.st_thirst.ax, b.w.st_thirst.ay, b.w.st_thirst.x, b.w.st_thirst.y], ['c', 't', -120, 200]), b.w.st_thirst)
    check('V2: colour and size stay', b.w.st_thirst.color === '#2979ff' && b.w.st_thirst.scale === 80, b.w.st_thirst)
    check('V2: clock stays where it was', same([b.w.clock.ax, b.w.clock.ay, b.w.clock.x, b.w.clock.y], ['r', 'b', 300, 12]), b.w.clock)
    check('V2: minimap stays moved', same([b.w.minimap.x, b.w.minimap.y], [120, 90]), b.w.minimap)
    check('V2: weapon stays hidden', b.w.weapon.hidden === true, b.w.weapon)
    check('V2: settings stay', b.g.shape === 'round' && b.g.bg === 10 && b.g.scale === 85 && b.g.speedo === 'round' && b.g.mapShape === 'soft' && b.g.mapScale === 130, b.g)
    check('V2: start point of the status row stays', same(b.g.statAt, { ax: 'c', ay: 'b', x: 0, y: 40 }), b.g.statAt)
    check('V2: new setting font has its default', b.g.font === 'fira', b.g.font)
    check('V2: new display date is at its default place', same([b.w.date.x, b.w.date.y], [buildLayout('classic').w.date.x, buildLayout('classic').w.date.y]), b.w.date)
  }

  // 3b -- version 2 at 125 %: every display stays where it was on screen
  const big = migrate(JSON.stringify(V2_LARGE))
  validLayout('V2 large', big)
  if (big) {
    check('V2 large: offset divided by the HUD size', same([big.w.clock.x, big.w.clock.y], [200, 80]), big.w.clock)
    check('V2 large: the minimap keeps its offset', same([big.w.minimap.x, big.w.minimap.y], [120, 90]), big.w.minimap)
    check('V2 large: foreign display divided too', same([big.w['ext:myscript:nitro'].x, big.w['ext:myscript:nitro'].y], [40, 20]), big.w['ext:myscript:nitro'])
    check('V2 large: start of the status row divided', same([big.g.statAt.x, big.g.statAt.y], [320, 40]), big.g.statAt)
    check('V2 large: size stays', big.g.scale === 125, big.g.scale)
  }
  check('V2 at 100 % or less: offsets unchanged', same(migrate(JSON.stringify({ ...V2_LARGE, g: { scale: 90 } })).w.clock, { ax: 'r', ay: 't', x: 250, y: 100 }))

  // 4 -- foreign displays (other resources) are kept
  const e = migrate(JSON.stringify({ ...V2, w: { ...V2.w, 'ext:myscript:nitro': { ax: 'c', ay: 'c', x: 10, y: -20, color: '#39ff14' } } }))
  check('Foreign display stays with position and colour', !!e && same(e.w['ext:myscript:nitro'], { ax: 'c', ay: 'c', x: 10, y: -20, color: '#39ff14' }), e && e.w['ext:myscript:nitro'])

  // 5 -- unknown things from a later version
  const f = migrate(JSON.stringify(FUTURE))
  validLayout('Later version', f)
  if (f) {
    check('Later version: unknown values fall back to the default', f.g.shape !== 'hexagon' && f.g.speedo !== 'hologram' && f.g.font === 'fira', f.g)
    check('Later version: known values stay', f.g.bg === 55, f.g.bg)
    check('Later version: unknown setting drops away', !('newSetting' in f.g))
    check('Later version: unknown display drops away', !('newDisplay' in f.w))
    check('Later version: known display stays', same([f.w.st_health.x, f.w.st_health.y], [50, 60]) && !('newField' in f.w.st_health), f.w.st_health)
  }

  // 6 -- profile codes: current ones round trip, old versions still readable
  const now = buildLayout('edge')
  now.w.speedo.color = '#ff6a00'
  now.w.speedo.glow = true
  check('Profile code: round trip yields the same layout', same(decodeLayout(encodeLayout(now)), migrate(JSON.stringify(now))))
  const oldCode = (version, layout) => 'TEHUD' + version + ':' + btoa(unescape(encodeURIComponent(JSON.stringify(layout))))
  validLayout('Profile code version 1', decodeLayout(oldCode(1, V1)))
  validLayout('Profile code version 2', decodeLayout(oldCode(2, V2)))
  const viaCode = decodeLayout(oldCode(2, V2))
  check('Profile code version 2: the player\'s settings stay', !!viaCode && viaCode.g.mapScale === 130 && viaCode.w.st_thirst.color === '#2979ff')
  check('Profile code: spaces and line breaks do no harm', !!decodeLayout(oldCode(2, V2).replace(/(.{40})/g, '$1\n ')))
  check('Profile code: garbage yields null instead of an error', decodeLayout('TEHUD2:%%%broken') === null && decodeLayout('') === null)

  // 6a -- own background per display (added without a new version)
  const bgL = buildLayout('strip')
  bgL.w.speedo.bgA = 40
  bgL.w.speedo.bgColor = '#14251B'
  bgL.w.w_cash.bgA = 250
  bgL.w.w_bank.bgColor = 'red'
  bgL.w.speedo.bgGlow = true
  bgL.w.w_cash.bgGlow = 'yes'
  const bgM = migrate(JSON.stringify(bgL))
  check('Background: opacity and colour are kept', !!bgM && bgM.w.speedo.bgA === 40 && bgM.w.speedo.bgColor === '#14251b', bgM && bgM.w.speedo)
  check('Background: opacity is limited to 0-100', !!bgM && bgM.w.w_cash.bgA === 100, bgM && bgM.w.w_cash)
  check('Background: invalid colour drops away', !!bgM && !('bgColor' in bgM.w.w_bank), bgM && bgM.w.w_bank)
  check('Background: neon glow is kept', !!bgM && bgM.w.speedo.bgGlow === true, bgM && bgM.w.speedo)
  check('Background: neon glow only when true', !!bgM && !('bgGlow' in bgM.w.w_cash), bgM && bgM.w.w_cash)
  check('Background: old layouts without the fields stay without', !!b && !('bgA' in b.w.speedo) && !('bgColor' in b.w.speedo) && !('bgGlow' in b.w.speedo), b && b.w.speedo)
  const bgSwitch = buildLayout('edge', bgM)
  check('Background: stays when the base layout changes', bgSwitch.w.speedo.bgA === 40 && bgSwitch.w.speedo.bgColor === '#14251b' && bgSwitch.w.speedo.bgGlow === true, bgSwitch.w.speedo)
  check('Background: the profile code carries it', same(decodeLayout(encodeLayout(bgM)).w.speedo, bgM.w.speedo))

  // 6b -- new status value in an old layout (high): goes behind
  // the last visible value of its own, moved row.
  const rowL = buildLayout('strip')
  for (const id in rowL.w) if (id.indexOf('st_') === 0) rowL.w[id] = { ...rowL.w[id], x: rowL.w[id].x + 100, y: rowL.w[id].y + 40 }
  delete rowL.w.st_high
  setDisabled(['stamina'])
  const rowM = migrate(JSON.stringify(rowL))
  setDisabled([])
  const step = rowL.w.st_thirst.x - rowL.w.st_hunger.x
  check('New status value: sits behind alcohol in its own row',
    !!rowM && rowM.w.st_high.x === rowL.w.st_drunk.x + step && rowM.w.st_high.y === rowL.w.st_drunk.y, rowM && rowM.w.st_high)

  // 7 -- every display of the registry has what migration needs
  const ids = {}
  REGISTRY.forEach((def) => {
    check('Registry: id ' + def.id + ' is unique', !ids[def.id])
    ids[def.id] = true
    check('Registry: ' + def.id + ' has a module name', typeof def.module === 'string' && def.module.length > 0)
    check('Registry: ' + def.id + ' has a default place', !!def.fallback)
  })

  // 8 -- the default places stay out of the chat windows. Sizes measured in
  // the browser preview, in stage units; the cfx chat: 38 % wide (at most
  // 1000 px), top 1.5 %, input down to 28 %.
  const SIZE = { clock: [87, 34], date: [175, 34], w_id: [82, 34], voice: [150, 38], notify: [300, 260],
    st_health: [168, 26], chat: [480, 320] }
  const box = (layout, id, vw) => {
    const q = layout.w[id]
    const [w, h] = SIZE[id]
    const left = q.ax === 'l' ? q.x : q.ax === 'r' ? vw - q.x - w : vw / 2 + q.x - w / 2
    const top = q.ay === 't' ? q.y : q.ay === 'b' ? 1000 - q.y - h : 500 + q.y - h / 2
    return { left, top, right: left + w, bottom: top + h }
  }
  const hit = (m, n) => m.left < n.right && n.left < m.right && m.top < n.bottom && n.top < m.bottom
  ;[['16:9', 1778], ['21:9', 2333], ['4:3', 1333]].forEach(([ratio, vw]) => {
    const cfx = { left: vw * 0.008, top: 15, right: vw * 0.008 + Math.min(vw * 0.38, 1000), bottom: 280 }
    Object.keys(PRESETS).forEach((key) => {
      const l = buildLayout(key)
      const at = (id) => box(l, id, vw)
      const name = key + ' ' + ratio + ': '
      ;['clock', 'date', 'notify'].forEach((id) => {
        check(name + id + ' is clear of the cfx chat', !hit(at(id), cfx), l.w[id])
        check(name + id + ' is clear of the own chat', !hit(at(id), at('chat')), l.w[id])
      })
      ;[['clock', 'date'], ['clock', 'w_id'], ['clock', 'voice'], ['date', 'voice']].forEach(([m, n]) => {
        check(name + m + ' is clear of ' + n, !hit(at(m), at(n)), [l.w[m], l.w[n]])
      })
      if (l.g.statDir === 'col') check(name + 'own chat is clear of the status bars', !hit(at('chat'), at('st_health')), l.w.chat)
      REGISTRY.forEach((def) => {
        check(name + def.id + ' does not start at the top left', !(l.w[def.id].ax === 'l' && l.w[def.id].ay === 't'), l.w[def.id])
      })
    })
  })

  // 9 -- the places before that change, as stored for players: they stay
  const OLD_PLACES = { clock: [24, 24], date: [24, 60], notify: [24, 104], compass: [24, 24] }
  Object.keys(PRESETS).forEach((key) => {
    const l = buildLayout(key)
    for (const id in OLD_PLACES) l.w[id] = { ...l.w[id], ax: 'l', ay: 't', x: OLD_PLACES[id][0], y: OLD_PLACES[id][1] }
    const kept = migrate(JSON.stringify(l))
    for (const id in OLD_PLACES) check(key + ': a stored place of ' + id + ' does not move', same(kept.w[id], l.w[id]), kept.w[id])
  })

  if (failed) console.error('\n' + failed + ' check(s) failed.')
  else console.log('Layout checks passed (version ' + LAYOUT_VERSION + ', ' + REGISTRY.length + ' displays).')
  return failed
}
