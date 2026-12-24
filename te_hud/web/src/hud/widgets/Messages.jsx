import { useEffect, useRef, useState } from 'react'
import Frame from '../Frame'
import { Ic } from '../icons'
import { num } from '../format'
import { SAMPLE_AD, SAMPLE_NOTES } from '../sample'
import { dropAnnounce, dropNotify, hud, leaveAnnounce, leaveNotify, useHud } from '../../store/hud'
import { useG, useLayout } from '../../store/layout'
import { t as tr } from '../../i18n'

/**
 * Everything that comes and goes again: notifications, announcements, key
 * hint, progress.
 *
 * Motion: enter 180 ms from the edge the stack sits at, leave 140 ms back
 * there. Class based with two rAF, no @starting-style (CEF). The countdown
 * bar is ONE transition on transform over the whole run time - it runs on
 * the compositor, not in JS.
 */

const LEAVE_MS = 140

/** Becomes true two frames after mount. Without the two frames the browser
 *  merges start and end state and shows no transition. */
function useEntered() {
  const [entered, setEntered] = useState(false)
  useEffect(() => {
    let b = 0
    const a = requestAnimationFrame(() => {
      b = requestAnimationFrame(() => setEntered(true))
    })
    return () => {
      cancelAnimationFrame(a)
      cancelAnimationFrame(b)
    }
  }, [])
  return entered
}

function Life({ ms, fixed }) {
  const entered = useEntered()
  const style = fixed
    ? { transform: 'scaleX(.6)' }
    : { transform: entered ? 'scaleX(0)' : 'scaleX(1)', transition: 'transform ' + ms + 'ms linear' }
  return <span className="hud-life" style={style} />
}

/** Schedules expiry and exit of a card. */
function useLifetime(item, leave, drop) {
  useEffect(() => {
    if (item.sample || item.leaving) return undefined
    const t = setTimeout(() => leave(item.key), item.duration)
    return () => clearTimeout(t)
  }, [item.key, item.rev, item.leaving, item.sample, item.duration, leave])

  useEffect(() => {
    if (!item.leaving) return undefined
    const t = setTimeout(() => drop(item.key), LEAVE_MS + 20)
    return () => clearTimeout(t)
  }, [item.key, item.leaving, drop])
}

function enterClass(base, entered, leaving) {
  let cls = base + ' hud-enter'
  if (entered && !leaving) cls += ' hud-enter--in'
  if (leaving) cls += ' is-leaving'
  return cls
}

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------
const KIND = {
  info: 'info', inform: 'info', success: 'ok', warning: 'warn', warn: 'warn', error: 'err',
}

function Toast({ item, from }) {
  const entered = useEntered()
  useLifetime(item, leaveNotify, dropNotify)
  const icon = KIND[item.kind] || 'info'

  return (
    <div className={enterClass('hud-toast hud-toast--' + icon, entered, item.leaving)} data-from={from}>
      <Ic n={icon} />
      <div className="hud-toast__body">
        {item.title && <div className="hud-toast__ti">{item.title}</div>}
        {item.text && <div className="hud-toast__tx">{item.text}</div>}
      </div>
      <Life key={item.rev} ms={item.duration} fixed={item.sample} />
    </div>
  )
}

export function Notify({ def }) {
  const real = useHud('notify')
  const edit = useHud('edit')
  const ax = useLayout((l) => (l.w[def.id] ? l.w[def.id].ax : 'l'))
  const ay = useLayout((l) => (l.w[def.id] ? l.w[def.id].ay : 't'))
  // In edit mode samples are shown until a test notification arrives.
  const list = edit && !real.length ? SAMPLE_NOTES : real
  if (!list.length) return null

  return (
    <Frame def={def}>
      <div className={'hud-toasts' + (ay === 'b' ? ' is-up' : '')}>
        {list.map((item) => (
          <Toast key={item.key} item={item} from={ax} />
        ))}
      </div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Announcements: own stack, top centre
// ---------------------------------------------------------------------------
function AnnounceCard({ item }) {
  const entered = useEntered()
  useLifetime(item, leaveAnnounce, dropAnnounce)

  return (
    <div className={enterClass('hud-announce', entered, item.leaving)}>
      <Ic n="megaphone" />
      <div className="hud-toast__body">
        {item.title && <div className="hud-announce__ti">{item.title}</div>}
        {item.text && <div className="hud-announce__tx">{item.text}</div>}
      </div>
      <Life ms={item.duration} fixed={item.sample} />
    </div>
  )
}

export function Announce({ def }) {
  const list = useHud('announce')
  if (!list || !list.length) return null
  return (
    <Frame def={def}>
      <div className="hud-announces">
        {list.map((item) => (
          <AnnounceCard key={item.key} item={item} />
        ))}
      </div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Ads from Life Invader: profile picture and name of the account.
// ---------------------------------------------------------------------------

/** "#ffffff" or "R, G, B" -> CSS colour; otherwise empty (base colour). */
function adColor(v) {
  v = String(v || '').trim()
  if (/^#[0-9a-f]{3,8}$/i.test(v)) return v
  const m = v.match(/^(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})$/)
  return m ? 'rgb(' + m[1] + ',' + m[2] + ',' + m[3] + ')' : ''
}

const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }

/** Escape first, then **bold** and *italic* - like the ads in te_jobs. */
function adHtml(text) {
  return String(text || '')
    .replace(/[&<>"']/g, (c) => ESC[c])
    .replace(/\*\*(?=\S)([\s\S]*?\S)\*\*/g, '<strong>$1</strong>')
    .replace(/\*(?=[^\s*])([^*]*?[^\s*])\*/g, '<em>$1</em>')
}

function AdCard({ item }) {
  const entered = useEntered()
  const bg = adColor(item.bg)
  const tc = adColor(item.titleColor)
  const lc = adColor(item.labelColor)

  return (
    <div className={enterClass('hud-ad', entered, item.leaving)} style={bg ? { background: bg } : undefined}>
      {item.logo && <img className={'hud-ad__logo' + (item.round ? ' is-round' : '')} alt="" src={item.logo} />}
      <div className="hud-ad__body">
        <div className="hud-ad__from" style={lc ? { color: lc } : undefined}>{item.from}</div>
        {item.title && <div className="hud-ad__ti" style={tc ? { color: tc } : undefined}>{item.title}</div>}
        <div className="hud-ad__tx" style={lc ? { color: lc } : undefined} dangerouslySetInnerHTML={{ __html: adHtml(item.text) }} />
      </div>
    </div>
  )
}

export function Advert({ def }) {
  const real = useHud('ad')
  const edit = useHud('edit')
  const item = real || (edit ? SAMPLE_AD : null)
  if (!item) return null
  return (
    <Frame def={def}>
      <AdCard key={item.key} item={item} />
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Key hint. Appears while walking through the world, so very often: no
// motion.
// ---------------------------------------------------------------------------
// Further keys in the text ("[E] Use [X] Pocket") become key caps as well.
// Lua already takes out the first one (exports.lua, showText).
const KEY_RE = /\[([A-Za-z0-9]{1,6})\]/

// One group of cap and text per key; text without a key before it (e.g.
// "350 ml") is a group of its own.
function textGroups(key, text) {
  const bits = String(text).split(KEY_RE)
  const groups = []
  let cur = key ? { key, text: '' } : null
  for (let i = 0; i < bits.length; i++) {
    if (i % 2) {
      if (cur) groups.push(cur)
      cur = { key: bits[i], text: '' }
    } else {
      const bit = bits[i].trim()
      if (!bit) continue
      if (cur) cur.text = cur.text ? cur.text + ' ' + bit : bit
      else groups.push({ key: '', text: bit })
    }
  }
  if (cur) groups.push(cur)
  return groups
}

export function TextUi({ def }) {
  const t = useHud('textui')
  const dir = useG('tuiDir')
  if (!t || !t.text) return null
  return (
    <Frame def={def}>
      <div className={'hud-panel hud-textui' + (dir === 'col' ? ' is-col' : '')}>
        {textGroups(t.key, t.text).map((g, i) => (
          <span key={i} className="hud-textui__item">
            {g.key && <span className="hud-key">{g.key}</span>}
            {g.text && <span>{g.text}</span>}
          </span>
        ))}
      </div>
    </Frame>
  )
}

// ---------------------------------------------------------------------------
// Progress
// ---------------------------------------------------------------------------
function seconds(ms) {
  return num(Math.max(0, ms) / 1000, 1) + ' s'
}

function ProgressBody({ p }) {
  const entered = useEntered()
  const timeRef = useRef(null)
  const fixed = !!p.sample
  const ms = p.duration > 0 ? p.duration : 1000

  // The remaining time is text and cannot run via transform. Ten times per
  // second through a ref, without rerender, and only while the progress stands.
  useEffect(() => {
    if (fixed) return undefined
    const start = performance.now()
    const tick = setInterval(() => {
      if (timeRef.current) timeRef.current.textContent = seconds(ms - (performance.now() - start))
    }, 100)
    // If Lua does not report the end, the interface cleans up by itself.
    const end = setTimeout(() => {
      if (hud.getKey('progress') === p) hud.set({ progress: false })
    }, ms + 250)
    return () => {
      clearInterval(tick)
      clearTimeout(end)
    }
  }, [p, ms, fixed])

  const run = (delay, dur) =>
    fixed ? undefined : { transition: 'transform ' + dur + 'ms linear ' + delay + 'ms' }
  const time = (
    <span className="hud-num hud-muted" ref={timeRef}>
      {seconds(fixed ? 4200 : ms)}
    </span>
  )
  const cancel = p.canCancel ? (
    <span className="hud-prog__cancel">
      <span className="hud-key">{p.cancelKey || 'X'}</span>
      <span className="hud-muted">{tr('hud.progress.cancel')}</span>
    </span>
  ) : null

  if (p.style === 'circle') {
    // The ring fills via two halves that turn in one after the other. That
    // keeps it on transform; an animated stroke would be paint per frame.
    const a = fixed ? 'rotate(180deg)' : entered ? 'rotate(180deg)' : 'rotate(0deg)'
    const b = fixed ? 'rotate(29deg)' : entered ? 'rotate(180deg)' : 'rotate(0deg)'
    return (
      <div className="hud-prog hud-prog--circle">
        <div className="hud-ringp">
          <span className="hud-ringp__half is-a">
            <i style={{ transform: a, ...run(0, ms / 2) }} />
          </span>
          <span className="hud-ringp__half is-b">
            <i style={{ transform: b, ...run(ms / 2, ms / 2) }} />
          </span>
          <span className="hud-ringp__hole">{time}</span>
        </div>
        <div className="hud-panel hud-prog__side">
          <span className="hud-prog__label">{p.label}</span>
          {cancel}
        </div>
      </div>
    )
  }

  return (
    <div className="hud-panel hud-prog">
      <div className="hud-prog__head">
        <span className="hud-prog__label">{p.label}</span>
        {cancel}
        {time}
      </div>
      <div className="hud-prog__tr">
        <span style={{ transform: fixed ? 'scaleX(.58)' : entered ? 'scaleX(1)' : 'scaleX(0)', ...run(0, ms) }} />
      </div>
    </div>
  )
}

export function Progress({ def }) {
  const p = useHud('progress')
  if (!p) return null
  return (
    <Frame def={def}>
      <ProgressBody key={p.rev || 'p'} p={p} />
    </Frame>
  )
}
