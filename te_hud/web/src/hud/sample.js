import { t } from '../i18n'

/**
 * Sample data for edit mode.
 *
 * While the settings window is open, these values lie over the real state -
 * otherwise a speedometer could not be placed while on foot, and a weapon
 * display not without a weapon. The real state keeps running underneath and
 * is back right after closing.
 *
 * Names with umlauts and a seven-digit amount are here on purpose: they show
 * overflow before a player reports it.
 *
 * Texts are getters on objects that stay the same: the store hands out the
 * same reference on every read (useSyncExternalStore needs that), and the
 * text is still read in the active language.
 */
export const SAMPLE = {
  visible: true,
  cinema: false,
  health: 86,
  armor: 40,
  hunger: 62,
  thirst: 28,
  drunk: 15,
  high: 40,
  stress: 30,
  stamina: 100,
  underwater: false,
  id: 142,
  job: { label: 'LSPD', get grade() { return t('hud.sample.grade') } },
  cash: 3120,
  bank: 1148930,
  black: 18400,
  compass: { get dir() { return t('hud.sample.compassDir') }, deg: 45 },
  street: 'Vinewood Boulevard',
  area: 'Hawick',
  postal: '7032',
  voice: {
    plugin: 'IN_INGAME_CHANNEL', range: 2, ranges: 3, meters: 8,
    talking: true, muted: false, radio: '12.5', radioTalking: false, megaphone: false,
  },
  weapon: { get label() { return t('hud.sample.weapon') }, clip: 12, reserve: 84 },
  veh: {
    type: 'car', driver: true, fuel: 64, engineOn: true, engineDamaged: true,
    lights: 1, locked: true, cruise: true, belt: false, indL: true, indR: false, maxSpeed: 300,
  },
  mech: {
    plate: 'LS 4821', km: 48213.4,
    wear: [
      { part: 'brakes', get label() { return t('hud.sample.brakes') }, percent: 22, state: 'crit' },
      { part: 'oil', get label() { return t('hud.sample.oil') }, percent: 41, state: 'warn' },
    ],
    inspection: { state: 'soon', days: 7 },
    nos: 72, antilag: true, drift: true, neon: false,
  },
  textui: { get text() { return t('hud.sample.textui') }, key: 'E' },
  aim: true,
  timer: [{
    id: 'sample', get label() { return t('hud.sample.timer') }, remaining: 94, paused: false,
    get warn() { return t('hud.sample.timerWarn') }, sample: true,
  }],
  progress: { get label() { return t('hud.sample.progress') }, duration: 10000, canCancel: true, style: 'bar', sample: true },
  announce: [
    { key: 'sample', get title() { return t('hud.sample.restartTitle') }, get text() { return t('hud.sample.restartText') }, duration: 8000, sample: true },
  ],
}

export const SAMPLE_DRIVE = { s: 87, r: 0.62, g: 4, alt: 2340 }

// A notification whose title and text are read from the texts when used.
function note(fields, name) {
  return {
    ...fields,
    get title() { return t('hud.sample.' + name + 'Title') },
    get text() { return t('hud.sample.' + name + 'Text') },
  }
}

export const SAMPLE_NOTES = [
  note({ key: 's1', kind: 'success', duration: 5000, sample: true }, 'transfer'),
  note({ key: 's2', kind: 'warning', duration: 5000, sample: true }, 'fuel'),
]

export const TEST_NOTES = [
  note({ kind: 'info' }, 'dispatch'),
  note({ kind: 'success' }, 'transfer'),
  note({ kind: 'warning' }, 'fuel'),
  note({ kind: 'error' }, 'noAccess'),
]

// Ad in edit mode, so it can be dragged into place.
export const SAMPLE_AD = {
  key: 'sad',
  get from() { return t('hud.sample.adFrom') },
  get title() { return t('hud.sample.adTitle') },
  get text() { return t('hud.sample.adText') },
  sample: true,
}
