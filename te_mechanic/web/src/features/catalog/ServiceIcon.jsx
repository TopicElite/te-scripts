const PATHS = {
  spoiler: 'M3 15h18M6 15v-3M18 15v-3M4 12h16',
  bumper: 'M3 12h18M5 12v4a1 1 0 0 0 1 1h2M19 12v4a1 1 0 0 1-1 1h-2',
  skirt: 'M4 14h16M6 14v2M18 14v2M4 11c2-2 14-2 16 0',
  exhaust: 'M4 16h9a3 3 0 0 0 3-3M17 8a2 2 0 1 0 0 4 2 2 0 0 0 0-4M19 6a3 3 0 0 1 0 8',
  roof: 'M4 14l3-6h10l3 6M8 8V5h8v3',
  hood: 'M3 14h18M5 14c1-4 4-6 7-6s6 2 7 6M12 8v6',
  grille: 'M5 8h14v8H5zM8 8v8M12 8v8M16 8v8',
  wheel: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M12 3v5M12 16v5M3 12h5M16 12h5',
  horn: 'M4 10v4h3l5 4V6l-5 4zM16 9a4 4 0 0 1 0 6M18.5 7a7 7 0 0 1 0 10',
  paint: 'M7 3h6v5H7zM8 8v3a2 2 0 0 0 2 2h0a2 2 0 0 1 2 2v6H8a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2z',
  spray: 'M9 8h7v13H9zM11 8V5h3v3M18 5h2M18 8h2M18 11h2',
  livery: 'M4 6h16v12H4zM4 10h16M9 6v12',
  window: 'M4 7h16v10H4zM4 12h16M12 7v10',
  engine: 'M5 11h2V9h4V7h4v2h2l2 2v5h-3v2H8v-2H5zM9 11v3',
  brake: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M5 5l3 3M19 5l-3 3M5 19l3-3M19 19l-3-3',
  turbo: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6M12 4v5M17 8l-3 3M17 16l-3-3',
  suspension: 'M12 3v2M8 5h8l-8 3h8l-8 3h8l-8 3h8M12 17v4',
  light: 'M12 3a6 6 0 0 0-4 10c1 1 1 2 1 3h6c0-1 0-2 1-3a6 6 0 0 0-4-10M9 20h6M10 22h4',
  seat: 'M7 4h6a2 2 0 0 1 2 2v7H7zM5 13h12v4a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2zM17 8h2v5h-2',
  gauge: 'M12 20a8 8 0 1 1 8-8M12 12l4-3M4 12h2M18 12h2M12 4v2',
  oil: 'M12 3c3 4 5 6.5 5 9a5 5 0 0 1-10 0c0-2.5 2-5 5-9M9 13a3 3 0 0 0 3 3',
  wrench: 'M14 4a4 4 0 0 0 5 5l-9 9a2.5 2.5 0 0 1-4-4l9-9M6 16l2 2',
  armour: 'M12 3l7 3v6c0 4-3 7-7 9-4-2-7-5-7-9V6zM9 12l2 2 4-4',
  vin: 'M5 5h14v14H5zM8 9h8M8 12h8M8 15h5',
  scrap: 'M5 7h14l-1 13H6zM9 7V4h6v3M10 11v6M14 11v6',
  antenna: 'M12 21V8M12 8a3 3 0 1 0 0-6 3 3 0 0 0 0 6M7 21h10',
  trunk: 'M4 15h16v4H4zM6 15c0-4 3-7 6-7s6 3 6 7',
  speaker: 'M6 3h12v18H6zM12 7a3 3 0 1 0 0 6 3 3 0 0 0 0-6M12 16h.01',
  cage: 'M4 19V8l8-4 8 4v11M4 12h16M12 4v15M8 6v13M16 6v13',
  hydraulic: 'M6 20v-6l6-4 6 4v6M9 20v-4h6v4M12 10V4M9 4h6',
}

// A service falls back to its category, and a category to a wrench, so a new
// entry in the config never shows up as an empty box.
const BY_SERVICE = {
  spoiler: 'spoiler',
  frontbumper: 'bumper',
  rearbumper: 'bumper',
  sideskirt: 'skirt',
  exhaust: 'exhaust',
  rollcage: 'cage',
  grille: 'grille',
  hood: 'hood',
  fender: 'skirt',
  rightfender: 'skirt',
  roof: 'roof',
  plateholder: 'vin',
  trimdesign: 'seat',
  ornaments: 'seat',
  dialdesign: 'gauge',
  steeringwheel: 'wheel',
  shifter: 'engine',
  plaques: 'vin',
  speakers: 'speaker',
  trunk: 'trunk',
  hydraulics: 'hydraulic',
  engineblock: 'engine',
  airfilter: 'engine',
  struts: 'suspension',
  archcover: 'skirt',
  aerials: 'antenna',
  trim: 'seat',
  tank: 'oil',
  windows: 'window',
  livery: 'livery',
  wheels: 'wheel',
  rearwheels: 'wheel',
  horn: 'horn',
  xenon: 'light',
  underglow: 'light',

  wax_1d: 'spray',
  wax_3d: 'spray',
  wax_7d: 'spray',
  seal_1: 'armour',
  seal_2: 'armour',
  seal_3: 'armour',

  remove_nitro: 'scrap',
  remove_antilag: 'scrap',
  remove_esp: 'scrap',
  remove_controlunit: 'scrap',
  remove_stancer: 'scrap',
  remove_neon: 'scrap',
  remove_xenon: 'scrap',
  remove_armour: 'scrap',
  remove_lift_kit: 'scrap',
  remove_tire_profile: 'scrap',
  remove_tireletters: 'scrap',

  primary: 'paint',
  secondary: 'paint',
  secondary_rgb: 'spray',
  pearlescent: 'spray',
  interior: 'seat',
  dashboard: 'gauge',
  wheelcolor: 'wheel',
  custom_rgb: 'spray',
  chameleon: 'spray',
  tiresmoke: 'spray',
  neon: 'light',
  xenoncolor: 'light',

  suspension: 'suspension',
  stancer: 'suspension',
  lift_kit: 'suspension',
  tire_profile: 'wheel',

  turbo: 'turbo',
  change_vin: 'vin',
  rollback_mileage: 'gauge',
  forge_inspection: 'vin',
  repair_no_record: 'wrench',
  unpapered_mods: 'wrench',
  scrap: 'scrap',
}

const BY_PREFIX = [
  ['engine', 'engine'],
  ['brakes', 'brake'],
  ['transmission', 'engine'],
  ['armour', 'armour'],
  ['oil', 'oil'],
  ['filter', 'oil'],
  ['tire', 'wheel'],
  ['brake', 'brake'],
]

const BY_CATEGORY = {
  cosmetic: 'spoiler',
  paint: 'paint',
  suspension: 'suspension',
  performance: 'turbo',
  maintenance: 'oil',
  special: 'paint',
  illegal: 'wrench',
  removal: 'scrap',
}

function iconName(serviceId, category) {
  if (BY_SERVICE[serviceId]) return BY_SERVICE[serviceId]

  const prefixed = BY_PREFIX.find(([prefix]) => serviceId?.startsWith(prefix))
  if (prefixed) return prefixed[1]

  return BY_CATEGORY[category] ?? 'wrench'
}

export default function ServiceIcon({ serviceId, category, className }) {
  const path = PATHS[iconName(serviceId, category)] ?? PATHS.wrench

  return (
    <svg
      className={className}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.6"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d={path} />
    </svg>
  )
}
