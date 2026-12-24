// Icons of the condition display at the wheel.
//
// A file of its own like features/vehicle/VehicleIcons.jsx: what only occurs
// here does not belong in the shared icons. Same rules: viewBox 0 0 24 24,
// no fill, currentColor as stroke, round caps.

const icon = (children, width = 1.6) => (
  <svg
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    strokeWidth={width}
    strokeLinecap="round"
    strokeLinejoin="round"
  >
    {children}
  </svg>
)

// One icon per wear part (Config.Wear). A part without an icon of its own
// gets the engine, so there is never an empty tile.
const PARTS = {
  oil: icon(
    <>
      <path d="M12 3.5c0 0 5.5 6 5.5 9.8a5.5 5.5 0 0 1-11 0C6.5 9.5 12 3.5 12 3.5Z" />
      <path d="M9.5 13.3a2.5 2.5 0 0 0 2.5 2.5" />
    </>,
  ),
  filter: icon(
    <>
      <path d="M3.5 5h17l-6.5 7.5V20l-4-2.2v-5.3Z" />
    </>,
  ),
  sparkplug: icon(
    <>
      <path d="M10 3h4v3.5h-4Z" />
      <path d="M9.5 6.5h5V12l-1.5 2v6h-2v-6l-1.5-2Z" />
      <path d="M14.5 8.5h2M14.5 11h2" />
    </>,
  ),
  brakes: icon(
    <>
      <circle cx="11" cy="12" r="6.5" />
      <circle cx="11" cy="12" r="2" />
      <path d="M17.5 9.5h2.5a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-2.5Z" />
    </>,
  ),
  brakesystem: icon(
    <>
      <circle cx="12" cy="12" r="7.5" />
      <circle cx="12" cy="12" r="2.5" />
      <path d="M12 4.5v3M12 16.5v3M4.5 12h3M16.5 12h3" />
    </>,
  ),
  tires: icon(
    <>
      <circle cx="12" cy="12" r="8" />
      <circle cx="12" cy="12" r="3.5" />
      <path d="M12 4v4.5M12 15.5V20M4 12h4.5M15.5 12H20" />
    </>,
  ),
  clutch: icon(
    <>
      <circle cx="9" cy="12" r="5" />
      <circle cx="15" cy="12" r="5" />
    </>,
  ),
  engine: icon(
    <>
      <path d="M3 15.5v-4h2.5V9H9V6.5h5V9h2l4 3.5v5H5.5v-2Z" />
      <path d="M9 6.5h5" />
      <path d="M20 12.5h1.5v3H20" />
    </>,
    1.5,
  ),
  gearbox: icon(
    <>
      <circle cx="12" cy="4.5" r="1.8" />
      <path d="M12 6.5V18" />
      <path d="M6.5 18h11" />
      <path d="M6.5 18v2M12 18v2M17.5 18v2" />
    </>,
  ),
  radiator: icon(
    <>
      <rect x="4" y="5" width="16" height="14" rx="1.5" />
      <path d="M8.5 5v14M12 5v14M15.5 5v14" />
    </>,
  ),
  alternator: icon(
    <>
      <circle cx="12" cy="12" r="8" />
      <path d="M13 7.5 9.5 13H12l-1 4 3.5-5.5H12Z" />
    </>,
  ),
  battery: icon(
    <>
      <rect x="2.5" y="8" width="19" height="10" rx="1.5" />
      <path d="M7 5.5V8M17 5.5V8" />
      <path d="M7.5 13h3M14 13h3M15.5 11.5v3" />
    </>,
  ),
}

// The other icons: inspection sticker, plate, mileage. Drawn a bit bolder,
// they stand small next to text.
const MARKS = {
  inspection: icon(
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 7.5v5M12 16v.01" />
    </>,
    2,
  ),
  plate: icon(
    <>
      <rect x="2.5" y="7" width="19" height="10" rx="1.5" />
      <path d="M6.5 7v10" />
      <path d="M10.5 12h7.5" />
    </>,
    2,
  ),
  mileage: icon(
    <>
      <path d="M3 17.5a9 9 0 1 1 18 0" />
      <path d="M12 17.5l4.5-4.5" />
    </>,
    2.2,
  ),
}

export function PartIcon({ part }) {
  return PARTS[part] ?? PARTS.engine
}

export function MarkIcon({ name }) {
  return MARKS[name] ?? null
}
