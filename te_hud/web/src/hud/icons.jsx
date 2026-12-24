/**
 * Icon set of the HUD: 24 viewbox, outline only, currentColor, uniform stroke
 * width. The paths come from the approved preview, the lower ones are added
 * in the same style.
 *
 * Other resources choose their symbol via `icon = '<name>'` from exactly this
 * set (NUI contract (web/NUI-CONTRACT.md), section 7). Unknown names fall
 * back to `dot`.
 */
export const ICONS = {
  heart: 'M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.5A4 4 0 0 1 19 10c0 5.6-7 10-7 10z',
  shield: 'M12 3l7 3v6c0 4.4-3 7.6-7 9-4-1.4-7-4.6-7-9V6z',
  food: 'M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M17 3c-2 2-2.5 5-2.5 8H17zM17 11v10',
  drop: 'M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z',
  glass: 'M7 3h10l-1 7a4 4 0 0 1-8 0zM12 14v7M8.5 21h7',
  bolt: 'M13 2L5 14h6l-1 8 8-12h-6z',
  mic: 'M12 3a3 3 0 0 0-3 3v5a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM6 11a6 6 0 0 0 12 0M12 17v4',
  belt: 'M12 3.5a2 2 0 1 0 .01 0M7 21l2-10h6l2 10M8.5 9.5l8 9',
  fuel: 'M5 21V5a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v16M4 21h12M7 8h6M15 10l3 2v6a1.5 1.5 0 0 0 3 0V9l-3-3',
  engine: 'M4 10h3l2-3h6l2 3h3v6h-3l-2 2H9l-2-2H4zM10 4h4',
  cruise: 'M4 16a8 8 0 1 1 16 0M12 16l4-5',
  light: 'M4 12a5 5 0 0 1 5-5h2v10H9a5 5 0 0 1-5-5zM14 8h6M14 12h6M14 16h6',
  left: 'M11 6l-6 6 6 6M5 12h14',
  right: 'M13 6l6 6-6 6M19 12H5',
  info: 'M12 3a9 9 0 1 0 .01 0M12 8v.01M12 11v6',
  brake: 'M12 7a5 5 0 1 0 .01 0M5 6a9 9 0 0 0 0 12M19 6a9 9 0 0 1 0 12',
  oil: 'M3 10h4l3 3h6l4-4 1 1-5 7H9l-2-3H3zM7 10V8h3',
  tuv: 'M8 4h8v3H8zM6 6H5v15h14V6h-1M9 14l2 2 4-4',
  nitro: 'M10 3h4v3l2 3v12H8V9l2-3zM8 13h8',
  wallet: 'M4 7h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4zM4 7V5a1 1 0 0 1 1-1h11v3M16 13.5h.01',
  bank: 'M3 10l9-6 9 6M5 10v8M9.5 10v8M14.5 10v8M19 10v8M3 20h18',
  brief: 'M4 8h16v11H4zM9 8V5h6v3M4 13h16',
  idc: 'M4 6h16v12H4zM8 10.5a1.5 1.5 0 1 0 .01 0M6 15c.5-1.5 3.5-1.5 4 0M13 10h5M13 14h4',
  cash: 'M12 3v18M16 7.5c-.5-1.5-2-2-4-2s-4 .8-4 3 2 2.7 4 3 4 1 4 3-2 3-4 3-3.5-.5-4-2',
  ok: 'M5 12l5 5 9-10',
  warn: 'M12 4l9 16H3zM12 10v4M12 17v.01',
  err: 'M6 6l12 12M18 6L6 18',

  // Added
  air: 'M7 14a3 3 0 1 0 .01 0M16 9a2.5 2.5 0 1 0 .01 0M11 4.5a1.5 1.5 0 1 0 .01 0',
  micoff: 'M9 9v2a3 3 0 0 0 4.6 2.5M15 10V6a3 3 0 0 0-5.7-1.3M6 11a6 6 0 0 0 9.5 4.9M18 11a6 6 0 0 1-.4 2.2M12 17v4M4 4l16 16',
  megaphone: 'M4 10v4h3l7 4V6l-7 4zM17 9.5a3.5 3.5 0 0 1 0 5M7 14v4h2.5',
  radio: 'M7 8h10v13H7zM9 8V3M10 12h4M10 16h4M12 19v.01',
  lock: 'M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3',
  wrench: 'M14.5 6.5a4 4 0 0 0-5 5L4 17l3 3 5.5-5.5a4 4 0 0 0 5-5L15 12l-3-3z',
  tire: 'M12 3a9 9 0 1 0 .01 0M12 9a3 3 0 1 0 .01 0M12 3v6M12 15v6M3 12h6M15 12h6',
  battery: 'M4 8h16v10H4zM7 8V6M17 8V6M7 13h3M15.5 11.5v3M14 13h3',
  bell: 'M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 20a2 2 0 0 0 4 0',
  plug: 'M9 3v5M15 3v5M7 8h10v4a5 5 0 0 1-10 0zM12 17v4',
  close: 'M6 6l12 12M18 6L6 18',
  up: 'M6 15l6-6 6 6',
  down: 'M6 9l6 6 6-6',
  dot: 'M12 9a3 3 0 1 0 .01 0',
  star: 'M12 4l2.5 5 5.5.8-4 3.9.9 5.5-4.9-2.6-4.9 2.6.9-5.5-4-3.9 5.5-.8z',
  clock: 'M12 3a9 9 0 1 0 .01 0M12 7v5l3 2',
  calendar: 'M5 6h14v14H5zM5 10h14M9 3v4M15 3v4',
  car: 'M5 16v-3l2-5h10l2 5v3M4 16h16v2H4zM7 13h10',
  gauge: 'M4 16a8 8 0 1 1 16 0M12 16l4-5',
  // Radial menu (client/radial/items.lua). Names as in Font Awesome, so that
  // entries from other scripts ('fa-solid fa-gear') fit without a detour.
  person: 'M12 3.5a2 2 0 1 0 .01 0M12 8v6M8 10.5l4-2.5 4 2.5M9.5 21l2.5-7 2.5 7',
  hand: 'M8 13V6.5a1.5 1.5 0 0 1 3 0V11M11 11V4.5a1.5 1.5 0 0 1 3 0V11M14 11V6a1.5 1.5 0 0 1 3 0v8a7 7 0 0 1-7 7 6 6 0 0 1-5-3l-2-4a1.5 1.5 0 0 1 2.5-1.5L8 15',
  'hand-holding': 'M2 15h3l4 2h5a1.8 1.8 0 0 0 0-3.6h-3.5M5 15v5H2M14 13.4l4.4-2.2a1.8 1.8 0 0 1 2 3L15 19H8M12 3.5a2.5 2.5 0 1 0 .01 0',
  handcuffs: 'M7 12a4 4 0 1 0 .01 0M17 12a4 4 0 1 0 .01 0M7 8V5h10v3',
  'user-lock': 'M9 4a3 3 0 1 0 .01 0M3 20c0-3.5 2.7-6 6-6 1.2 0 2.3.3 3.2.9M14 15h7v5h-7zM15.5 15v-1.5a2 2 0 0 1 4 0V15',
  camera: 'M4 8h4l2-3h4l2 3h4v11H4zM12 10a3.5 3.5 0 1 0 .01 0',
  desktop: 'M3 5h18v11H3zM9 20h6M12 16v4',
  gear: 'M12 9a3 3 0 1 0 .01 0M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8',
  film: 'M4 5h16v14H4zM8 5v14M16 5v14M4 9h4M4 15h4M16 9h4M16 15h4',
  'magnifying-glass': 'M10.5 4a6.5 6.5 0 1 0 .01 0M15.5 15.5L20 20',
  'people-group': 'M8 7a2.5 2.5 0 1 0 .01 0M16 7a2.5 2.5 0 1 0 .01 0M3 18c0-3 2.2-5 5-5s5 2 5 5M11 18c0-3 2.2-5 5-5s5 2 5 5',
  hashtag: 'M9 4L7 20M17 4l-2 16M4 9h16M3 15h16',
  'tablet-screen-button': 'M6 3h12v18H6zM11 18h2',
  signal: 'M5 20v-3M10 20v-7M15 20V9M20 20V4',
  hourglass: 'M7 3h10M7 21h10M8 3c0 5 8 5 8 9s-8 4-8 9M16 3c0 5-8 5-8 9s8 4 8 9',
  ban: 'M12 3a9 9 0 1 0 .01 0M5.6 5.6l12.8 12.8',
  gun: 'M3 8h16v4h-6l-1 2h-3l-1 4H4l1-6H3z',
  'baseball-bat-ball': 'M20 3L9 14l-3 1 1-3L18 1M6.5 19a2 2 0 1 0 .01 0',
  'volume-xmark': 'M4 10v4h3l5 4V6l-5 4zM16 10l4 4M20 10l-4 4',
  globe: 'M12 3a9 9 0 1 0 .01 0M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18',
  leaf: 'M5 19c0-8 6-14 14-14 0 8-6 14-14 14zM5 19l7-7',
  flame: 'M12 3c1 3 5 5 5 10a5 5 0 0 1-10 0c0-2 1-3 2-4 0 2 1 3 2 3 0-3-1-5 1-9z',
  snow: 'M12 3v18M4.2 7.5l15.6 9M19.8 7.5l-15.6 9',
  pin: 'M12 21s-6-5.5-6-11a6 6 0 0 1 12 0c0 5.5-6 11-6 11zM12 8a2 2 0 1 0 .01 0',
  eye: 'M2.5 12s3.5-6 9.5-6 9.5 6 9.5 6-3.5 6-9.5 6-9.5-6-9.5-6zM12 9.5a2.5 2.5 0 1 0 .01 0',
}

export function Ic({ n, className }) {
  return (
    <svg className={className ? 'hud-ic ' + className : 'hud-ic'} viewBox="0 0 24 24" aria-hidden="true">
      <path d={ICONS[n] || ICONS.dot} />
    </svg>
  )
}
