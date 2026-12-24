/**
 * Every text of the interface must exist in every language, with the same
 * placeholders, and every key must start with the name of its area file.
 */
import * as TEXTS from '../src/i18n/texts'
import { DICTIONARIES, LANGUAGES, FALLBACK, normalizeLanguage, setLanguage, t } from '../src/i18n'

let failed = 0
function check(name, ok, detail) {
  if (ok) return
  failed++
  console.error('FAILED: ' + name + (detail === undefined ? '' : '\n  ' + JSON.stringify(detail)))
}

function placeholders(text) {
  return (String(text).match(/\{\w+\}/g) || []).sort().join(',')
}

export function run() {
  for (const area in TEXTS) {
    const files = TEXTS[area]
    LANGUAGES.forEach((lang) => check(area + ': exports ' + lang, files[lang] && typeof files[lang] === 'object'))
    const base = Object.keys(files[FALLBACK] || {})
    LANGUAGES.forEach((lang) => {
      const keys = Object.keys(files[lang] || {})
      const missing = base.filter((k) => !keys.includes(k))
      const extra = keys.filter((k) => !base.includes(k))
      check(area + ': ' + lang + ' has every key of ' + FALLBACK, !missing.length, missing)
      check(area + ': ' + lang + ' has no key that ' + FALLBACK + ' lacks', !extra.length, extra)
      keys.forEach((k) => {
        const text = files[lang][k]
        check(area + ': ' + lang + ' ' + k + ' is a non-empty string', typeof text === 'string' && text.length > 0, text)
        check(area + ': ' + k + ' starts with "' + area + '."', k.startsWith(area + '.'))
        if (files[FALLBACK][k] !== undefined) {
          check(area + ': ' + lang + ' ' + k + ' has the same placeholders',
            placeholders(text) === placeholders(files[FALLBACK][k]), [text, files[FALLBACK][k]])
        }
      })
    })
  }

  // The merged dictionaries must not lose keys to a collision between areas.
  let total = 0
  for (const area in TEXTS) total += Object.keys(TEXTS[area][FALLBACK] || {}).length
  LANGUAGES.forEach((lang) => check(lang + ': no key collides across areas', Object.keys(DICTIONARIES[lang]).length === total))

  check('de-DE counts as de', normalizeLanguage('de-DE') === 'de')
  check('unknown language falls back to English', normalizeLanguage('xx') === 'en' && normalizeLanguage('') === 'en')
  setLanguage('de')
  check('unknown key returns the key', t('no.such.key') === 'no.such.key')
  setLanguage('en')

  if (failed) console.error('\n' + failed + ' text check(s) failed.')
  else console.log('Text checks passed (' + LANGUAGES.join(', ') + ', ' + total + ' keys).')
  return failed
}
