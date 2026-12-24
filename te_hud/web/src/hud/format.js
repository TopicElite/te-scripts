import { hud } from '../store/hud'
import { getLanguage } from '../i18n'

// Intl.NumberFormat is expensive to build, so once per locale.
const cache = {}

// The number locale of the theme (operator setting in te_bridge) wins over the HUD language.
function localeTag() {
  return window.TEUI?.current().numberLocale || (getLanguage() === 'de' ? 'de-DE' : 'en-US')
}

function nf(digits) {
  const locale = localeTag()
  const key = locale + digits
  if (!cache[key]) {
    cache[key] = new Intl.NumberFormat(locale, { minimumFractionDigits: digits, maximumFractionDigits: digits })
  }
  return cache[key]
}

export function num(value, digits = 0) {
  return nf(digits).format(Number(value) || 0)
}

// Config.Currency set = that sign before the amount; empty = currency and format of the theme (TEUI.fmt.money).
export function money(value) {
  const amount = Math.floor(Number(value) || 0)
  const sign = hud.getKey('config').currency
  if (sign) return sign + ' ' + num(amount)
  return window.TEUI.fmt.money(amount, { decimals: 0, locale: localeTag() })
}

export function pad3(value) {
  return String(Math.round(Number(value) || 0)).padStart(3, '0')
}

export function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value))
}

export function pct(value) {
  return clamp(Math.round(Number(value) || 0), 0, 100)
}
