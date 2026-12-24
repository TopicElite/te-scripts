import Stat from './widgets/Stat'
import Voice from './widgets/Voice'
import Speedo from './widgets/Speedo'
import { Account, Clock, Compass, DateChip, Job, Logo, PlayerId, Weapon } from './widgets/Info'
import { Advert, Announce, Notify, Progress, TextUi } from './widgets/Messages'
import { Ext, MapBox, VoiceCard } from './widgets/Misc'
import { Crosshair, Timer } from './widgets/Aim'
import Chat from '../chat/Chat'
import { addMessage as pushChat } from '../chat/store'
import { CHAT_SIZE, chatSize } from '../chat/size'
import { MAP_BOX } from './mapbox'
import { OPT } from './options'
import { TEST_NOTES } from './sample'
import { pushAd, pushAnnounce, pushNotify } from '../store/hud'
import { t } from '../i18n'

/**
 * THE list of all displays.
 *
 * A new display = a component (returns `<Frame def={def}>…</Frame>`) + an
 * entry here. Everything else - moving, hiding, size, colour, the list in the
 * settings window, migration of old layouts, `modules` for Lua - follows from
 * the entry.
 *
 *  id         key in the layout. Never rename: saved layouts depend on it.
 *  module     name in `settings.modules` (NUI contract (web/NUI-CONTRACT.md),
 *             section 5). Lua queries nothing for hidden modules.
 *  name       display name in edit mode (a getter over the texts, so it
 *             follows the language)
 *  component  the component
 *  pos        default position per base layout; `base` applies where a layout
 *             names nothing of its own. p(anchorX, anchorY, x, y) - anchor
 *             l|c|r and t|c|b, offset in stage units (stage = 1000 high).
 *             Nothing goes to the top left: the cfx chat (and most other
 *             chats) has its window there, see test/layout.test.js. No two
 *             displays of a base layout may overlap, see test/overlap.test.js.
 *  hidden     hidden by default in these layouts (true = in all)
 *  color      token of the default colour; only then the colour can be chosen
 *  options    settings that appear when the display is selected
 *  group      section in the list of the settings window (status, player,
 *             world, vehicle, messages); without it: "More"
 *  fixedScale the overall size has no effect
 *  size       { w, h: { min, max, value } }: width and height can be set
 *             (layout entry `w`/`h`, handle in hud/Frame.jsx); `fit` gives
 *             the size that is drawn
 *  locked     fixed position (that of the base layout), cannot be moved: the
 *             logo sits at the same spot for all players
 *  always     also drawn while the HUD is hidden (not loaded, /hud, HideHud,
 *             cinema): the chat must work before a character is loaded. The
 *             display decides itself when it shows nothing.
 *  required   cannot be hidden: server announcements and the notice that the
 *             voice server is not connected must be seen by every player;
 *             the logo should be on every picture of the server; without key
 *             hint and progress one would not know what a script wants right
 *             now. Moving still works.
 */
const p = (ax, ay, x, y) => ({ ax, ay, x, y })

let testIndex = 0
const testNote = {
  type: 'action',
  get label() { return t('hud.test.notify') },
  run: () => pushNotify({ ...TEST_NOTES[testIndex++ % TEST_NOTES.length], duration: 5000 }),
}
const testAnnounce = {
  type: 'action',
  get label() { return t('hud.test.announce') },
  run: () => pushAnnounce({ title: t('hud.sample.restartTitle'), text: t('hud.sample.restartText'), duration: 8000 }),
}
const testAd = {
  type: 'action',
  get label() { return t('hud.test.ad') },
  run: () => pushAd({ from: t('hud.sample.adTitle'), title: t('hud.sample.adTestTitle'), text: t('hud.sample.adText') }),
}

let testChatIndex = 0
const testChat = {
  type: 'action',
  get label() { return t('hud.test.chat') },
  run: () => pushChat({ args: [t('chat.sample.name' + (1 + (testChatIndex++ % 2))), t('chat.sample.text1')] }),
}

// Status values. Their position follows from the starting point of the layout
// (statAt) and the arrangement, see layoutModel.statPositions.
const named = (key, fields) => ({ ...fields, get name() { return t('hud.widget.' + key) } })

export const STATS = [
  named('health', { key: 'health', icon: 'heart', color: '--te-rust-400' }),
  named('armor', { key: 'armor', icon: 'shield', color: '--hud-steel', hideAtZero: true }),
  named('hunger', { key: 'hunger', icon: 'food', color: '--te-ochre-400' }),
  named('thirst', { key: 'thirst', icon: 'drop', color: '--hud-water' }),
  named('drunk', { key: 'drunk', icon: 'glass', color: '--te-brass-400', onlyAboveZero: true }),
  // Only air under water; there is no stamina on the server. The key
  // 'stamina' stays because of the widget id in the saved layouts.
  named('stamina', { key: 'stamina', icon: 'air', color: '--te-chalk-200', swapKey: 'underwater', swapIcon: 'air', onlyWhenSwapped: true }),
  // High from devcore_smoke (state bag 'high', client/modules/status.lua).
  named('high', { key: 'high', icon: 'leaf', color: '--te-accent-hi', onlyAboveZero: true }),
  // At the end of the row: if stress is switched off in the config, no gap stays.
  named('stress', { key: 'stress', icon: 'flame', color: '--hud-ember', onlyAboveZero: true }),
]

const STAT_OPTIONS = [OPT.stat, OPT.statDir, OPT.nums, OPT.lowOnly, OPT.lowAt]

const statDefs = STATS.map((s, index) => ({
  id: 'st_' + s.key,
  group: 'status',
  module: s.key,
  get name() { return s.name },
  component: Stat,
  stat: index,
  stateKey: s.key,
  icon: s.icon,
  swapKey: s.swapKey,
  swapIcon: s.swapIcon,
  onlyAboveZero: s.onlyAboveZero,
  hideAtZero: s.hideAtZero,
  onlyWhenSwapped: s.onlyWhenSwapped,
  color: s.color,
  options: STAT_OPTIONS,
}))

export const REGISTRY = [
  ...statDefs,
  {
    id: 'voice', group: 'world', module: 'voice', get name() { return t('hud.widget.voice') }, component: Voice, color: '--te-accent-hi',
    pos: { base: p('l', 'b', 310, 82), classic: p('r', 't', 24, 100), edge: p('l', 'b', 310, 24) },
  },
  {
    id: 'logo', group: 'player', module: 'logo', get name() { return t('hud.widget.logo') }, component: Logo, required: true, locked: true, noBg: true, options: [OPT.logoMode],
    pos: { base: p('r', 't', 24, 18) },
  },
  {
    id: 'w_id', group: 'player', module: 'id', get name() { return t('hud.widget.w_id') }, component: PlayerId, icon: 'idc', color: '--te-chalk-200', options: [OPT.iconSide],
    pos: { base: p('r', 't', 24, 66) },
  },
  {
    id: 'w_job', group: 'player', module: 'job', get name() { return t('hud.widget.w_job') }, component: Job, icon: 'brief', color: '--te-chalk-200', options: [OPT.iconSide],
    pos: { base: p('r', 't', 24, 102), classic: p('l', 'b', 310, 66) },
  },
  {
    id: 'w_cash', group: 'player', module: 'cash', get name() { return t('hud.widget.w_cash') }, component: Account, stateKey: 'cash', icon: 'wallet', color: '--te-chalk-200', options: [OPT.iconSide],
    pos: { base: p('r', 't', 24, 138) },
  },
  {
    id: 'w_bank', group: 'player', module: 'bank', get name() { return t('hud.widget.w_bank') }, component: Account, stateKey: 'bank', icon: 'bank', color: '--te-chalk-200', options: [OPT.iconSide],
    pos: { base: p('r', 't', 24, 174) },
  },
  {
    // Off by default, as in the approved preview.
    id: 'w_black', group: 'player', module: 'black', get name() { return t('hud.widget.w_black') }, component: Account, stateKey: 'black', icon: 'cash', color: '--te-chalk-200', options: [OPT.iconSide],
    hidden: true,
    pos: { base: p('r', 't', 24, 210) },
  },
  {
    id: 'clock', group: 'player', module: 'clock', get name() { return t('hud.widget.clock') }, component: Clock, icon: 'clock', color: '--te-chalk-200', hidden: ['minimal'], options: [OPT.iconSide],
    // One row with the server id, the date outermost: its width varies.
    pos: { base: p('r', 't', 112, 66) },
  },
  {
    id: 'date', group: 'player', module: 'date', get name() { return t('hud.widget.date') }, component: DateChip, icon: 'calendar', color: '--te-chalk-200', hidden: ['minimal'], options: [OPT.iconSide],
    pos: { base: p('r', 't', 208, 66) },
  },
  {
    id: 'compass', group: 'world', module: 'compass', get name() { return t('hud.widget.compass') }, component: Compass, color: '--te-chalk-100',
    options: [OPT.cDir, OPT.cDeg, OPT.cStreet, OPT.cArea, OPT.cPostal],
    pos: { base: p('c', 't', 0, 22), classic: p('l', 'b', 310, 24) },
  },
  {
    id: 'weapon', group: 'vehicle', module: 'weapon', get name() { return t('hud.widget.weapon') }, component: Weapon, hidden: ['minimal'],
    pos: { base: p('r', 't', 24, 250) },
  },
  {
    // Replaces te_noaimreveal. Fixed in the screen centre; the size is set
    // only by its own slider, not by the overall size of all displays.
    id: 'crosshair', group: 'vehicle', module: 'crosshair', get name() { return t('hud.widget.crosshair') }, component: Crosshair,
    // Can be set smaller than the other displays (lower limit 25 %).
    minScale: 25,
    color: '--te-chalk-100', locked: true, fixedScale: true, noBg: true,
    options: [OPT.xhShape, OPT.xhOutline],
    pos: { base: p('c', 'c', 0, 0) },
  },
  {
    id: 'speedo', group: 'vehicle', module: 'speedo', get name() { return t('hud.widget.speedo') }, component: Speedo, color: '--te-chalk-100',
    options: [OPT.speedo, OPT.unit, OPT.spPass, OPT.mOdo, OPT.mWear, OPT.mNos, OPT.mMode],
    pos: { base: p('r', 'b', 24, 24) },
  },
  {
    id: 'notify', group: 'messages', module: 'notify', get name() { return t('hud.widget.notify') }, component: Notify, options: [testNote],
    pos: { base: p('r', 't', 24, 300) },
  },
  {
    id: 'announce', group: 'messages', module: 'announce', get name() { return t('hud.widget.announce') }, component: Announce, required: true, options: [testAnnounce],
    pos: { base: p('c', 't', 0, 70) },
  },
  {
    id: 'ads', group: 'messages', module: 'ads', get name() { return t('hud.widget.ads') }, component: Advert, noBg: true,
    options: [OPT.adDur, testAd],
    // Below the announcements, a little right of centre: clear of the chat.
    pos: { base: p('c', 't', 120, 150) },
  },
  {
    id: 'textui', group: 'messages', module: 'textui', get name() { return t('hud.widget.textui') }, component: TextUi, required: true, color: '--te-chalk-100', options: [OPT.tuiDir],
    pos: { base: p('c', 'b', 0, 136), round: p('c', 'b', 0, 150) },
  },
  {
    id: 'progress', group: 'messages', module: 'progress', get name() { return t('hud.widget.progress') }, component: Progress, required: true, color: '--te-chalk-100',
    pos: { base: p('c', 'b', 0, 72), round: p('c', 'b', 0, 92) },
  },
  {
    // Only while te_hud runs the chat (Config.Chat); otherwise Lua lists
    // 'chat' as disabled and the display does not exist.
    // fixedScale: the HUD size would make the window grow into the displays
    // around it; its own size slider and handle set it instead.
    id: 'chat', group: 'messages', module: 'chat', get name() { return t('hud.widget.chat') }, component: Chat, required: true, always: true, fixedScale: true,
    color: '--te-chalk-100', options: [OPT.chatMode, testChat], size: { ...CHAT_SIZE, fit: chatSize },
    // edge: above the column of status bars.
    pos: { base: p('l', 'b', 24, 270), edge: p('l', 'b', 24, 486) },
  },
  {
    // exports.te_hud:Timer - bottom centre above the voice server notice, clear
    // of the crosshair at every HUD size.
    id: 'timer', group: 'messages', module: 'timer', get name() { return t('hud.widget.timer') }, component: Timer, required: true, color: '--te-chalk-100',
    pos: { base: p('c', 'b', 0, 262) },
  },
  {
    // Only the handle for moving; it is visible in edit mode.
    // noScale: the size of the map is set by 'mapScale' (Lua draws it), not
    // by the general size slider of the display.
    id: 'minimap', group: 'world', module: 'minimap', get name() { return t('hud.widget.minimap') }, component: MapBox, fixedScale: true, noScale: true, noBg: true,
    options: [OPT.mapShape, OPT.mapScale, OPT.mapMode, OPT.hideGtaBars],
    pos: { base: p('l', 'b', MAP_BOX.left, MAP_BOX.bottom) },
  },
  {
    id: 'voicecard', group: 'world', module: 'voicecard', get name() { return t('hud.widget.voicecard') }, component: VoiceCard, required: true,
    // Bottom centre, above key hint and progress, so nothing overlaps.
    pos: { base: p('c', 'b', 0, 200) },
  },
]

REGISTRY.forEach((def) => {
  def.fallback = def.pos ? def.pos.base : p('l', 'b', 24, 24)
})

export const BY_ID = {}
REGISTRY.forEach((def) => {
  BY_ID[def.id] = def
})

/**
 * Entry for the display of another resource. It appears by itself at the
 * left edge below the screen centre, stacked and sorted by id, and can then
 * be moved like any other.
 */
export function extDef(extId, index, mod) {
  return {
    id: 'ext:' + extId,
    extId,
    ext: true,
    name: (mod && mod.label) || extId,
    component: Ext,
    // Suggested colour of the resource; the player can override it.
    suggest: validHex(mod && mod.color),
    color: '--te-chalk-200',
    fallback: { ax: 'l', ay: 'c', x: 24, y: 80 + index * 42 },
  }
}

function validHex(value) {
  return typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value) ? value : undefined
}
