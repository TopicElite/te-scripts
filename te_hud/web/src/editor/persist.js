import { fetchNui } from '../hooks/useNui'
import { deriveSettings, layoutToSave } from '../hud/layoutModel'
import { hud, setEdit } from '../store/hud'
import { layoutStore } from '../store/layout'

/**
 * Saving and closing edit mode (NUI contract, web/NUI-CONTRACT.md, section 5).
 * Every way of closing - button, ESC, Lua - ends up here, so no change gets
 * lost and focus is always given back.
 */

let lastSettings = ''

/** `saveLayout`: stores layout and settings in Lua. `layout: false` = the player follows the server's default. */
export function saveLayout() {
  const layout = layoutStore.get()
  const settings = deriveSettings(layout)
  lastSettings = JSON.stringify(settings)
  const own = layoutToSave(layout)
  return fetchNui('saveLayout', { layout: own ? JSON.stringify(own) : false, settings }).catch(() => ({ ok: false }))
}

/** `settings` without saving: Lua switches minimap and unit right away.
 *  Sent only when the part for Lua has really changed. */
export function pushSettings(force) {
  const settings = deriveSettings(layoutStore.get())
  const text = JSON.stringify(settings)
  if (!force && text === lastSettings) return
  lastSettings = text
  fetchNui('settings', { settings }).catch(() => {})
}

/** Save, close the window, release focus. */
export async function saveAndClose() {
  if (!hud.getKey('edit')) return
  setEdit(false)
  await saveLayout()
  fetchNui('closeEdit', {}).catch(() => {})
}
