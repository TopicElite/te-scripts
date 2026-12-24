import { emitNui, registerMock } from '../hooks/useNui'
import { applyPreset } from '../hud/layoutModel'
import { layoutStore } from '../store/layout'
import { t } from '../i18n'

/**
 * Browser preview (NUI contract, web/NUI-CONTRACT.md, section 8): plays Lua.
 *
 * Runs only without the game. Answers the HUD's callbacks, fills the state
 * with sample data and simulates a drive - with the same messages Lua would
 * send, so the path through bridge.js and drive.js is the same as in game.
 *
 * Address bar:
 *   ?edit                 edit mode
 *   ?preset=edge          a preset (classic, strip, edge, round, minimal, police)
 *   ?admin                the admin part of the presets (file route, actions answered here)
 *   ?veh=bike             foot, car, bike, bicycle, boat, plane, heli
 *   ?passenger            as passenger
 *   ?voice=NOT_CONNECTED  state of the voice plugin
 *   ?progress=circle      progress (bar, circle)
 *   ?scene=day            light scene
 *   ?cinema, ?hidden      cinema mode, HUD off
 *   ?fresh                ignore the saved layout
 *   ?lang=de              language of the interface (en, de; default en)
 *   ?chat                 chat with sample lines and the input open (T opens it again)
 *
 * In the console: tehud.emit('notify', { text: 'Hello', kind: 'success' }),
 *   tehud.state({ thirst: 5 }), tehud.layout(), await tehud.sizes()
 *
 * The surfaces (?surface=…) have their own mocks in src/surfaces.
 */
const STORE_KEY = 'te_hud-layout'
const query = new URLSearchParams(window.location.search)

function saved() {
  if (query.has('fresh') || query.has('preset')) return false
  try {
    return window.localStorage.getItem(STORE_KEY) || false
  } catch (e) {
    return false
  }
}

const VEHICLES = {
  car: { type: 'car', belt: false, maxSpeed: 300 },
  bike: { type: 'bike', maxSpeed: 300 },
  bicycle: { type: 'bicycle', maxSpeed: 60 },
  boat: { type: 'boat', maxSpeed: 90 },
  plane: { type: 'plane', maxSpeed: 320 },
  heli: { type: 'heli', maxSpeed: 180 },
}

function vehicleState() {
  const base = VEHICLES[query.get('veh') || 'car']
  if (!base) return false
  return {
    driver: !query.has('passenger'), fuel: 64, engineOn: true, engineDamaged: false,
    lights: 1, locked: false, cruise: false, indL: false, indR: false, ...base,
  }
}

function fullState() {
  const veh = vehicleState()
  const road = veh && (veh.type === 'car' || veh.type === 'bike')
  return {
    visible: !query.has('hidden'),
    cinema: query.has('cinema'),
    health: 86, armor: 40, hunger: 62, thirst: 28, drunk: 15, stamina: 100, underwater: false,
    id: 142,
    job: { label: 'LSPD', grade: t('app.mock.grade') },
    cash: 3120, bank: 1148930, black: 18400,
    compass: { dir: t('app.mock.compassNe'), deg: 45 },
    street: 'Vinewood Boulevard', area: 'Hawick', postal: '7032',
    voice: {
      plugin: query.get('voice') || 'IN_INGAME_CHANNEL', range: 2, ranges: 3, meters: 8,
      talking: false, muted: false, radio: '12.5', radioTalking: false, megaphone: false,
      supports: { plugin: true },
    },
    weapon: { label: t('app.mock.weapon'), clip: 12, reserve: 84 },
    veh,
    mech: road
      ? {
          plate: 'LS 4821', km: 48213.4,
          wear: [
            { part: 'brakes', label: t('app.mock.brakes'), percent: 22, state: 'crit' },
            { part: 'oil', label: t('app.mock.oil'), percent: 41, state: 'warn' },
          ],
          inspection: { state: 'soon', days: 7 },
          nos: 72, antilag: true, drift: false, neon: false,
        }
      : false,
    ext: {
    },
  }
}

// Drive as in the approved preview: speed swings, gear and rpm follow.
// 15 messages per second, the interface smooths in between.
function startDrive(veh) {
  if (!veh) return
  const t0 = performance.now()
  const top = veh.maxSpeed * 0.68
  const gears = veh.type === 'car' || veh.type === 'bike'
  let fuelSent = 64

  setInterval(() => {
    const t = (performance.now() - t0) / 1000
    const s = Math.max(0, top / 2 + (top / 2) * Math.sin(t * 0.45 - 1.2) + 4)
    const span = top / 5.4
    const msg = { s, r: Math.min(1, 0.22 + ((s % span) / span) * 0.72) }
    if (gears) msg.g = Math.min(6, 1 + Math.floor(s / span))
    if (veh.type === 'plane' || veh.type === 'heli') msg.alt = 2340 + 400 * Math.sin(t * 0.2)
    emitNui('veh', msg)

    // Fuel is a slow value and comes through the state.
    const fuel = Math.max(5, Math.round(64 - t * 0.2))
    if (fuel !== fuelSent) {
      fuelSent = fuel
      emitNui('state', { data: { veh: { ...veh, fuel } } })
    }
  }, 66)
}

// The server side of the presets for the preview, a short copy of server/layouts.lua (file route): the shipped
// presets, one layer over them with an own preset, and the actions of an admin.
const SHIPPED_IDS = ['classic', 'strip', 'edge', 'round', 'minimal']
const mockLayer = {
  presets: [{ id: 'police', label: 'Police', layout: { v: 2, preset: 'edge', g: { font: 'oswald' }, w: { speedo: { ax: 'r', ay: 'b', x: 24, y: 24, color: '#3d7bff' } } } }],
  default: false,
}

function mockList() {
  const list = SHIPPED_IDS.map((id) => ({ id, shipped: true, changed: false, layout: { v: 2, preset: id } }))
  mockLayer.presets.forEach((entry) => {
    const below = list.find((item) => item.id === entry.id)
    if (below) Object.assign(below, entry.hidden ? { hidden: true } : { label: entry.label || below.label, layout: entry.layout || below.layout, hidden: false }, { changed: true })
    else if (!entry.hidden) list.push({ ...entry, shipped: false, changed: false })
  })
  return list.filter((item) => !item.hidden)
}

function mockDefault(list) {
  const want = mockLayer.default && mockLayer.default.use
  if (want && list.some((item) => item.id === want)) return { use: want }
  return { use: list.some((item) => item.id === 'strip') ? 'strip' : list[0].id }
}

function mockPresets() {
  const list = mockList()
  return { presets: list, default: mockDefault(list), admin: query.has('admin'), store: 'file' }
}

function mockAction(op, body) {
  const list = mockList()
  const at = mockLayer.presets.findIndex((entry) => entry.id === body.id)
  const shown = list.find((item) => item.id === body.id)
  const shipped = SHIPPED_IDS.indexOf(body.id) >= 0
  if (op === 'save') {
    const id = String(body.label).toLowerCase().replace(/\s+/g, '_').replace(/[^\w-]/g, '') || 'preset'
    const free = SHIPPED_IDS.indexOf(id) >= 0 ? id + '_server' : id
    mockLayer.presets = mockLayer.presets.filter((entry) => entry.id !== free).concat({ id: free, label: body.label, layout: JSON.parse(body.layout) })
    return { code: 'saved', id: free }
  }
  if (!shown && op !== 'reset') return { code: 'notFound' }
  if (op === 'update') {
    const entry = at >= 0 ? { ...mockLayer.presets[at] } : { id: body.id }
    if (body.label) entry.label = body.label
    if (body.layout) entry.layout = JSON.parse(body.layout)
    if (at >= 0) mockLayer.presets[at] = entry
    else mockLayer.presets.push(entry)
    return { code: 'saved', id: body.id }
  }
  if (op === 'default') {
    mockLayer.default = { use: body.id }
    return { code: 'defaultSet' }
  }
  if (op === 'delete') {
    if (list.length <= 1) return { code: 'lastPreset' }
    if (mockDefault(list).use === body.id) {
      if (!body.default || body.default === body.id) return { code: 'isDefault' }
      mockLayer.default = { use: body.default }
    }
    if (shipped) {
      if (at >= 0) mockLayer.presets[at] = { id: body.id, hidden: true }
      else mockLayer.presets.push({ id: body.id, hidden: true })
    } else if (at >= 0) mockLayer.presets.splice(at, 1)
    return { code: 'deleted' }
  }
  if (op === 'reset') {
    if (!shipped || at < 0) return { code: 'notFound' }
    mockLayer.presets.splice(at, 1)
    return { code: 'reset' }
  }
  return { code: 'invalid' }
}

export function startMock() {
  registerMock('ready', () => {
    // Lua sends the full state after `ready` has been answered.
    setTimeout(afterReady, 0)
    // ?admin shows the admin part of the server presets (file route: answers with a config.lua snippet).
    const presets = mockPresets()
    return { ok: true, layout: saved(), presets, config: { currency: '', locale: query.get('lang') || 'en',
      // ?date=MM/DD/YYYY and ?time=h:mm A: the patterns Lua resolves from Config.Date
      datePattern: query.get('date') || 'YYYY-MM-DD', timePattern: query.get('time') || 'HH:mm', serverName: 'TE SERVER', speedUnit: 'kmh', disabled: ['stress'],
      chat: { on: true, maxLength: 256, maxMessages: 100, fadeSeconds: 10, timestamps: query.has('timestamps') } } }
  })

  registerMock('saveLayout', (body) => {
    try {
      window.localStorage.setItem(STORE_KEY, body.layout)
    } catch (e) {
      // private mode: then without saving
    }
    console.info('[te_hud mock] saveLayout', body.settings)
    return { ok: true }
  })

  const presetAnswer = (op) => (body) => {
    const result = mockAction(op === 'save' && body.id ? 'update' : op, body || {})
    const ok = ['saved', 'defaultSet', 'deleted', 'reset'].indexOf(result.code) >= 0
    setTimeout(() => {
      if (ok) emitNui('presets', mockPresets())
      emitNui('presetResult', { ok, message: result.code, id: result.id,
        snippet: ok ? '    Presets = { ' + mockLayer.presets.map((entry) => "{ id = '" + entry.id + "', ... }").join(', ') + ' },\n    Default = '
          + (mockLayer.default ? "{ use = '" + mockLayer.default.use + "' }" : '{}') + ',\n' : undefined })
    }, 200)
    return { ok: true }
  }
  registerMock('savePreset', presetAnswer('save'))
  registerMock('renamePreset', presetAnswer('update'))
  registerMock('setDefault', presetAnswer('default'))
  registerMock('deletePreset', presetAnswer('delete'))
  registerMock('resetPreset', presetAnswer('reset'))

  registerMock('settings', (body) => {
    console.info('[te_hud mock] settings', body.settings)
    return { ok: true }
  })

  registerMock('closeEdit', () => {
    emitNui('edit', { open: false })
    return { ok: true }
  })

  // Lua would run commands or send the line to the server; here it comes straight back.
  registerMock('chatSend', (body) => {
    const text = String((body && body.text) || '')
    if (text) emitNui('chat', { op: 'message', message: text.charAt(0) === '/' ? { args: [text], templateId: 'te:system' } : { args: [t('chat.sample.name1'), text] } })
    return { ok: true }
  })
  registerMock('chatClose', () => ({ ok: true }))
  window.addEventListener('keydown', (e) => {
    if (e.key === 't' && document.activeElement === document.body) emitNui('chat', { op: 'open' })
  })

  window.tehud = { emit: emitNui, state: (data) => emitNui('state', { data }), layout: () => layoutStore.get(), sizes: measureSizes }
}

// Size of every display at 100 % per shipped preset, for test/overlap.test.js.
async function measureSizes() {
  const out = {}
  for (const key of ['classic', 'strip', 'edge', 'round', 'minimal']) {
    applyPreset(key)
    await new Promise((done) => setTimeout(done, 500))
    out[key] = {}
    document.querySelectorAll('[data-id]').forEach((el) => {
      out[key][el.dataset.id] = [el.offsetWidth, el.offsetHeight]
    })
  }
  return out
}

function afterReady() {
  if (query.get('scene') === 'day') document.documentElement.setAttribute('data-scene', 'day')

  const preset = query.get('preset')
  if (preset) applyPreset(preset)

  const state = fullState()
  emitNui('state', { data: state })
  startDrive(state.veh)

  emitNui('notify', { id: 'transfer', kind: 'success', title: t('app.mock.transferTitle'), text: t('app.mock.transferText'), duration: 12000 })
  emitNui('notify', { kind: 'warning', title: t('app.mock.fuelTitle'), text: t('app.mock.fuelText'), duration: 9000 })
  emitNui('textui', { text: t('app.mock.garage'), key: 'E' })
  if (query.has('progress')) {
    emitNui('progress', { label: t('app.mock.tyres'), duration: 10000, canCancel: true, style: query.get('progress') || 'bar' })
  }
  if (query.has('announce')) {
    emitNui('announce', { title: t('app.mock.restartTitle'), text: t('app.mock.restartText'), duration: 12000 })
  }
  if (query.has('chat')) {
    emitNui('chat', {
      op: 'sync',
      config: { on: true, maxLength: 256, maxMessages: 100, fadeSeconds: 10, timestamps: query.has('timestamps') },
      suggestions: [
        { name: '/me', help: 'Describe what your character does', params: [{ name: 'text', help: 'What to say' }] },
        { name: '/tp', help: 'Teleport', params: [{ name: 'x', help: 'X' }, { name: 'y', help: 'Y' }, { name: 'z', help: 'Z' }] },
      ],
      templates: {},
      commands: ['/hud', '/hudmenu', '/cinema', '/me', '/medic', '/e', '/emote'],
    })
    emitNui('chat', { op: 'message', message: { args: ['Server', '^2Welcome^r to the ^*preview^r.'] } })
    emitNui('chat', { op: 'message', message: { args: ['Alex Moreno', 'Line one\nline two'], multiline: true, color: [111, 199, 220] } })
    emitNui('chat', { op: 'message', message: { args: ['Sam Carter', '<b>not bold</b>'], tag: 'OOC', tagColor: [160, 160, 160] } })
    emitNui('chat', { op: 'open' })
  }
  if (query.has('edit')) emitNui('edit', { open: true })
}
