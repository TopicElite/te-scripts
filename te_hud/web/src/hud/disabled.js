/**
 * Displays the server owner has switched off in the config
 * (Config.Disabled in config/config.lua, arrives with `ready` as
 * config.disabled). They are not drawn, are not listed in the settings
 * window and count as hidden for Lua.
 *
 * The list is also kept here as a set, because the layout model needs it
 * without React (deriveSettings).
 */
let current = []

export function setDisabled(list) {
  current = Array.isArray(list) ? list.filter((name) => typeof name === 'string') : []
}

export function isDisabled(module, list) {
  const from = Array.isArray(list) ? list : current
  return from.indexOf(module) >= 0
}
