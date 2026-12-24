import { FONTS } from './fonts'
import { isDisabled } from './disabled'
import { t } from '../i18n'

/**
 * Settings as data.
 *
 * Each option describes WHAT can be set; it is drawn by edit mode
 * (editor/Controls.jsx). The same option can appear in the "Appearance" tab
 * and with the selected display - that is why it lives here and not in
 * either of the two places.
 *
 * key   field in layout.g (default and allowed values: layoutModel.js)
 * type  segment | toggle | slider | list | action (action: { label, run })
 * when  optional, shows the option depending on layout.g
 *
 * Labels are text keys (i18n); `label` and the choice labels are getters, so
 * they are read in the language active when shown.
 */
function text(value) {
  return typeof value === 'string' && value.indexOf('hud.') === 0 ? t(value) : value
}

// Choice [value, label, ...]: a label that is a text key becomes a getter.
function lazyChoices(choices) {
  return choices.map((choice) => {
    const out = choice.slice()
    if (typeof choice[1] === 'string' && choice[1].indexOf('hud.') === 0) {
      Object.defineProperty(out, 1, { get: () => t(choice[1]), enumerable: true })
    }
    return out
  })
}

function make(fields, label, extra) {
  const opt = { ...fields, ...extra }
  if (fields.choices) opt.choices = lazyChoices(fields.choices)
  Object.defineProperty(opt, 'label', { get: () => text(label), enumerable: true, configurable: true })
  return opt
}

const seg = (key, label, choices, extra) => make({ key, type: 'segment', choices }, label, extra)
const tog = (key, label, extra) => make({ key, type: 'toggle' }, label, extra)
const list = (key, label, choices, extra) => make({ key, type: 'list', choices }, label, extra)
const col = (key, label, fallback, extra) => make({ key, type: 'color', fallback }, label, extra)
const sld = (key, label, min, max, step, unit, extra) => make({ key, type: 'slider', min, max, step, unit }, label, extra)

// Font choices read the label from FONTS when shown (one of them is a text).
function fontChoices() {
  return FONTS.map((f) => {
    const choice = [f.key, undefined, f.family]
    Object.defineProperty(choice, 1, { get: () => f.label, enumerable: true })
    return choice
  })
}

export const OPT = {
  font: Object.assign(list('font', 'hud.opt.font', []), { choices: fontChoices() }),
  shape: seg('shape', 'hud.opt.shape', [['sharp', 'hud.choice.sharp'], ['soft', 'hud.choice.soft'], ['round', 'hud.choice.round']]),
  bg: sld('bg', 'hud.opt.bg', 0, 100, 2, '%'),
  scale: sld('scale', 'hud.opt.scale', 70, 140, 5, '%'),

  stat: seg('stat', 'hud.opt.stat', [['ring', 'hud.choice.statRing'], ['fill', 'hud.choice.statFill'], ['bar', 'hud.choice.bar']]),
  statDir: seg('statDir', 'hud.opt.statDir', [['row', 'hud.choice.row'], ['col', 'hud.choice.col']]),
  nums: tog('nums', 'hud.opt.nums'),
  lowOnly: tog('lowOnly', 'hud.opt.lowOnly'),
  lowAt: sld('lowAt', 'hud.opt.lowAt', 10, 95, 5, '%', { when: (g) => g.lowOnly }),

  speedo: seg('speedo', 'hud.opt.speedo', [['digital', 'hud.choice.digital'], ['round', 'hud.choice.round'], ['bar', 'hud.choice.bar']]),
  unit: seg('unit', 'hud.opt.unit', [['kmh', 'km/h'], ['mph', 'mph']]),
  spPass: tog('spPass', 'hud.opt.spPass'),
  mOdo: tog('mOdo', 'hud.opt.mOdo'),
  mWear: tog('mWear', 'hud.opt.mWearInspection'),
  mNos: tog('mNos', 'hud.opt.mNos'),
  mMode: tog('mMode', 'hud.opt.mMode'),

  adDur: seg('adDur', 'hud.opt.adDur', [[12, '12 s'], [20, '20 s'], [30, '30 s'], [45, '45 s']]),
  chatMode: seg('chatMode', 'hud.opt.chatMode', [['fade', 'hud.choice.chatFade'], ['always', 'hud.choice.chatAlways'], ['never', 'hud.choice.chatNever']]),
  tuiDir: seg('tuiDir', 'hud.opt.tuiDir', [['row', 'hud.choice.sideBySide'], ['col', 'hud.choice.stacked']]),
  radColor: col('radColor', 'hud.opt.accentColor', '#3dff5f'),
  radScale: sld('radScale', 'hud.opt.size', 70, 140, 5, '%'),
  radPos: seg('radPos', 'hud.opt.position', [['center', 'hud.choice.center'], ['right', 'hud.choice.rightOfCenter']]),
  // Interaction menu (ox_target). Default as in the server.cfg (awoken:primaryColor).
  tgtColor: col('tgtColor', 'hud.opt.color', '#00b600'),
  tgtScale: sld('tgtScale', 'hud.opt.size', 70, 160, 5, '%'),
  xhShape: seg('xhShape', 'hud.opt.shape', [['dot', 'hud.choice.dot'], ['cross', 'hud.choice.cross'], ['ring', 'hud.choice.circle'], ['ringdot', 'hud.choice.circleDot']]),
  xhOutline: tog('xhOutline', 'hud.opt.xhOutline'),

  logoMode: seg('logoMode', 'hud.opt.logo', [['both', 'hud.choice.logoBoth'], ['mark', 'hud.choice.logoMark'], ['word', 'hud.choice.logoWord']]),
  iconSide: seg('iconSide', 'hud.opt.iconSide', [['auto', 'hud.choice.auto'], ['l', 'hud.choice.left'], ['r', 'hud.choice.right']]),

  mapShape: seg('mapShape', 'hud.opt.minimap', [['sharp', 'hud.choice.sharp'], ['soft', 'hud.choice.soft'], ['round', 'hud.choice.round']]),
  mapScale: sld('mapScale', 'hud.opt.mapScale', 60, 160, 5, '%'),
  mapMode: seg('mapMode', 'hud.opt.mapMode', [['always', 'hud.choice.always'], ['vehicle', 'hud.choice.inVehicle'], ['off', 'hud.choice.off']]),
  hideGtaBars: tog('hideGtaBars', 'hud.opt.hideGtaBars'),

  cDir: tog('cDir', 'hud.opt.cDir'),
  cDeg: tog('cDeg', 'hud.opt.cDeg'),
  cStreet: tog('cStreet', 'hud.opt.cStreet'),
  cArea: tog('cArea', 'hud.opt.cArea'),
  cPostal: tog('cPostal', 'hud.opt.cPostal'),

  grid: tog('grid', 'hud.opt.grid'),
  gridSize: sld('gridSize', 'hud.opt.gridSize', 5, 40, 5, '', { when: (g) => g.grid }),
}

// Without the vehicle inspection of te_mechanic, no inspection in the name
// (disabled.js). A getter, because the list only arrives with 'ready'.
Object.defineProperty(OPT.mWear, 'label', {
  get: () => t(isDisabled('inspection') ? 'hud.opt.mWear' : 'hud.opt.mWearInspection'),
})

/**
 * The "Appearance" tab: groups in reading order.
 *
 * summary  keys whose state the collapsed section names. Without it, it
 *          counts the switches that are on ("3 of 4").
 * place    'widgets': not under "Appearance", but as a row in the "Displays"
 *          tab (the grid belongs to moving things).
 */
function group(titleKey, fields) {
  return { ...fields, get title() { return t(titleKey) } }
}

export const GLOBAL_GROUPS = [
  group('hud.group.shapeSize', { options: [OPT.shape, OPT.bg, OPT.scale], summary: ['shape', 'scale'] }),
  group('hud.group.font', { options: [OPT.font], summary: ['font'] }),
  group('hud.group.status', { options: [OPT.stat, OPT.statDir, OPT.nums, OPT.lowOnly, OPT.lowAt], summary: ['stat', 'statDir'] }),
  group('hud.group.speedo', { options: [OPT.speedo, OPT.unit, OPT.spPass], summary: ['speedo', 'unit'] }),
  group('hud.group.workshop', { options: [OPT.mOdo, OPT.mWear, OPT.mNos, OPT.mMode] }),
  group('hud.group.radial', { options: [OPT.radColor, OPT.radScale, OPT.radPos], summary: ['radPos', 'radScale'], preview: 'radial' }),
  group('hud.group.target', { options: [OPT.tgtColor, OPT.tgtScale], summary: ['tgtScale'], preview: 'target' }),
  group('hud.group.crosshair', { options: [OPT.xhShape, OPT.xhOutline], summary: ['xhShape'] }),
  group('hud.group.logoIcons', { options: [OPT.logoMode, OPT.iconSide], summary: ['logoMode'] }),
  group('hud.group.minimap', { options: [OPT.mapShape, OPT.mapScale, OPT.mapMode, OPT.hideGtaBars], summary: ['mapShape', 'mapMode'] }),
  group('hud.group.compass', { options: [OPT.cDir, OPT.cDeg, OPT.cStreet, OPT.cArea, OPT.cPostal] }),
  group('hud.group.grid', { options: [OPT.grid, OPT.gridSize], place: 'widgets' }),
]
