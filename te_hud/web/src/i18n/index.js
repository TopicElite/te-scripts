import { useSyncExternalStore } from 'react'
import * as TEXTS from './texts'

/**
 * Texts of the interface in every supported language.
 *
 * The dictionaries live in one folder per language (`en/<area>.js`,
 * `de/<area>.js`, same keys in every language), joined per area in
 * `texts/index.js`. English is the fallback: a key
 * missing in the active language shows the English text, a key missing
 * everywhere shows the key itself.
 *
 * The language comes from `config.locale` (Lua `Config.Locale`, see
 * client/core/nui.lua). `de-DE` counts as `de`, unknown codes as English.
 *
 * Never call `t()` at module level: a text built while the module loads stays
 * in the language of that moment. Translate while rendering, or use a getter
 * (`get label() { return t('…') }`) in module-level tables.
 */

export const LANGUAGES = ['en', 'de']
export const FALLBACK = 'en'

function merge(lang) {
  const out = {}
  for (const area in TEXTS) Object.assign(out, TEXTS[area][lang])
  return out
}

export const DICTIONARIES = {}
LANGUAGES.forEach((lang) => {
  DICTIONARIES[lang] = merge(lang)
})

let language = FALLBACK
const listeners = new Set()

/** 'de-DE' -> 'de', 'DE' -> 'de', unknown or empty -> 'en'. */
export function normalizeLanguage(code) {
  const base = String(code || '').trim().toLowerCase().split(/[-_]/)[0]
  return LANGUAGES.includes(base) ? base : FALLBACK
}

export function getLanguage() {
  return language
}

export function setLanguage(code) {
  const next = normalizeLanguage(code)
  if (next === language) return
  language = next
  if (typeof document !== 'undefined' && document.documentElement) document.documentElement.lang = next
  listeners.forEach((fn) => fn())
}

export function subscribeLanguage(fn) {
  listeners.add(fn)
  return () => listeners.delete(fn)
}

/** The active language; the component renders again when it changes. */
export function useLanguage() {
  return useSyncExternalStore(subscribeLanguage, getLanguage)
}

/**
 * Text for `key` in the active language. `{name}` placeholders are filled from
 * `vars`; a placeholder without a value stays as it is.
 */
export function t(key, vars) {
  const dict = DICTIONARIES[language]
  let text = dict && key in dict ? dict[key] : DICTIONARIES[FALLBACK][key]
  if (text === undefined) return key
  if (vars) {
    text = text.replace(/\{(\w+)\}/g, (all, name) => (vars[name] === undefined || vars[name] === null ? all : String(vars[name])))
  }
  return text
}
