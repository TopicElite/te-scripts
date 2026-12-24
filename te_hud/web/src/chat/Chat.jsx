import { memo, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import Frame from '../hud/Frame'
import { fetchNui } from '../hooks/useNui'
import { useHud } from '../store/hud'
import { useG, useLayout } from '../store/layout'
import { useViewport } from '../hud/viewport'
import { offsetScale } from '../hud/spread'
import { chat, useChat } from './store'
import { renderMessage, stripCodes, suggest } from './format'
import { chatSize, roomBelow, suggestRoom } from './size'
import { mapRect } from '../hud/mapbox'
import { t } from '../i18n'
import './chat.css'

/**
 * The chat window: message lines, and while the player types, the input with
 * history and command suggestions.
 *
 * Display mode (layout g.chatMode, set by the player): 'fade' shows the lines
 * for Config.Chat.fadeSeconds after the last message, 'always' keeps them,
 * 'never' only while typing. The input always shows when Lua opens it.
 *
 * Keys in the input: Enter sends, Esc closes, Up/Down walk the history, Tab
 * takes the selected suggestion (Shift+Tab the one before), PageUp/PageDown
 * scroll the lines.
 *
 * The lines have a fixed height (layout w.chat.h, size.js) and the suggestions
 * hang below the input outside of the flow, so nothing the player types moves
 * the input.
 */

const HISTORY_MAX = 50
// Kept outside the component: the input mounts anew every time it opens.
const history = []

const Line = memo(function Line({ entry, timestamps }) {
  const style = {}
  if (entry.color) style['--chat-c'] = entry.color
  if (entry.tagColor) style['--chat-tag'] = entry.tagColor
  let cls = 'chat-line'
  if (entry.solo) cls += ' is-solo'
  if (entry.multiline) cls += ' is-multi'
  return (
    <div className={cls} style={style}>
      {timestamps && <span className="chat-time hud-num">{entry.time}</span>}
      {entry.tag && <span className="chat-tag">{entry.tag}</span>}
      <span className="chat-body" dangerouslySetInnerHTML={{ __html: entry.html }} />
    </div>
  )
})

function Suggestions({ result, pick, max }) {
  const ref = useRef(null)

  // No scrollIntoView: it could scroll the stage as well.
  useLayoutEffect(() => {
    const el = ref.current
    const row = el && el.children[result.param < 0 ? pick : 0]
    if (!row) return
    if (row.offsetTop < el.scrollTop) el.scrollTop = row.offsetTop
    else if (row.offsetTop + row.offsetHeight > el.scrollTop + el.clientHeight) {
      el.scrollTop = row.offsetTop + row.offsetHeight - el.clientHeight
    }
  }, [result, pick])

  if (!result.list.length) return null
  return (
    <div ref={ref} className="chat-suggest" style={{ maxHeight: max + 'px' }}>
      {result.list.map((entry, i) => (
        <div key={entry.name} className={'chat-suggest__row' + (i === pick && result.param < 0 ? ' is-pick' : '')}>
          <div className="chat-suggest__head">
            <span className="chat-suggest__name">{entry.name}</span>
            {(entry.params || []).map((p, j) => (
              <span key={j} className={'chat-suggest__param' + (j === result.param ? ' is-on' : '')}>
                {'[' + stripCodes(p.name) + ']'}
              </span>
            ))}
          </div>
          {result.param >= 0 && entry.params && entry.params[result.param] && entry.params[result.param].help ? (
            <div className="chat-suggest__help">{stripCodes(entry.params[result.param].help)}</div>
          ) : entry.help ? (
            <div className="chat-suggest__help">{stripCodes(entry.help)}</div>
          ) : null}
        </div>
      ))}
    </div>
  )
}

function Input({ maxLength, scroll, listMax }) {
  const [value, setValue] = useState('')
  const [pick, setPick] = useState(0)
  const back = useRef(-1)
  const ref = useRef(null)
  const openedAt = useRef(performance.now())
  const custom = useChat((s) => s.suggestions)
  const commands = useChat((s) => s.commands)
  const result = useMemo(() => suggest(value, custom, commands), [value, custom, commands])

  useEffect(() => {
    if (ref.current) ref.current.focus()
  }, [])

  function close() {
    chat.set({ open: false })
    fetchNui('chatClose', {})
  }

  function send() {
    const text = value.trim()
    chat.set({ open: false })
    if (text && history[history.length - 1] !== text) {
      history.push(text)
      if (history.length > HISTORY_MAX) history.shift()
    }
    fetchNui('chatSend', { text })
  }

  function walk(step) {
    if (!history.length) return
    let i = back.current < 0 ? history.length : back.current
    i = Math.max(0, Math.min(history.length, i + step))
    back.current = i >= history.length ? -1 : i
    setValue(back.current < 0 ? '' : history[back.current])
  }

  function onKeyDown(e) {
    if (e.key === 'Enter') {
      e.preventDefault()
      send()
    } else if (e.key === 'Escape') {
      e.preventDefault()
      close()
    } else if (e.key === 'ArrowUp') {
      e.preventDefault()
      walk(-1)
    } else if (e.key === 'ArrowDown') {
      e.preventDefault()
      walk(1)
    } else if (e.key === 'Tab') {
      e.preventDefault()
      const list = result.list
      if (!list.length || result.param >= 0) return
      if (e.shiftKey) {
        setPick((pick - 1 + list.length) % list.length)
        return
      }
      const entry = list[Math.min(pick, list.length - 1)]
      if (value.toLowerCase() === entry.name.toLowerCase()) setPick((pick + 1) % list.length)
      else setValue(entry.name + ' ')
    } else if (e.key === 'PageUp' || e.key === 'PageDown') {
      e.preventDefault()
      scroll(e.key === 'PageUp' ? -1 : 1)
    }
  }

  return (
    <div className="chat-input-wrap">
      <div className="chat-input">
        <input
          ref={ref}
          value={value}
          maxLength={maxLength}
          spellCheck={false}
          placeholder={t('chat.placeholder')}
          onChange={(e) => {
            // The key that opened the chat can still arrive as a character once the input has the focus.
            if (!value && e.target.value.length === 1 && performance.now() - openedAt.current < 150) return
            setValue(e.target.value)
            setPick(0)
            back.current = -1
          }}
          onKeyDown={onKeyDown}
          onBlur={() => ref.current && ref.current.focus()}
        />
        <span className="chat-input__count hud-num">{maxLength - value.length}</span>
      </div>
      <Suggestions result={result} pick={pick} max={listMax} />
    </div>
  )
}

/** Sample lines for edit mode, so the window can be placed without traffic. */
function sampleLines() {
  return [
    { id: 's1', time: '19:42', ...renderMessage({ args: [t('chat.sample.system')], templateId: 'te:system' }) },
    { id: 's2', time: '19:43', ...renderMessage({ args: [t('chat.sample.name1'), t('chat.sample.text1')] }) },
    { id: 's3', time: '19:43', ...renderMessage({ args: [t('chat.sample.name2'), t('chat.sample.text2')], tag: 'OOC', color: [160, 160, 160] }) },
    { id: 's4', time: '19:44', ...renderMessage({ args: [t('chat.sample.name1'), t('chat.sample.action')], templateId: 'te:action', tag: 'ME', color: [201, 164, 224], tagColor: [201, 164, 224] }) },
  ]
}

/** Fading: true while the last message is younger than `seconds`. */
function useRecent(lastAt, seconds) {
  const [, tick] = useState(0)
  const left = lastAt + seconds * 1000 - performance.now()
  useEffect(() => {
    if (left <= 0) return undefined
    const timer = setTimeout(() => tick((n) => n + 1), left + 30)
    return () => clearTimeout(timer)
  }, [lastAt, left > 0])
  return left > 0
}

export default function Chat({ def }) {
  const edit = useHud('edit')
  const mode = useG('chatMode') || 'fade'
  const open = useChat((s) => s.open)
  const hidden = useChat((s) => s.hidden)
  const messages = useChat((s) => s.messages)
  const config = useChat((s) => s.config)
  const lastAt = useChat((s) => s.lastAt)
  const recent = useRecent(lastAt, Number(config.fadeSeconds) || 10)
  const list = useRef(null)
  const box = useRef(null)
  const pinned = useRef(true)
  const vp = useViewport()
  const globalScale = useG('scale')
  const entry = useLayout((l) => l.w[def.id]) || def.fallback
  const mapBox = useLayout((l) => l.w.minimap)
  const mapMode = useG('mapMode')
  const mapScale = useG('mapScale')
  const scale = (def.fixedScale ? 1 : globalScale / 100) * ((entry.scale || 100) / 100)
  const spread = offsetScale(def, globalScale)
  const size = chatSize({ ...entry, x: entry.x * spread, y: entry.y * spread }, scale, vp)
  const typing = open && !edit
  const [room, setRoom] = useState({ lift: 0, max: 0 })

  const lines = edit ? sampleLines() : messages
  const showLines = edit || open || (!hidden && (mode === 'always' || (mode === 'fade' && recent)))

  // New lines scroll to the bottom unless the player has scrolled up to read.
  useLayoutEffect(() => {
    const el = list.current
    if (el && pinned.current) el.scrollTop = el.scrollHeight
  }, [lines, showLines])

  useEffect(() => {
    if (!open) pinned.current = true
  }, [open])

  // Once per opening (and when the screen or the size changes): measured
  // before the first paint, so the input appears where it stays.
  useLayoutEffect(() => {
    const el = box.current
    if (!typing || !el) {
      setRoom((r) => (r.lift ? { lift: 0, max: r.max } : r))
      return
    }
    el.style.transform = ''
    const rect = el.getBoundingClientRect()
    const win = { left: rect.left / vp.zoom, right: rect.right / vp.zoom, bottom: rect.bottom / vp.zoom }
    const map = mapRect(mapBox, { mapMode, mapScale }, vp)
    const next = suggestRoom(roomBelow(win, map, vp.h) / scale, rect.top / vp.zoom / scale)
    el.style.transform = next.lift ? 'translateY(-' + next.lift + 'px)' : ''
    setRoom(next)
  }, [typing, vp, scale, size.w, size.h, entry.ax, entry.ay, entry.x, entry.y, mapBox, mapMode, mapScale])

  function scroll(direction) {
    const el = list.current
    if (!el) return
    el.scrollTop += direction * el.clientHeight * 0.8
    pinned.current = el.scrollTop + el.clientHeight >= el.scrollHeight - 4
  }

  if (!edit && !open && (hidden || mode === 'never' || !messages.length)) return null

  return (
    <Frame def={def} className={'chat' + (typing ? ' is-typing' : '')}>
      <div ref={box} className={'chat-box' + (open ? ' is-open' : '')}
        style={{ width: size.w + 'px', transform: room.lift ? 'translateY(-' + room.lift + 'px)' : undefined }}>
        <div className={'chat-area' + (entry.ay === 't' ? ' is-top' : '')} style={{ height: size.h + 'px' }}>
          <div ref={list} className={'chat-lines' + (showLines ? '' : ' is-faded')}>
            {lines.map((line) => (
              <Line key={line.id} entry={line} timestamps={!!config.timestamps} />
            ))}
          </div>
        </div>
        {typing && <Input maxLength={Number(config.maxLength) || 256} scroll={scroll} listMax={room.max} />}
        {edit && (
          <div className="chat-input chat-input--sample">
            <span className="hud-muted">{t('chat.placeholder')}</span>
          </div>
        )}
      </div>
    </Frame>
  )
}
