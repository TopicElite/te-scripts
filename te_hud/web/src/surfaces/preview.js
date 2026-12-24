import { emitNui, isEnvBrowser, registerMock } from '../hooks/useNui'
import { t } from '../i18n'

/**
 * Browser preview of the surfaces (NUI contract, web/NUI-CONTRACT.md,
 * section 8).
 *
 *   ?surface=context | menu | input | alert | skill | radial
 *
 * The mock for the callback 'surface' plays the role of ox_lib: it closes
 * after an answer, opens submenus and goes back. Without it every window would
 * stay after the first click, because the surface deliberately does not close
 * itself (see Surfaces.jsx).
 *
 * Sample data with umlauts, long names and seven-digit amounts. None of it
 * runs in game. Built by functions, so the texts follow the language.
 */
const P = (key, vars) => t('surfaces.preview.' + key, vars)

function contexts() {
  return {
    garage: {
      title: P('garage.title'),
      canClose: true,
      options: [
        {
          key: 1,
          title: P('garage.takeOut'),
          description: P('garage.takeOutText'),
          icon: 'fa-solid fa-car',
          arrow: true,
          target: 'vehicles',
        },
        {
          key: 2,
          title: P('garage.car'),
          description: P('garage.carText'),
          icon: 'car',
          progress: 64,
          metadata: [
            { label: P('garage.plate'), value: 'LS 4821' },
            { label: P('garage.mileage'), value: P('garage.mileageValue') },
            { label: P('garage.fuel'), value: '64 %', progress: 64 },
            { label: P('garage.engine'), value: '38 %', progress: 38 },
            { label: P('garage.value'), value: P('garage.valueValue') },
          ],
        },
        {
          key: 3,
          title: P('garage.tow'),
          description: P('garage.towText'),
          icon: 'fa-solid fa-truck-pickup',
          metadata: { [P('garage.arrival')]: P('garage.arrivalValue'), [P('garage.payment')]: P('garage.paymentValue') },
        },
        {
          key: 4,
          title: P('garage.keys'),
          description: P('garage.keysText'),
          icon: 'fa-solid fa-key',
          disabled: true,
        },
        {
          key: 5,
          title: P('garage.spaces'),
          description: P('garage.spacesText'),
          readOnly: true,
          progress: 58,
        },
      ],
    },
    vehicles: {
      title: P('garage.takeOut'),
      canClose: true,
      menu: 'garage',
      options: [
        { key: 1, title: 'Übermacht Sentinel Classic', description: P('garage.fuelLine', { plate: 'LS 4821', fuel: 82 }), progress: 82 },
        { key: 2, title: 'Vapid Dominator GTX', description: P('garage.fuelLine', { plate: 'LS 12 345', fuel: 17 }), progress: 17 },
        { key: 3, title: 'Pfister Comet S2 Cabrio', description: P('garage.fuelLine', { plate: 'SA 90 210', fuel: 100 }), progress: 100 },
        { key: 4, title: 'Dinka Jester RR', description: P('garage.workshop'), disabled: true },
      ],
    },
  }
}

function samples() {
  return {
    menu: {
      title: P('menu.title'),
      position: 'top-left',
      canClose: true,
      startIndex: 1,
      items: [
        { label: P('garage.plate'), description: P('menu.plateText') },
        {
          label: P('menu.paint'),
          values: [
            { label: P('menu.paintMatte'), description: P('menu.paintMatteText') },
            { label: P('menu.paintPearl'), description: P('menu.paintPearlText') },
            { label: P('menu.paintGreen'), description: P('menu.paintGreenText') },
            P('menu.paintRed'),
          ],
          defaultIndex: 2,
        },
        { label: P('menu.rims'), values: [P('menu.stock'), P('menu.rimsSport'), P('menu.rimsOffroad'), P('menu.rimsOversize')], description: P('menu.rimsText') },
        { label: P('menu.xenon'), checked: true, description: P('menu.xenonText') },
        { label: P('menu.underglow'), checked: false },
        { label: P('menu.engine'), progress: 75, description: P('menu.engineText') },
        { label: P('menu.gearbox'), progress: 50 },
        { label: P('menu.brakes'), progress: 100 },
        { label: P('menu.lower'), description: P('menu.lowerText') },
        { label: P('menu.tint'), values: [P('menu.tintNone'), P('menu.tintLight'), P('menu.tintMedium'), P('menu.tintLimo')] },
        { label: P('menu.horn'), values: [P('menu.stock'), P('menu.hornTruck'), P('menu.hornTwoTone')] },
        { label: P('menu.quote'), description: P('menu.quoteText') },
      ],
    },
    input: {
      heading: P('input.heading'),
      allowCancel: true,
      rows: [
        { type: 'input', label: P('input.recipient'), default: P('input.recipientValue'), required: true },
        {
          type: 'number',
          label: P('input.amount'),
          description: P('input.amountText'),
          default: 1250000,
          min: 1,
          max: 2500000,
          required: true,
        },
        {
          type: 'select',
          label: P('input.reason'),
          required: true,
          searchable: true,
          clearable: true,
          options: [
            { value: 'repair', label: P('input.reasonRepair') },
            { value: 'paint', label: P('menu.paint') },
            { value: 'tow', label: P('input.reasonTow') },
            { value: 'inspect', label: P('input.reasonInspect') },
            { value: 'other', label: P('input.reasonOther') },
          ],
          default: 'repair',
        },
        {
          type: 'multi-select',
          label: P('input.payment'),
          options: [
            { value: 'cash', label: P('input.paymentCash') },
            { value: 'bank', label: P('input.paymentBank') },
            { value: 'company', label: P('input.paymentCompany') },
          ],
          default: ['bank', 'company'],
        },
        { type: 'date', label: P('input.due'), default: '2026-10-22' },
        { type: 'date-range', label: P('input.period'), default: ['2026-10-01', '2026-10-08'] },
        { type: 'time', label: P('input.pickup'), default: '18:30' },
        { type: 'slider', label: P('input.discount'), min: 0, max: 50, step: 5, default: 10 },
        { type: 'color', label: P('input.marker'), default: '#d4a149' },
        { type: 'textarea', label: P('input.note'), placeholder: P('input.notePlaceholder'), autosize: true, min: 2, max: 5 },
        { type: 'input', label: P('input.pin'), password: true, placeholder: P('input.pinPlaceholder') },
        { type: 'checkbox', label: P('input.deliver'), checked: true },
      ],
    },
    alert: {
      header: P('alert.header'),
      content: [
        P('alert.line1'),
        '',
        '- ' + P('alert.line2'),
        '- ' + P('alert.line3'),
        '- ' + P('alert.line4'),
        '',
        P('alert.line5'),
      ].join('\n'),
      centered: true,
      cancel: true,
      labels: { confirm: P('alert.confirm'), cancel: P('alert.cancel') },
    },
    skill: {
      difficulty: ['easy', 'medium', { areaSize: 35, speedMultiplier: 1.2 }],
      inputs: ['w', 'a', 's', 'd'],
    },
  }
}

function radials() {
  return {
    // Like te_hud's radial menu (client/radial/items.lua) plus a job menu on duty.
    root: {
      sub: false,
      option: false,
      title: t('surfaces.radial.title'),
      items: [
        { label: P('radial.interact'), icon: 'person', description: P('radial.interactText'), menu: true, target: 'hud' },
        { label: P('radial.carry'), icon: 'hand-holding', description: P('radial.carryText') },
        { label: P('radial.photo'), icon: 'camera', description: P('radial.photoText') },
        { label: 'HUD', icon: 'desktop', description: P('radial.hudText'), menu: true, target: 'hud' },
        { label: P('radial.settings'), icon: 'gear', description: P('radial.settingsText'), menu: true, target: 'hud' },
        { label: P('radial.dispatch'), icon: 'fa-solid fa-shield-halved', description: P('radial.dispatchText'), menu: true, target: 'hud' },
      ],
    },
    hud: {
      sub: true,
      option: false,
      title: 'HUD',
      items: [
        { label: P('radial.hudToggle'), icon: 'eye', description: P('radial.hudToggleText') },
        { label: P('radial.cinema'), icon: 'film', description: P('radial.cinemaText') },
        { label: P('radial.settings'), icon: 'gear', description: P('radial.hudSettingsText') },
      ],
    },
  }
}

let counter = 0
let radial = 'root'
let context = 'garage'

function show(name, props) {
  counter += 1
  emitNui('surface', { name, open: true, id: counter, props })
}

function hide(name) {
  emitNui('surface', { name, open: false })
}

function onSurface({ name, event, value }) {
  // eslint-disable-next-line no-console
  console.info('[surface]', name, event, value)

  if (name === 'context') {
    if (event === 'close') hide(name)
    if (event === 'back') {
      context = contexts()[context].menu || context
      show(name, contexts()[context])
    }
    if (event === 'select') {
      const option = contexts()[context].options.find((entry) => entry.key === value)
      if (option && option.target) {
        context = option.target
        show(name, contexts()[context])
      } else {
        hide(name)
      }
    }
  } else if (name === 'menu') {
    if (event === 'close' || event === 'confirm') hide(name)
  } else if (name === 'radial') {
    if (event === 'close') hide(name)

    // Like ox_lib: first closed, 100 ms later the new content.
    const swap = (target) => {
      radial = target
      hide(name)
      setTimeout(() => show(name, radials()[target]), 100)
    }

    if (event === 'back') swap('root')
    if (event === 'click') {
      const item = radials()[radial].items[value]
      if (item && item.target) swap(item.target)
      else hide(name)
    }
  } else {
    hide(name)
  }

  return { ok: true }
}

let mounted = false

export function mountPreview() {
  if (!isEnvBrowser() || mounted) return
  mounted = true

  registerMock('surface', onSurface)

  const wanted = new URLSearchParams(window.location.search).get('surface')
  if (!wanted) return

  if (wanted === 'context') show('context', contexts().garage)
  else if (wanted === 'radial') show('radial', radials().root)
  else if (samples()[wanted]) show(wanted, samples()[wanted])
}
