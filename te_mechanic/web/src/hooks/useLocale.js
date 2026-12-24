import de from '@locales/de.json'
import en from '@locales/en.json'

const dictionaries = { de, en }
const fallback = 'en'

let language = fallback

export function setLanguage(next) {
  if (dictionaries[next]) language = next
}

function lookup(key) {
  return dictionaries[language]?.[key] ?? dictionaries[fallback]?.[key] ?? null
}

// Placeholders are written as {name} so a translator can move them around
// without touching argument order.
function fill(text, values) {
  if (!values) return text
  return text.replace(/\{(\w+)\}/g, (match, name) =>
    values[name] !== undefined ? String(values[name]) : match,
  )
}

// A count of one takes the key with the ending _one where there is one.
export function t(key, values) {
  const text = (values?.n === 1 ? lookup(`${key}_one`) : null) ?? lookup(key)
  if (text === null) return key
  return fill(text, values)
}

// Why an action was refused: the text of the UI, else the one Lua sends along ('message').
// An empty reason is the player's own "no" in te_tablet and shows nothing.
export function reasonText(response) {
  if (response.reason === '') return ''
  return lookup(response.reason) ?? response.message ?? t('app.error')
}

export function useLocale() {
  return { t, setLanguage, language }
}

// Numbers and dates follow the active language, so the formatters are built
// per call: the language is only known after the 'locale' callback.
const numberLocales = { de: 'de-DE', en: 'en-US' }

// The number locale of the theme (operator setting in te_bridge) wins over the UI language.
function numberLocale() {
  return window.TEUI?.current().numberLocale || numberLocales[language] || numberLocales[fallback]
}

export function formatNumber(value, options) {
  return new Intl.NumberFormat(numberLocale(), options).format(value ?? 0)
}

// Whole numbers with the grouping of the language: amounts without the currency
// sign (for layouts that print the sign themselves), kilometres.
export function formatAmount(value) {
  return formatNumber(value, { maximumFractionDigits: 0 })
}

// Whole amounts in the currency of the theme, the sign where the locale puts it.
export function formatMoney(value) {
  return window.TEUI.fmt.money(value ?? 0, { decimals: 0, locale: numberLocale() })
}

function two(value) {
  return String(value).padStart(2, '0')
}

// Order and separators from the locale key format.date (DD, MM, YYYY), ISO when it is missing.
export function formatDate(unixSeconds, withTime = false) {
  if (!unixSeconds) return ''
  const d = new Date(unixSeconds * 1000)
  const pattern = lookup('format.date') ?? 'YYYY-MM-DD'
  const day = pattern
    .replace('YYYY', String(d.getFullYear()))
    .replace('MM', two(d.getMonth() + 1))
    .replace('DD', two(d.getDate()))
  return withTime ? `${day} ${two(d.getHours())}:${two(d.getMinutes())}` : day
}

// Server times come as Unix seconds (UTC) and are shown in the player's zone; text from
// before that change is shown as it is.
export function formatStamp(value) {
  if (typeof value === 'number') return formatDate(value, true)
  return value ?? ''
}
