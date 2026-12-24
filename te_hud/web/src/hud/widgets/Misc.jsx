import Frame from '../Frame'
import { Ic } from '../icons'
import { pct } from '../format'
import { useHud, useHudSel } from '../../store/hud'
import { useG, useLayout } from '../../store/layout'
import { isEnvBrowser } from '../../hooks/useNui'
import { MAP_BOX } from '../mapbox'
import { t } from '../../i18n'
import { voiceCardShown } from '../voiceCard'

// ---------------------------------------------------------------------------
// Voice server card, built and sized like the other messages: title, state and
// the addresses to connect to. It stays while the player is not in the in-game
// channel (voiceCard.js).
// ---------------------------------------------------------------------------

// Plugin state -> text key.
const STATUS_TEXT = {
  NOT_CONNECTED: 'hud.voicecard.notConnected',
  OUTDATED_VERSION: 'hud.voicecard.outdated',
  WRONG_TS_SERVER: 'hud.voicecard.wrongServer',
  CONNECTED: 'hud.voicecard.wrongChannel',
}

export function VoiceCard({ def }) {
  const plugin = useHudSel('voice', (v) => (v ? v.plugin : 'IN_INGAME_CHANNEL'))
  const edit = useHud('edit')
  const hasPlugin = useHudSel('voice', (v) => !!(v && v.supports && v.supports.plugin))
  const discord = useHudSel('config', (c) => c.discord)
  const teamspeak = useHudSel('config', (c) => c.teamspeak)
  if (!voiceCardShown({ plugin, supports: { plugin: hasPlugin } }, edit)) return null

  const state = edit ? 'NOT_CONNECTED' : plugin
  // Connected, but not yet in the in-game channel: transition, not an error.
  const kind = state === 'CONNECTED' ? 'warn' : 'err'

  return (
    <Frame def={def}>
      <div className={'hud-toast hud-toast--' + kind + ' hud-voicecard'} aria-live="polite">
        <Ic n={kind} />
        <div className="hud-toast__body">
          <div className="hud-voicecard__head">
            <span className="hud-toast__ti">{t('hud.voicecard.title')}</span>
            <span className="hud-voicecard__state">{t(STATUS_TEXT[state] || STATUS_TEXT.NOT_CONNECTED)}</span>
          </div>
          <div className="hud-toast__tx">{t('hud.voicecard.sub')}</div>
          {[['Discord', discord], ['TeamSpeak', teamspeak]].map(([name, value]) => value && (
            <div key={name} className="hud-voicecard__item">
              <span className="hud-muted">{name}</span>
              <span className="hud-num">{value}</span>
            </div>
          ))}
        </div>
      </div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Minimap. The game draws the map itself; this frame is only the handle by
// which it is moved in edit mode. From its position layoutModel.deriveSettings
// computes the offset Lua gives the map.
// ---------------------------------------------------------------------------
export function MapBox({ def }) {
  const edit = useHud('edit')
  const shape = useG('mapShape')
  const mode = useG('mapMode')
  const k = (useG('mapScale') || 100) / 100
  if ((!edit && !isEnvBrowser()) || mode === 'off') return null

  // For every shape the frame is the map window of the game. The round map is
  // a circle centred in it, as high as the window.
  const w = MAP_BOX.w * k
  const h = MAP_BOX.h * k
  return (
    <Frame def={def}>
      <div className="hud-mapbox" style={{ width: w + 'px', height: h + 'px' }}>
        <div className="hud-mapbox__shape" data-shape={shape} style={shape === 'round' ? { width: h + 'px' } : undefined}>
          {t('hud.widget.minimap')}
        </div>
      </div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Displays of other resources (NUI contract (web/NUI-CONTRACT.md), section 7)
// ---------------------------------------------------------------------------
export function Ext({ def }) {
  const mod = useHudSel('ext', (ext) => (ext ? ext[def.extId] : undefined))
  const edit = useHud('edit')
  if (!mod) return null
  if (mod.visible === false && !edit) return null

  const icon = mod.icon || 'dot'
  const value = pct(mod.value)
  let body

  if (mod.kind === 'bar') {
    body = (
      <div className="hud-st hud-st--bar" style={{ '--v': value }}>
        <Ic n={icon} />
        <span className="hud-st__tr">
          <span style={{ transform: 'scaleX(' + value / 100 + ')' }} />
        </span>
        <b>{mod.text || value}</b>
      </div>
    )
  } else if (mod.kind === 'ring') {
    body = (
      <div className="hud-st hud-st--ring" style={{ '--v': value }}>
        <Ic n={icon} />
      </div>
    )
  } else if (mod.kind === 'text') {
    body = (
      <div className="hud-panel hud-chip">
        <span>{mod.text}</span>
      </div>
    )
  } else {
    body = (
      <div className="hud-panel hud-chip">
        <Ic n={icon} />
        <span>{mod.text}</span>
      </div>
    )
  }

  return <Frame def={def}>{body}</Frame>
}

// ---------------------------------------------------------------------------
// Cinema mode: two bars, nothing else
// ---------------------------------------------------------------------------
export function Cinema() {
  return (
    <div className="hud-cinema">
      <span />
      <span />
    </div>
  )
}
