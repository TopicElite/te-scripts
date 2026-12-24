// The texts per area with one entry per language: { en, de }. The texts themselves live in one folder per language
// (en/, de/) with one file per area of the interface; keys start with the area name so the files never collide.
// A new language = a new folder with the same files, an entry here and in LANGUAGES (../index.js).
import * as en from '../en'
import * as de from '../de'

export const app = { en: en.app, de: de.app }
export const editor = { en: en.editor, de: de.editor }
export const hud = { en: en.hud, de: de.hud }
export const surfaces = { en: en.surfaces, de: de.surfaces }
export const games = { en: en.games, de: de.games }
export const chat = { en: en.chat, de: de.chat }
