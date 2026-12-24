import { Fragment, useEffect } from 'react'
import Hud from './hud/Hud'
import Editor from './editor/Editor'
import Fade from './hud/Fade'
import Surfaces from './surfaces/Surfaces.jsx'
import Games from './games/Games.jsx'
import MockScene from './mock/MockScene'
import { startMock } from './mock/mock'
import { fetchNui, isEnvBrowser, useNuiEvent } from './hooks/useNui'
import { initLayout } from './hud/layoutModel'
import { pushSettings } from './editor/persist'
import { startBridge, takePresets } from './store/bridge'
import { hud } from './store/hud'
import { setDisabled } from './hud/disabled'
import { setLanguage, useLanguage } from './i18n'
import { setChatConfig } from './chat/store'

/**
 * Layers that know nothing of each other:
 *   Hud       the displays (renders nothing while `visible` is false)
 *   Editor    the settings window (only in edit mode)
 *   Surfaces  menus and dialogs, the ox_lib replacement (own folder)
 *   Games     skill games for other scripts (exports.te_hud:PlayGame)
 *
 * App itself holds NO state. Everything lives in the stores under store/, and
 * every display subscribes only to its own keys - otherwise every message
 * from Lua would render the whole tree again.
 *
 * The one exception is the language: when it changes, the whole tree mounts
 * again (key on the fragment), so no text stays in the old language. That
 * happens once, when Lua sends the config.
 */

const browser = isEnvBrowser()

// Before the first render: the default layout, so no display stands without
// a position, and the listener for Lua. The saved layout comes with `ready`.
initLayout(false)
// The language follows `config.locale` (Lua `Config.Locale`).
setLanguage(hud.getKey('config').locale)
hud.subscribeKey('config', () => setLanguage(hud.getKey('config').locale))
startBridge()
if (browser) startMock()
// Theme of te_bridge (panel or its Config.ui): comes with 'ready', changes as te:theme.
window.TEUI.listen()

export default function App() {
  const language = useLanguage()

  // What is disabled can still change after 'ready' (inspection switch of
  // te_mechanic, client/core/nui.lua).
  useNuiEvent('disabled', (msg) => {
    setDisabled(msg.list)
    hud.set({ config: { ...hud.getKey('config'), disabled: msg.list } })
  })

  useEffect(() => {
    let alive = true
    let timer = 0
    let tries = 0

    // While connecting, the interface can be ready before Lua has registered
    // its callbacks; then 'ready' goes nowhere and the HUD would never get
    // data. So keep asking until Lua answers.
    function ask() {
      fetchNui('ready', {})
        .then((res) => {
          if (!alive) return
          if (!res || res.ok === false) throw new Error('not ready yet')
          if (res.theme) window.TEUI.theme(res.theme)
          if (res.config && typeof res.config === 'object') {
            setDisabled(res.config.disabled)
            setChatConfig(res.config.chat)
            hud.set({ config: { ...hud.getKey('config'), ...res.config } })
          }
          if (res.presets) takePresets(res.presets)
          initLayout(res.layout, res.config)
          // Lua knows the settings from the last save. Whoever has never saved
          // or brings an older layout gets them here once - otherwise Lua
          // would not know which modules are visible.
          pushSettings(true)
        })
        .catch(() => {
          if (!alive || tries++ >= 60) return
          timer = setTimeout(ask, 1000)
        })
    }
    ask()

    return () => {
      alive = false
      clearTimeout(timer)
    }
  }, [])

  return (
    <Fragment key={language}>
      {browser && <MockScene />}
      <Hud />
      <Editor />
      <Fade />
      <Surfaces />
      <Games />
    </Fragment>
  )
}
