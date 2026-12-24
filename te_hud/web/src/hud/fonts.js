import { t } from '../i18n'

/**
 * Fonts the player can choose for the HUD displays.
 *
 * Chosen for legibility at small sizes over moving images and for having the
 * weights 400/500/600 and German umlauts. The files live in
 * assets/fonts/hud, the @font-face rules in fonts.css.
 *
 * 'fira' is the system font of TE UI 4.0 and the default; there numbers stay
 * in Fira Mono. With all others the numbers are set in the chosen font too
 * (with tabular figures where the font has them).
 *
 * Menus, dialogs and the settings window always stay with Fira.
 */
export const FONTS = [
  { key: 'fira', get label() { return t('hud.font.fira') }, family: null },
  { key: 'inter', label: 'Inter', family: "'Inter', 'Fira Sans', system-ui, sans-serif" },
  { key: 'barlow', label: 'Barlow', family: "'Barlow', 'Fira Sans', system-ui, sans-serif" },
  { key: 'rajdhani', label: 'Rajdhani', family: "'Rajdhani', 'Fira Sans', system-ui, sans-serif" },
  { key: 'oswald', label: 'Oswald', family: "'Oswald', 'Fira Sans', system-ui, sans-serif" },
  { key: 'exo-2', label: 'Exo 2', family: "'Exo 2', 'Fira Sans', system-ui, sans-serif" },
  { key: 'orbitron', label: 'Orbitron', family: "'Orbitron', 'Fira Sans', system-ui, sans-serif" },
  { key: 'chakra-petch', label: 'Chakra Petch', family: "'Chakra Petch', 'Fira Sans', system-ui, sans-serif" },
]

export const FONT_KEYS = FONTS.map((f) => f.key)
export const FONT_BY_KEY = Object.fromEntries(FONTS.map((f) => [f.key, f]))

/** CSS variables for the stage; empty for the default font. */
export function fontVars(key) {
  const font = FONT_BY_KEY[key]
  if (!font || !font.family) return null
  return { '--te-font': font.family, '--te-font-display': font.family, '--te-mono': font.family }
}
