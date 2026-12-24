// Icons of the vehicle bar.
//
// A file of its own: what only occurs here does not belong in the shared
// icon set. Same rules: viewBox 0 0 24 24, no fill, currentColor as stroke,
// round caps.

function Icon({ width = 1.8, children }) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={width}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {children}
    </svg>
  )
}

export function EngineIcon() {
  return (
    <Icon>
      <path d="M4 12h2V9h4V7h4v2h2l3 3v5h-3v2H7v-2H4z" />
      <path d="M9 12v3" />
    </Icon>
  )
}

export function LightIcon() {
  return (
    <Icon>
      <circle cx="12" cy="12" r="3.2" />
      <path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M18.4 5.6 17 7M7 17l-1.4 1.4" />
    </Icon>
  )
}

export function HazardIcon() {
  return (
    <Icon>
      <path d="M12 4 2.8 19.5h18.4z" />
      <path d="M12 10v4M12 17h.01" />
    </Icon>
  )
}

export function ArrowLeftIcon() {
  return (
    <Icon width={2}>
      <path d="M19 12H5M11 6l-6 6 6 6" />
    </Icon>
  )
}

export function ArrowRightIcon() {
  return (
    <Icon width={2}>
      <path d="M5 12h14M13 6l6 6-6 6" />
    </Icon>
  )
}

export function DoorIcon() {
  return (
    <Icon>
      <rect x="6" y="4" width="12" height="16" rx="1.5" />
      <path d="M6 9h12" />
      <circle cx="14.5" cy="14" r="1" />
    </Icon>
  )
}

export function WindowIcon() {
  return (
    <Icon>
      <rect x="4" y="7" width="16" height="10" rx="1.5" />
      <path d="M4 13h16" />
    </Icon>
  )
}

export function SeatIcon() {
  return (
    <Icon>
      <circle cx="12" cy="6.5" r="2.6" />
      <path d="M7 20v-3a5 5 0 0 1 10 0v3" />
    </Icon>
  )
}

export function HoodIcon() {
  return (
    <Icon>
      <path d="M3 15h18" />
      <path d="M5 15c1-5 4-7 7-7s6 2 7 7" />
      <path d="M12 8v7" />
    </Icon>
  )
}

export function TrunkIcon() {
  return (
    <Icon>
      <rect x="4" y="14" width="16" height="5" rx="1" />
      <path d="M6 14c0-4 3-7 6-7s6 3 6 7" />
    </Icon>
  )
}

export function TuningIcon() {
  return (
    <Icon>
      <path d="M5 7h14M5 12h14M5 17h14" />
      <circle cx="9" cy="7" r="2" />
      <circle cx="15" cy="12" r="2" />
      <circle cx="10" cy="17" r="2" />
    </Icon>
  )
}
