import { useEffect, useRef, useState } from 'react'
import { fetchNui, isEnvBrowser, useNuiEvent } from '../hooks/useNui'
import { GAMES } from './catalogue'
import { closeGame, isLive, openGame } from './session'
import { t } from '../i18n'
import './games.css'

/**
 * Skill games (NUI contract, web/NUI-CONTRACT.md, section 6a).
 *
 *   Lua -> interface  { action = 'game', open = true, data = { run, game, setup, title } }
 *                     { action = 'game', open = false, run }
 *   interface -> Lua  POST game/done { run, won, score, why }
 *
 * React only keeps track of WHETHER a game is open and provides the container.
 * What happens inside it is drawn directly by the session (session.js).
 */
export default function Games() {
  const [data, setData] = useState(null)
  const root = useRef(null)

  useNuiEvent('game', (message) => {
    if (message.open && message.data) {
      setData({ ...message.data })
      return
    }
    // Lua has already ended it itself (death, walked away, stop): only tear down.
    if (message.run === undefined || isLive(message.run)) {
      closeGame()
      setData(null)
    }
  })

  useEffect(() => {
    if (!data || !root.current) return undefined

    const run = data.run
    openGame(root.current, data, GAMES[data.game], (body) => {
      setData((current) => (current && current.run === run ? null : current))
      fetchNui('game/done', body)
    })

    return () => {
      if (isLive(run)) closeGame()
    }
  }, [data])

  if (!data) return null

  return <div className="te gm-root" ref={root} />
}

// Preview in the browser: window.teGame('pins', { pins: 5, seconds: 40 }) or
// right on load with ?game=pins
if (isEnvBrowser()) {
  let run = 0
  window.teGame = (game, setup, title) => {
    run += 1
    window.postMessage({ action: 'game', open: true, data: { run, game, setup: setup || {}, title } }, '*')
  }
  const wanted = new URLSearchParams(window.location.search).get('game')
  if (wanted) setTimeout(() => window.teGame(wanted, { seconds: 60 }, t('games.preview')), 400)
}
