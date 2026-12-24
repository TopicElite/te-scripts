export const mockWorkshop = {
  id: 'bennys',
  label: "Benny's Original Motor Works",
  kind: 'legal',
}

function step(service, label, state, station, variant) {
  return { service, label, state, station, variant, parts: null, duration: 20000 }
}

export const mockOrders = [
  {
    id: 1041,
    workshop: 'bennys',
    plate: 'TE 4711',
    customerName: 'Marco Bellini',
    vehicleLabel: 'Sultan RS',
    type: 'tuning',
    state: 'working',
    price: 84500,
    deposit: 12400,
    billed_amount: 0,
    custody: 0,
    created_at: '2026-08-04 19:40:00',
    mechanic: 'char1:lena',
    mechanicName: 'Lena Vogt',
    steps: [
      step('primary', 'Paint job', 'done', 'paintbooth', '#1B4D3E'),
      step('wheels', 'Rims', 'done', 'lift', 'Variant 7'),
      step('suspension', 'Suspension', 'active', 'lift', 'Variant 3'),
      step('spoiler', 'Spoiler', 'blocked', null, 'Variant 2'),
      step('exhaust', 'Exhaust', 'pending', 'lift', 'Variant 4'),
    ],
  },
  {
    id: 1042,
    workshop: 'bennys',
    plate: 'TE 8823',
    customerName: 'Sofia Ricci',
    vehicleLabel: 'Elegy Retro',
    type: 'repair',
    state: 'open',
    price: 18200,
    deposit: 0,
    billed_amount: 0,
    custody: 0,
    created_at: '2026-08-04 20:05:00',
    mechanicName: null,
    steps: [
      step('body', 'Straighten body', 'pending', 'lift'),
      step('window', 'Replace window', 'pending', null),
      step('tire', 'Change tyres', 'pending', 'lift'),
    ],
  },
  {
    id: 1043,
    workshop: 'bennys',
    plate: 'TE 1290',
    customerName: 'Tomasz Nowak',
    vehicleLabel: 'Kamacho',
    type: 'service',
    state: 'accepted',
    price: 9800,
    deposit: 2000,
    billed_amount: 0,
    custody: 1,
    custody_since: '2026-08-03 22:15:00',
    created_at: '2026-08-03 22:10:00',
    mechanic: 'char1:lena',
    mechanicName: 'Lena Vogt',
    steps: [
      step('oil', 'Oil change', 'pending', 'lift'),
      step('filter', 'Filter change', 'pending', null),
      step('brakes', 'Replace brake pads', 'pending', 'lift'),
    ],
  },
]

export const mockMissingParts = {
  mech_bodykit: 1,
}

// Lets the tile layout and the variant controls be checked with "npm run dev"
// in a plain browser - open the page with ?catalog appended.
function offer(id, label, price, available = true) {
  return { id, label, price, available, station: null, reason: null, needsVariant: true }
}

// A service without variants - oil change, wash, sealant. The catalog hides
// everything that says 'needsVariant' and has no variants; without this
// second builder the new categories would have stayed invisible.
function plain(id, label, price) {
  return { id, label, price, available: true, station: null, reason: null, needsVariant: false }
}

export const mockCatalog = {
  plate: 'YCD6LCMI',
  workshop: mockWorkshop,
  catalog: {
    cosmetic: [
      offer('aerials', 'Aerial', 1500),
      offer('dialdesign', 'Dials', 3500),
      offer('exhaust', 'Exhaust', 8000),
      offer('roof', 'Roof', 8500),
      offer('struts', 'Strut brace', 7000),
      offer('wheels', 'Rims', 12000),
      offer('windows', 'Window tint', 3500),
      offer('livery', 'Livery', 8000),
      offer('frontbumper', 'Front bumper', 7500),
      offer('horn', 'Horn', 2500),
      offer('hydraulics', 'Hydraulics', 25000),
      offer('spoiler', 'Spoiler', 6000),
    ],
    paint: [
      offer('primary', 'Paint job', 15000),
      offer('custom_rgb', 'Custom colour (hex code)', 22000),
      offer('tiresmoke', 'Tyre smoke colour', 8000),
    ],
    // All six categories, even though two entries each would do: with only
    // two tabs the preview does not show that the tab row has to wrap in the
    // narrow column - exactly what showed up in game and not here.
    performance: [
      plain('engine', 'Engine', 45000),
      plain('brakes', 'Brakes', 18000),
      plain('turbo', 'Turbo', 62000),
    ],
    maintenance: [
      plain('oil', 'Oil change', 1200),
      plain('filter', 'Filter change', 900),
      plain('inspection', 'Vehicle inspection', 3500),
    ],
    special: [
      plain('wax', 'Wax sealant', 4500),
      plain('sealing', 'Ceramic sealant', 12000),
      plain('clean', 'Car wash', 800),
    ],
    illegal: [
      plain('nos', 'Nitrous injection', 85000),
      plain('stancer', 'Suspension kit', 40000),
    ],
  },
  variants: {
    aerials: { kind: 'mod', count: 3, labels: ['Short', 'Sport', 'Long'] },
    dialdesign: { kind: 'mod', count: 5, labels: ['White', 'Red', 'Blue', 'Green', 'Orange'] },
    exhaust: { kind: 'mod', count: 8, labels: [] },
    roof: { kind: 'mod', count: 4, labels: [] },
    struts: { kind: 'mod', count: 2, labels: [] },
    spoiler: { kind: 'mod', count: 12, labels: [] },
    frontbumper: { kind: 'mod', count: 6, labels: [] },
    horn: {
      kind: 'mod',
      count: 6,
      labels: ['Classic', 'Truck', 'Police', 'Clown', 'Musical', 'Sad trombone'],
    },
    windows: {
      kind: 'tint',
      count: 6,
      labels: ['None', 'Mirrored', 'Light', 'Medium', 'Dark', 'Black'],
    },
    livery: { kind: 'livery', count: 4, labels: [] },
    wheels: {
      kind: 'wheels',
      groups: [
        { wheelType: 0, label: 'Sport', count: 26 },
        { wheelType: 4, label: 'Offroad', count: 18 },
        { wheelType: 7, label: 'High End', count: 21 },
      ],
    },
    primary: { kind: 'color', count: 160, rgbOnly: false },
    custom_rgb: { kind: 'color', count: 0, rgbOnly: true },
    tiresmoke: { kind: 'color', count: 0, rgbOnly: true },
  },
}

export const mockColleagues = [
  { source: 12, name: 'Jonas Weber', grade: 'Master', distance: 4 },
  { source: 18, name: 'Aylin Kaya', grade: 'Mechanic', distance: 11 },
]

export const mockStorage = {
  balance: 184000,
  pending: [
    { id: 7, items: { mech_tire: 20 }, cost: 7200, ready: true },
    { id: 8, items: { mech_paint: 10, mech_clearcoat: 5 }, cost: 11000, ready: false },
  ],
  stock: {
    tires: [
      { item: 'mech_tire', label: 'Tyres', count: 14, minStock: 8, low: false },
      { item: 'mech_rim', label: 'Rim', count: 2, minStock: 4, low: true },
    ],
    body: [
      { item: 'mech_bodykit', label: 'Body kit part', count: 0, minStock: 2, low: true },
      { item: 'mech_window', label: 'Window', count: 6, minStock: 4, low: false },
    ],
    engine: [
      { item: 'mech_oil', label: 'Engine oil', count: 22, minStock: 10, low: false },
    ],
    paint: [
      { item: 'mech_paint', label: 'Paint', count: 9, minStock: 6, low: false },
    ],
  },
}

export const mockServiceBook = {
  mileage: 47320000,
  mileageGap: 12000,
  inspection: {
    valid: true,
    until_: '2026-09-14 18:20:00',
    days: 26,
    expiringSoon: false,
  },
  due: [
    { part: 'oil', label: 'Engine oil', percent: 92 },
    { part: 'brakes', label: 'Brake pads', percent: 71 },
  ],
  service: [
    { part: 'oil', label: 'Engine oil', percent: 92, state: 'critical' },
    { part: 'brakes', label: 'Brake pads', percent: 71, state: 'worn' },
    { part: 'filter', label: 'Filter', percent: 44, state: 'optimal' },
    { part: 'tires', label: 'Tyres', percent: 18, state: 'optimal' },
  ],
  core: [
    { part: 'engine', label: 'Engine', percent: 22, state: 'optimal' },
    { part: 'battery', label: 'Battery', percent: 64, state: 'worn' },
  ],
  log: [
    { at: '2026-08-02 14:11:00', km: 42100, parts: ['oil', 'filter'] },
    { at: '2026-06-19 09:40:00', km: 35800, parts: 'brakes' },
  ],
}

// Agreed discounts. Two cases that have to differ: a contract with a faction
// for its fleet and one with a player for his private car.
export const mockDiscounts = [
  { id: 1, kind: 'job', target: 'police', scope: 'fleet', percent: 20, note: 'Framework contract patrol cars' },
  { id: 2, kind: 'player', target: 'Marco Bellini', scope: 'private', percent: 10, note: 'Regular customer' },
]

// Result of reading out the faults. On the left the damage that goes into
// the estimate anyway; on the right core and wear parts the mechanic can add
// ('optional', split by 'group').
export const mockDiagnosis = {
  plate: 'TE 4711',
  total: 14250,
  services: ['engine', 'window', 'window'],
  faults: [
    { id: 'engine', service: 'engine', label: 'Engine', severity: 'critical', percent: 92, price: 12000, units: 1 },
    { id: 'window', service: 'window', label: 'Windows', severity: 'minor', count: 2, price: 2250, units: 2 },
    { id: 'engine_core', service: 'engine', label: 'Engine', severity: 'minor', percent: 68, price: 12000, units: 1, optional: true, group: 'core' },
    { id: 'radiator', service: 'radiator', label: 'Radiator', percent: 41, price: 5200, units: 1, optional: true, group: 'core' },
    { id: 'battery', service: 'battery', label: 'Battery', percent: 18, price: 1400, units: 1, optional: true, group: 'core' },
    { id: 'due_oil', service: 'oil', label: 'Engine oil', severity: 'major', percent: 118, price: 2500, units: 1, optional: true, group: 'service' },
    { id: 'due_brakes', group: 'service', service: 'brakes', label: 'Brake pads', severity: 'minor', percent: 72, price: 3200, units: 1, optional: true },
    { id: 'due_sparkplug', group: 'service', service: 'sparkplug', label: 'Spark plugs', severity: 'minor', percent: 64, price: 1800, units: 1, optional: true },
    { id: 'due_tires', group: 'service', service: 'tires', label: 'Tyres', percent: 31, price: 4800, units: 1, optional: true },
    { id: 'due_clutch', group: 'service', service: 'clutch', label: 'Clutch', percent: 12, price: 6500, units: 1, optional: true },
  ],
}

// The vehicle controls at the wheel. A car with everything the bar can show
// - doors, windows, seats and the tuning drawer.
export const mockVehicleMenu = {
  engineOn: true,
  engineKey: 'G',
  lightsOn: false,
  indicators: { left: false, right: true },
  doors: [
    { index: 0, label: 'Door front left', open: true },
    { index: 1, label: 'Door front right', open: false },
    { index: 2, label: 'Door rear left', open: false },
    { index: 3, label: 'Door rear right', open: false },
  ],
  windows: [
    { index: 0, label: 'Window front left', open: true },
    { index: 1, label: 'Window front right', open: false },
  ],
  seats: [
    { index: -1, label: 'Driver', current: true },
    { index: 0, label: 'Passenger', occupied: false },
    { index: 1, label: 'Rear left', occupied: true },
  ],
  hood: { open: false },
  trunk: { open: true },
  condition: { engine: 74, body: 41, fuel: 18 },
  controlUnitRequired: true,
  canTune: true,
  driftKey: 'Shift',
  isDriver: true,
  neonAnimations: [
    { id: 'blink', label: 'Blink' },
    { id: 'sides', label: 'Sides and ends' },
    { id: 'chase', label: 'Chaser' },
    { id: 'heartbeat', label: 'Heartbeat' },
  ],
  neonAnimation: null,
  neonPatterns: {
    slots: ['5', '6', '7', '8'],
    maxSteps: 24,
    durationMs: { min: 50, max: 5000, default: 400 },
    pauseMs: { min: 0, max: 5000, default: 0 },
  },
  // As from Config.XenonStandard and Config.ColorPresets.xenon.
  xenonColors: [
    { index: 255, label: 'Standard', rgb: { r: 214, g: 226, b: 255 } },
    { index: 0, label: 'White', rgb: { r: 245, g: 247, b: 255 } },
    { index: 1, label: 'Blue', rgb: { r: 30, g: 99, b: 255 } },
    { index: 2, label: 'Electric blue', rgb: { r: 47, g: 210, b: 255 } },
    { index: 3, label: 'Mint green', rgb: { r: 77, g: 255, b: 195 } },
    { index: 4, label: 'Lime green', rgb: { r: 156, g: 255, b: 61 } },
    { index: 5, label: 'Yellow', rgb: { r: 255, g: 226, b: 77 } },
    { index: 6, label: 'Golden yellow', rgb: { r: 255, g: 176, b: 32 } },
    { index: 7, label: 'Orange', rgb: { r: 255, g: 122, b: 31 } },
    { index: 8, label: 'Red', rgb: { r: 255, g: 42, b: 31 } },
    { index: 9, label: 'Rose', rgb: { r: 255, g: 143, b: 184 } },
    { index: 10, label: 'Pink', rgb: { r: 255, g: 47, b: 168 } },
    { index: 11, label: 'Violet', rgb: { r: 166, g: 77, b: 255 } },
    { index: 12, label: 'Blacklight', rgb: { r: 107, g: 59, b: 255 } },
  ],
  tuning: {
    rgb: true,
    rgb_state: {
      enabled: true,
      color: { r: 120, g: 255, b: 86 },
      zones: { left: true, right: true, front: false, rear: false },
    },
    rgb_profiles: {
      active: 1,
      profiles: {
        1: { label: 'Leaf green', color: { r: 120, g: 255, b: 86 } },
        2: { label: 'Colour 2', color: { r: 255, g: 255, b: 255 } },
        3: { label: 'Colour 3', color: { r: 255, g: 255, b: 255 } },
        4: { label: 'Colour 4', color: { r: 255, g: 255, b: 255 } },
      },
      // A pattern in the older tuner format.
      custom_presets: {
        5: {
          label: 'Pattern 5',
          steps: [
            { color: { r: 0, g: 255, b: 100 }, zones: { left: false, right: false, front: true, rear: false }, durationMs: 400, pauseMs: 100 },
            { color: { r: 140, g: 0, b: 255 }, zones: { left: true, right: true, front: false, rear: false }, durationMs: 250, pauseMs: 0 },
            { color: { r: 255, g: 0, b: 190 }, zones: { left: false, right: false, front: false, rear: true }, durationMs: 1200, pauseMs: 350 },
          ],
        },
      },
    },
    xenon_state: { installed: true, enabled: true, color: 2 },
    antilag: true,
    antilag_enabled: false,
    nos: true,
    nos_level: 62,
    stancer: true,
    esp: true,
  },
}

// The suspension editor with all three services unlocked.
export const mockTuneEditor = {
  mode: 'stancer',
  unlocked: { height: true, offsets: true, camber: true, wheels: true },
  limits: {
    height: { min: -0.15, max: 0.15 },
    wheelOffset: { min: -1.2, max: 1.2 },
    wheelRotation: { min: -0.3, max: 0.3 },
    wheelWidth: { min: 0.5, max: 1.6 },
    wheelSize: { min: 0.5, max: 1.6 },
  },
  stancer: {
    height: 0.04,
    wheeloffsetfront: { 1: 0.06 },
    wheeloffsetrear: { 3: 0.09 },
    wheelrotationfront: { 0: -0.12 },
    wheelrotationrear: { 2: -0.08 },
    wheelwidth: 1.05,
    wheelsize: 1.1,
  },
  wheels: 'stock',
}

// The other editors - ?editor=exhaust, ?editor=purge, ?editor=burst.
export const mockPointEditor = {
  mode: 'exhaust',
  selected: 1,
  maxPoints: 16,
  bounds: {
    x: { min: -1.5, max: 1.5 },
    y: { min: -2.9, max: 2.8 },
    z: { min: -1.1, max: 1.3 },
    rot: { min: -180, max: 180 },
  },
  offsets: [
    { x: -0.43, y: -2.31, z: -0.52, rotX: 0, rotY: 0 },
    { x: 0.43, y: -2.31, z: -0.52, rotX: 0, rotY: 0 },
  ],
}

export const mockBurstEditor = {
  mode: 'burst',
  limits: {
    pops: { min: 2, max: 10 },
    delay: { min: 140, max: 350 },
    jitter: { min: 0.85, max: 2 },
    rpm: { min: 0.1, max: 1 },
  },
  burst: {
    MinPops: 2, MaxPops: 6, MinDelayMs: 140, MaxDelayMs: 220,
    ScaleJitterMin: 1.4, ScaleJitterMax: 2, MinRPM: 0.46, MaxRPM: 0.98,
  },
}

// The custody lot from the customer's view - ?custody. Three vehicles: one
// done, one halfway, one not started yet.
export const mockCustody = {
  workshop: 'Peters Auto Repair',
  orders: [
    { id: 1042, plate: 'TE 12 345', vehicle: 'Sultan RS', done: 4, total: 4, due: 3150 },
    { id: 1043, plate: 'ABD 111', vehicle: 'Furia', done: 2, total: 5, unagreed: true },
    { id: 1044, plate: 'DEMO01', vehicle: 'Peyote', done: 0, total: 3 },
  ],
}

// The tow flow. Only for the preview in the browser (?tow, ?tow=move and the
// 'Towing' tab in the tablet) - in game everything comes from Lua.
export const mockTows = [
  { plate: 'TE 44 821', customer: 'Lena Marquardt', distance: 412, waited: 3, phone: '555-0142', mine: false },
  { plate: 'DEMO01', customer: 'Sven Kaltenbach', distance: 1870, waited: 11, phone: null, mine: false },
  { plate: 'DEMO02', customer: 'Mara Lindner', distance: 940, waited: 6, phone: null, mine: false, colleague: 'Tom Berger' },
]

export const mockTowCall = {
  mode: 'call',
  plate: 'TE 44 821',
  fee: 1500,
  share: { name: 'Lena Marquardt', phone: '555-0142' },
  workshops: [
    { id: 'bennys', label: "Benny's Original Motor Works", kind: 'legal', onDuty: true, staff: 2, distance: 640 },
    { id: 'peters', label: 'Peters Auto Repair', kind: 'legal', onDuty: true, staff: 1, distance: 2310 },
    { id: 'hayes', label: 'Hayes Auto Body', kind: 'legal', onDuty: false, staff: 0, distance: 3980 },
    { id: 'chopshop', label: 'Harbour Wrenches', kind: 'illegal', onDuty: false, staff: 0, distance: 5120 },
  ],
}
