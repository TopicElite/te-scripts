/**
 * Presets and the default layout (NUI contract, section 5a). The server lays
 * config.lua and the config channel over the shipped presets and sends one
 * list; here: what the UI makes of it.
 *
 * THE RULES secured here:
 *   1. Without any server data (no panel, nothing in config.lua) the list is
 *      the five shipped presets and the default is the shipped one.
 *   2. A player without a layout of their own follows the default, also when
 *      it changes later - until they change something themselves.
 *   3. A saved layout of a player is never replaced: not by a new default,
 *      not when its preset changes, is hidden or deleted. Earlier ids and
 *      share codes keep loading.
 *   4. A preset is a whole look; the player's unit, grid and the displays of
 *      other resources stay.
 *   5. Invalid entries drop away; a shipped preset can be changed or hidden.
 */
import {
  DEFAULT_PRESET, applyPreset, buildLayout, decodeLayout, defaultPresetId, encodeLayout, followsDefault, getPresets,
  initLayout, layoutToSave, markServerPreset, migrate, presetChoices, presetLabel, presetOf, resetLayout, resolveDefault,
  setG, setServerPresets, updateServerPresets,
} from '../src/hud/layoutModel'
import { layoutStore } from '../src/store/layout'

let failed = 0
function check(name, ok, detail) {
  if (ok) return
  failed++
  console.error('FAILED  ' + name + (detail !== undefined ? '\n        ' + JSON.stringify(detail) : ''))
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
const withSp = (layout, id) => ({ ...layout, sp: id })
const ids = () => getPresets().map((entry) => entry.id)

// The list as server/layouts.lua sends it without any change.
const SHIPPED = ['classic', 'strip', 'edge', 'round', 'minimal'].map((id) => ({ id, shipped: true, changed: false, layout: { v: 2, preset: id } }))
const shippedWithout = (...gone) => SHIPPED.filter((entry) => gone.indexOf(entry.id) < 0)

const POLICE = {
  id: 'police',
  label: 'Police',
  shipped: false,
  changed: false,
  layout: {
    v: 2,
    preset: 'edge',
    g: { font: 'oswald', shape: 'sharp' },
    w: { speedo: { ax: 'r', ay: 'b', x: 30, y: 40, scale: 110, color: '#3d7bff' }, weapon: { ax: 'r', ay: 't', x: 24, y: 24, hidden: true } },
  },
}

export function run() {
  // 1 -- no panel, empty config: the shipped presets
  setServerPresets([], null)
  check('No server data: the shipped presets', same(ids(), ['classic', 'strip', 'edge', 'round', 'minimal']), ids())
  check('No server data: default is the shipped one', defaultPresetId() === DEFAULT_PRESET && same(resolveDefault(), withSp(buildLayout(DEFAULT_PRESET), DEFAULT_PRESET)))
  check('Shipped preset: name from the texts', presetLabel(getPresets()[0]) === 'Classic' && presetChoices()[1][1] === 'Strip', presetChoices())
  initLayout(false, { speedUnit: 'mph' })
  check('No server data: a new player follows the default', followsDefault())
  check('No server data: the unit of Lua applies', layoutStore.get().g.unit === 'mph', layoutStore.get().g.unit)
  check('No server data: saving unchanged stores nothing', layoutToSave(layoutStore.get()) === false)
  setServerPresets(undefined, 'nonsense')
  check('Garbage from the server: shipped presets and default', ids().length === 5 && same(resolveDefault(), withSp(buildLayout(DEFAULT_PRESET), DEFAULT_PRESET)))

  // 5 -- cleaning the list, changing and hiding shipped presets
  setServerPresets([...SHIPPED, POLICE, { id: 'bad id!', layout: {} }, { ...POLICE, label: 'Twice' }, { id: 'nolabel', layout: { preset: 'round' } }, null], { use: 'strip' })
  check('Presets: invalid and doubled ids drop away', same(ids(), ['classic', 'strip', 'edge', 'round', 'minimal', 'police', 'nolabel']), ids())
  check('Presets: missing label of an own preset shows the id', presetLabel(getPresets()[6]) === 'nolabel')
  const police = getPresets()[5].layout
  check('Presets: layout is migrated with font and position', police.g.font === 'oswald' && police.w.speedo.x === 30 && police.w.speedo.color === '#3d7bff', police.w.speedo)
  check('Presets: the preset marks itself', police.sp === 'police' && police.preset === 'edge')
  const changedEdge = { id: 'edge', label: 'Edge (police)', shipped: true, changed: true, layout: { v: 2, preset: 'edge', g: { font: 'barlow' } } }
  setServerPresets([...shippedWithout('edge', 'minimal'), changedEdge], { use: 'kante' })
  check('Changed shipped preset: own name and layout', presetLabel(getPresets().find((e) => e.id === 'edge')) === 'Edge (police)' && getPresets().find((e) => e.id === 'edge').layout.g.font === 'barlow')
  check('Hidden shipped preset: not in the list', ids().indexOf('minimal') < 0)
  check('Legacy id in the default: mapped', defaultPresetId() === 'edge' && resolveDefault().g.font === 'barlow')
  setServerPresets([{ id: 'kante', shipped: true, layout: { v: 2, preset: 'kante' } }], null)
  check('Legacy id in the list: mapped', same(ids(), ['edge']) && getPresets()[0].layout.preset === 'edge')

  // default by name or as a layout
  setServerPresets([...SHIPPED, POLICE], { use: 'police' })
  check('Default { use = preset }: the preset', resolveDefault().w.speedo.color === '#3d7bff' && resolveDefault().sp === 'police')
  setServerPresets(SHIPPED, { use: 'round' })
  check('Default { use = shipped }: that one', same(resolveDefault(), withSp(buildLayout('round'), 'round')))
  setServerPresets(shippedWithout('strip'), { use: 'gone' })
  check('Default { use = unknown }: the first preset', resolveDefault().preset === 'classic')
  setServerPresets(SHIPPED, { preset: 'classic', g: { font: 'inter' } })
  const own = resolveDefault()
  check('Default as a layout (old config): base and font', own.preset === 'classic' && own.g.font === 'inter' && defaultPresetId() === null, [own.preset, own.g.font])

  // 2 -- following the default while it changes
  setServerPresets(SHIPPED, null)
  initLayout(false, { speedUnit: 'kmh' })
  updateServerPresets([...SHIPPED, POLICE], { use: 'police' })
  check('Follower: a new default arrives right away', layoutStore.get().w.speedo.color === '#3d7bff')
  check('Follower: saving the unchanged default stores nothing', layoutToSave(layoutStore.get()) === false && followsDefault())
  updateServerPresets([...SHIPPED, { ...POLICE, layout: { ...POLICE.layout, g: { font: 'inter' } } }], { use: 'police' })
  check('Follower: a change of the default preset arrives', layoutStore.get().g.font === 'inter')
  updateServerPresets(SHIPPED, { use: 'edge' })
  check('Follower: the default preset deleted, the new default arrives', layoutStore.get().preset === 'edge' && layoutStore.get().sp === 'edge')
  setG('bg', 12)
  const mine = layoutToSave(layoutStore.get())
  check('Follower: an own change is stored and ends following', !!mine && mine.g.bg === 12 && !followsDefault())
  updateServerPresets(SHIPPED, { use: 'round' })
  check('Own layout: a new default does not replace it', layoutStore.get().g.bg === 12)
  resetLayout()
  check('Reset: back to the default and following again', followsDefault() && same(layoutStore.get(), withSp(buildLayout('round'), 'round')))

  // 3 -- a saved layout stays, whatever happens to its preset
  updateServerPresets([...SHIPPED, POLICE], { use: 'police' })
  applyPreset('police')
  setG('bg', 40)
  const fromPolice = JSON.stringify(layoutToSave(layoutStore.get()))
  updateServerPresets([...SHIPPED, { ...POLICE, layout: { ...POLICE.layout, g: { font: 'inter' } } }], { use: 'police' })
  initLayout(fromPolice, { speedUnit: 'kmh' })
  check('Saved from a preset that changed later: stays as saved', layoutStore.get().g.font === 'oswald' && layoutStore.get().g.bg === 40)
  check('Saved from a preset: the editor still shows the preset', presetOf(layoutStore.get()).id === 'police')
  updateServerPresets(SHIPPED, { use: 'strip' })
  initLayout(fromPolice, { speedUnit: 'kmh' })
  check('Saved from a deleted preset: loads unchanged', layoutStore.get().g.font === 'oswald' && layoutStore.get().w.speedo.color === '#3d7bff')
  check('Saved from a deleted preset: shown as own layout', presetOf(layoutStore.get()) === null)
  const fromEdge = JSON.stringify({ ...buildLayout('edge'), sp: 'edge' })
  updateServerPresets(shippedWithout('edge'), { use: 'strip' })
  initLayout(fromEdge, { speedUnit: 'kmh' })
  check('Saved from a hidden shipped preset: same positions, no jump', same(layoutStore.get().w, buildLayout('edge').w) && presetOf(layoutStore.get()) === null)
  initLayout(JSON.stringify({ v: 2, preset: 'kante', g: { bg: 51 } }), { speedUnit: 'kmh' })
  check('Saved with an earlier id: loads as the new one', layoutStore.get().preset === 'edge' && layoutStore.get().g.bg === 51)
  initLayout(JSON.stringify({ v: 2, preset: 'round' }), { speedUnit: 'kmh' })
  updateServerPresets(SHIPPED, null)
  check('Saved before markers: the unchanged shipped preset is shown', presetOf(layoutStore.get()).id === 'round')
  const code = encodeLayout({ ...buildLayout('classic'), sp: 'police', g: { ...buildLayout('classic').g, font: 'inter' } })
  const shared = decodeLayout(code)
  check('Share code: loads with its marker, whether the preset exists or not', shared.sp === 'police' && shared.g.font === 'inter')

  // 4 -- picking a preset
  const before = buildLayout('strip')
  before.g.unit = 'mph'
  before.w['ext:myscript:nitro'] = { ax: 'c', ay: 'c', x: 1, y: 2 }
  updateServerPresets([...SHIPPED, POLICE], { use: 'strip' })
  layoutStore.replace(before)
  applyPreset('police')
  const picked = layoutStore.get()
  check('Preset: its look applies', picked.g.font === 'oswald' && picked.w.speedo.color === '#3d7bff' && picked.w.weapon.hidden === true && picked.sp === 'police')
  check('Preset: unit and foreign displays stay', picked.g.unit === 'mph' && !!picked.w['ext:myscript:nitro'])
  applyPreset('round')
  check('Shipped preset: its look and marker', layoutStore.get().sp === 'round' && layoutStore.get().preset === 'round' && layoutStore.get().g.unit === 'mph')
  applyPreset('rund')
  check('Shipped preset by an earlier id', layoutStore.get().sp === 'round')
  markServerPreset('police')
  check('Saved as preset: the layout carries the new id', layoutStore.get().sp === 'police')

  // the chat size is part of the look: in an override, when picked, in a share code
  updateServerPresets([...shippedWithout('edge'), { id: 'edge', shipped: true, changed: true,
    layout: { v: 2, preset: 'edge', w: { chat: { ax: 'l', ay: 'b', x: 24, y: 486, w: 620, h: 340 } } } }], { use: 'strip' })
  const edgeEntry = getPresets().find((entry) => entry.id === 'edge')
  check('Chat size: kept in an overridden preset', edgeEntry.layout.w.chat.w === 620 && edgeEntry.layout.w.chat.h === 340)
  applyPreset('edge')
  check('Chat size: applies with the preset', layoutStore.get().w.chat.w === 620 && layoutStore.get().w.chat.h === 340)
  const sized = decodeLayout(encodeLayout(layoutStore.get()))
  check('Chat size: survives a share code', sized.w.chat.w === 620 && sized.w.chat.h === 340 && sized.sp === 'edge')
  applyPreset('round')
  check('Chat size: a preset without one gives the default size', layoutStore.get().w.chat.w === undefined)

  // stored marker survives, garbage is dropped
  check('Migration keeps the preset marker', migrate({ v: 2, preset: 'edge', sp: 'police' }).sp === 'police')
  check('Migration drops an invalid marker', !('sp' in migrate({ v: 2, preset: 'edge', sp: '../x' })))
  check('Legacy id: a saved layout keeps its base', migrate({ v: 2, preset: 'kante' }).preset === 'edge')
  check('Legacy id: same positions as the new id', same(migrate({ v: 2, preset: 'rund' }), buildLayout('round')))

  setServerPresets([], null)
  if (failed) console.error('\n' + failed + ' preset check(s) failed.')
  else console.log('Preset checks passed.')
  return failed
}
