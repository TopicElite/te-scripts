import { useEffect, useState } from 'react'
import Frame from '../Frame'
import { Ic } from '../icons'
import { money, pad3 } from '../format'
import { useHud, useHudSel } from '../../store/hud'
import { useG, useLayout } from '../../store/layout'
import { t } from '../../i18n'
import { dateText, hasDayHalf, timeText } from '../datetime'

/**
 * The small info displays: logo, player id, job, accounts, clock, compass,
 * weapon. Each depends only on the keys it shows.
 */

// ---------------------------------------------------------------------------
// Logo
// ---------------------------------------------------------------------------
export function Logo({ def }) {
  const mode = useG('logoMode')
  const name = useHudSel('config', (c) => c.serverName) || ''
  const logo = useHudSel('config', (c) => c.logo) || ''
  // the word mark carries the accent colour on its last word, if it has more than one
  const space = name.lastIndexOf(' ')
  const cut = space > 0 ? space + 1 : name.length

  return (
    <Frame def={def}>
      <div className="hud-logo">
        {mode !== 'word' && logo && <img src={logo} alt="" draggable="false" />}
        {mode !== 'mark' && (
          <strong>
            {name.slice(0, cut)}
            <em>{name.slice(cut)}</em>
          </strong>
        )}
      </div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Chips: id, job, accounts
// ---------------------------------------------------------------------------
function Chip({ def, icon = true, children }) {
  const side = useG('iconSide')
  const ax = useLayout((l) => (l.w[def.id] ? l.w[def.id].ax : 'l'))
  // Automatic: the symbol sits at the edge the display is anchored to.
  const right = side === 'auto' ? ax === 'r' : side === 'r'

  return (
    <Frame def={def}>
      <div className={'hud-panel hud-chip' + (right ? ' is-rev' : '')}>
        {icon && <Ic n={def.icon} />}
        <span>{children}</span>
      </div>
    </Frame>
  )
}

export function PlayerId({ def }) {
  const id = useHud('id')
  return (
    <Chip def={def}>
      <span className="hud-num">{id}</span>
    </Chip>
  )
}

export function Job({ def }) {
  const job = useHud('job')
  if (!job || !job.label) return null
  return (
    <Chip def={def}>
      {job.label}
      {job.grade ? <span className="hud-muted"> {job.grade}</span> : null}
    </Chip>
  )
}

export function Account({ def }) {
  const value = useHud(def.stateKey)
  return (
    <Chip def={def}>
      <span className="hud-num">{money(value)}</span>
    </Chip>
  )
}

// ---------------------------------------------------------------------------
// Clock and date: real time of the client
// ---------------------------------------------------------------------------
// One timer per minute, set to the change of the minute - and only while the
// display is mounted. A hidden clock does not tick.
function useMinute() {
  const [now, setNow] = useState(() => new Date())

  useEffect(() => {
    let timer = 0
    function arm() {
      const d = new Date()
      timer = setTimeout(() => {
        setNow(new Date())
        arm()
      }, 60000 - (d.getSeconds() * 1000 + d.getMilliseconds()) + 20)
    }
    arm()
    return () => clearTimeout(timer)
  }, [])

  return now
}

// Time and date are two displays of their own, built like the chips (symbol
// and text), so they can be moved and hidden separately.
export function Clock({ def }) {
  const now = useMinute()
  const pattern = useHudSel('config', (c) => c.timePattern)
  // AM/PM takes the room of the symbol: the row of clock, id and date in saved layouts leaves no more.
  return (
    <Chip def={def} icon={!hasDayHalf(pattern)}>
      <span className="hud-num">{timeText(now, pattern)}</span>
    </Chip>
  )
}

export function DateChip({ def }) {
  const now = useMinute()
  const pattern = useHudSel('config', (c) => c.datePattern)
  return (
    <Chip def={def}>
      <span className="hud-num">
        {t('hud.date.format', {
          day: t('hud.date.day' + now.getDay()),
          date: dateText(now, pattern),
        })}
      </span>
    </Chip>
  )
}

// ---------------------------------------------------------------------------
// Compass. Each part is a component of its own with its own subscription: the
// degrees change constantly while looking around, the street name rarely.
// ---------------------------------------------------------------------------
function CompassDir() {
  return <span className="hud-compass__dir">{useHudSel('compass', (c) => (c ? c.dir : ''))}</span>
}

function CompassDeg() {
  return <span className="hud-num hud-muted">{pad3(useHudSel('compass', (c) => (c ? c.deg : 0)))}°</span>
}

function CompassText({ stateKey, muted }) {
  const text = useHud(stateKey)
  if (!text) return null
  return <span className={muted ? 'hud-muted' : undefined}>{text}</span>
}

export function Compass({ def }) {
  const dir = useG('cDir')
  const deg = useG('cDeg')
  const street = useG('cStreet')
  const area = useG('cArea')
  const postal = useG('cPostal')
  const hasPostal = useHudSel('postal', (p) => p !== false && p !== '' && p != null)

  const groups = []
  if (dir || deg) {
    groups.push(
      <span key="d" className="hud-compass__g">
        {dir && <CompassDir />}
        {deg && <CompassDeg />}
      </span>,
    )
  }
  if (street || area) {
    groups.push(
      <span key="s" className="hud-compass__g">
        {street && <CompassText stateKey="street" />}
        {area && <CompassText stateKey="area" muted />}
      </span>,
    )
  }
  if (postal && hasPostal) {
    groups.push(
      <span key="p" className="hud-compass__g hud-num">
        <CompassText stateKey="postal" />
      </span>,
    )
  }
  if (!groups.length) return null

  return (
    <Frame def={def}>
      <div className="hud-panel hud-compass">{groups}</div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Weapon
// ---------------------------------------------------------------------------
export function Weapon({ def }) {
  const w = useHud('weapon')
  if (!w) return null
  const hasAmmo = typeof w.clip === 'number'
  return (
    <Frame def={def}>
      <div className="hud-panel hud-weapon">
        <span>{w.label}</span>
        {hasAmmo && (
          <span className="hud-num">
            {w.clip}
            {typeof w.reserve === 'number' && <span className="hud-muted"> / {w.reserve}</span>}
          </span>
        )}
      </div>
    </Frame>
  )
}
