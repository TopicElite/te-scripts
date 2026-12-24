import { useEffect, useMemo, useRef, useState } from 'react'
import ColorPicker from './ColorPicker'
import { Group, OptionControl, Segment, Slider, Toggle } from './Controls'
import { pushSettings, saveAndClose } from './persist'
import { setWidget } from '../hud/Frame'
import { Ic } from '../hud/icons'
import { GLOBAL_GROUPS, OPT } from '../hud/options'
import { BY_ID, REGISTRY, extDef } from '../hud/registry'
import { applyPreset, buildLayout, decodeLayout, defaultPresetId, encodeLayout, presetChoices, presetLabel, presetOf, resetLayout, setG } from '../hud/layoutModel'
import { fetchNui } from '../hooks/useNui'
import { hud, useHud, useHudSel } from '../store/hud'
import { isDisabled } from '../hud/disabled'
import { layoutStore, useG, useLayout } from '../store/layout'
import { createPortal } from 'react-dom'
import Radial, { RADIAL_PREVIEW } from '../surfaces/Radial'
import TargetPreview from './TargetPreview'
import { t } from '../i18n'

/**
 * Edit mode: a settings window built in TE UI 4.0 style.
 * The dragging itself lives in the frame of every display (hud/Frame.jsx).
 *
 * The window docks to the right edge of the screen so the centre of the
 * screen and the game stay free. A button in the header moves it to the left
 * edge (for displays that sit on the right). It can be dragged by the header
 * and collapsed to the header.
 *
 * Green: the active tab and the one primary button (rules 1 and 2). The
 * player colours that can be chosen freely apply only to HUD displays, never
 * to this window.
 */

const TABS = [
  ['look', 'editor.tab.look'],
  ['widgets', 'editor.tab.widgets'],
  ['profile', 'editor.tab.profile'],
]

function useAllDefs() {
  const ext = useHud('ext')
  const disabled = useHudSel('config', (c) => c.disabled)
  return useMemo(() => {
    const ids = ext && typeof ext === 'object' ? Object.keys(ext).sort() : []
    return REGISTRY.concat(ids.map((id, index) => extDef(id, index, ext[id]))).filter((def) => !isDisabled(def.module, disabled))
  }, [ext, disabled])
}

// ---------------------------------------------------------------------------
// Tab "Look": collapsible sections
// ---------------------------------------------------------------------------

// Open or closed, remembered until the NUI reloads. Not part of the layout.
const openSections = { preset: true }

/** State of a group as a short phrase, e.g. "Rounded · 100 %". */
function summarize(group, g) {
  if (!group.summary) {
    const toggles = group.options.filter((opt) => opt.type === 'toggle')
    return t('editor.summary.count', { on: toggles.filter((opt) => g[opt.key]).length, total: toggles.length })
  }
  return group.summary
    .map((key) => {
      const opt = OPT[key]
      const value = g[key]
      if (opt.type === 'slider') return value + (opt.unit ? ' ' + opt.unit : '')
      const hit = opt.choices.find((choice) => choice[0] === value)
      return hit ? hit[1] : ''
    })
    .filter(Boolean)
    .join(' · ')
}

// Preview of the radial menu while its section is open. As a portal into the
// body: the window has its own layer, inside it 'fixed' would not be the
// whole screen.
function RadialPreview() {
  return createPortal(
    <div className="sf-root sf-root--preview">
      <Radial id="preview" props={RADIAL_PREVIEW} emit={() => {}} leaving={false} preview />
    </div>,
    document.body,
  )
}

function Section({ id, title, summary, children, extra }) {
  const key = id || title
  const [open, setOpen] = useState(!!openSections[key])
  function toggle() {
    openSections[key] = !open
    setOpen(!open)
  }
  return (
    <section className={'hud-acc' + (open ? ' is-open' : '')}>
      <button type="button" className="hud-acc__head" aria-expanded={open} onClick={toggle}>
        <span className="hud-acc__title">{title}</span>
        <span className="hud-acc__sum">{summary}</span>
        <Ic n="down" className="hud-acc__chev" />
      </button>
      {open && <div className="hud-acc__body">{children}</div>}
      {open && extra}
    </section>
  )
}

function OptionSection({ group }) {
  const summary = useLayout((l) => summarize(group, l.g))
  return (
    <Section title={group.title} summary={summary} extra={group.preview === 'radial' ? <RadialPreview /> : group.preview === 'target' ? <TargetPreview /> : null}>
      {group.options.map((opt) => (
        <OptionControl key={opt.key} opt={opt} />
      ))}
    </Section>
  )
}

const LOOK_GROUPS = GLOBAL_GROUPS.filter((group) => group.place !== 'widgets')

// Copies a read-only text field; navigator.clipboard is missing in the NUI (no secure context).
function copyField(el) {
  if (!el) return false
  el.focus()
  el.select()
  try {
    return document.execCommand('copy')
  } catch (e) {
    return false
  }
}

/** Where a preset comes from, as a short phrase for the admin. */
function presetState(entry) {
  if (!entry.shipped) return t('editor.serverPreset.stateOwn')
  return entry.changed ? t('editor.serverPreset.stateChanged') : t('editor.serverPreset.stateShipped')
}

/**
 * Changing the one list of presets for everybody: only shown to admins (ACE of the server, server/presets.lua,
 * which checks every action again). Delete and reset ask first; deleting the default asks for the new one.
 */
function PresetAdmin({ admin }) {
  const layout = useLayout((l) => l)
  const result = useHud('presetResult')
  const [label, setLabel] = useState('')
  const [busy, setBusy] = useState(false)
  const [confirm, setConfirm] = useState(null)
  const [nextDefault, setNextDefault] = useState('')
  const snippetRef = useRef(null)
  const confirmRef = useRef(null)
  const resultRef = useRef(null)
  const [copied, setCopied] = useState('')

  // The admin part sits low in a scrolling window: a question or an answer
  // below the fold looked as if the click did nothing.
  useEffect(() => {
    const el = confirmRef.current
    if (!el) return
    el.scrollIntoView({ block: 'nearest' })
    // Focus the choice of the new default, else Cancel: Enter must not delete.
    const first = el.querySelector(confirm.needsDefault ? 'button' : '[data-cancel]')
    if (first) first.focus({ preventScroll: true })
  }, [confirm])
  useEffect(() => {
    if (result && resultRef.current) resultRef.current.scrollIntoView({ block: 'nearest' })
  }, [result])

  function send(name, body) {
    setBusy(true)
    setCopied('')
    setConfirm(null)
    hud.set({ presetResult: null })
    fetchNui(name, body)
      .catch(() => hud.set({ presetResult: { ok: false, code: 'failed', snippet: '' } }))
      .finally(() => setBusy(false))
  }

  const name = label.trim()
  const current = presetOf(layout)
  const currentName = current ? presetLabel(current) : ''
  const isDefault = !!current && current.id === defaultPresetId()
  const others = presetChoices().filter((choice) => !current || choice[0] !== current.id)
  const currentId = current ? current.id : ''

  // A name typed for one preset must not rename the next one picked.
  useEffect(() => setLabel(''), [currentId])

  function ask(op) {
    setNextDefault('')
    setConfirm({ op, id: current.id, name: currentName, needsDefault: op === 'delete' && isDefault })
  }

  return (
    <Group title={t('editor.serverPreset.admin')}>
      <p className="te-meta hud-note">
        {admin.store === 'channel' ? t('editor.serverPreset.noteChannel') : t('editor.serverPreset.noteFile')}
      </p>
      {current ? (
        <p className="te-meta hud-note">
          {t('editor.serverPreset.selected', { name: currentName })} · {presetState(current)}
          {isDefault ? ' · ' + t('editor.serverPreset.isDefault') : ''}
        </p>
      ) : (
        <p className="te-meta hud-note">{t('editor.serverPreset.none')}</p>
      )}
      <span className="te-label">{t('editor.serverPreset.name')}</span>
      <div className="te-field">
        <input type="text" maxLength={40} value={label} placeholder={currentName}
          aria-label={t('editor.serverPreset.name')} onChange={(e) => setLabel(e.target.value)} />
      </div>
      <div className="hud-actions">
        {current && (
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={busy}
            onClick={() => send('savePreset', { id: current.id, layout: JSON.stringify(layout) })}>
            <span>{t('editor.serverPreset.update', { name: currentName })}</span>
          </button>
        )}
        {current && (
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={busy || !name || name === currentName}
            onClick={() => send('renamePreset', { id: current.id, label: name })}>
            <span>{t('editor.serverPreset.rename')}</span>
          </button>
        )}
        <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={busy || !name}
          onClick={() => send('savePreset', { label: name, layout: JSON.stringify(layout) })}>
          <span>{t('editor.serverPreset.save')}</span>
        </button>
      </div>
      {current && (
        <div className="hud-actions">
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" disabled={busy || isDefault}
            onClick={() => send('setDefault', { id: current.id })}>
            <span>{t('editor.serverPreset.default')}</span>
          </button>
          {current.shipped && current.changed && (
            <button type="button" className="te-btn te-btn--ghost te-btn--sm" disabled={busy} onClick={() => ask('reset')}>
              <span>{t('editor.serverPreset.reset', { name: currentName })}</span>
            </button>
          )}
          <button type="button" className="te-btn te-btn--ghost te-btn--sm" disabled={busy || others.length === 0}
            onClick={() => ask('delete')}>
            <span>{t('editor.serverPreset.delete', { name: currentName })}</span>
          </button>
        </div>
      )}
      {confirm && (
        <div ref={confirmRef} className="hud-confirm" role="alertdialog" aria-label={t('editor.serverPreset.confirmTitle')}
          onKeyDown={(e) => {
            // Esc answers the question; it must not close the whole window.
            if (e.key !== 'Escape') return
            e.stopPropagation()
            setConfirm(null)
          }}>
          <p className="te-meta hud-note">
            {t(confirm.op === 'delete' ? 'editor.serverPreset.confirmDelete' : 'editor.serverPreset.confirmReset', { name: confirm.name })}
          </p>
          {confirm.needsDefault && (
            <>
              <span className="te-label">{t('editor.serverPreset.newDefault', { name: confirm.name })}</span>
              <Segment value={nextDefault} choices={others} label={t('editor.serverPreset.newDefault', { name: confirm.name })} onChange={setNextDefault} />
            </>
          )}
          <div className="hud-actions">
            <button type="button" className="te-btn te-btn--danger te-btn--sm" disabled={busy || (confirm.needsDefault && !nextDefault)}
              onClick={() => send(confirm.op === 'delete' ? 'deletePreset' : 'resetPreset',
                confirm.needsDefault ? { id: confirm.id, default: nextDefault } : { id: confirm.id })}>
              <span>{t(confirm.op === 'delete' ? 'editor.serverPreset.confirmYesDelete' : 'editor.serverPreset.confirmYesReset')}</span>
            </button>
            <button type="button" className="te-btn te-btn--ghost te-btn--sm" data-cancel onClick={() => setConfirm(null)}>
              <span>{t('editor.serverPreset.cancel')}</span>
            </button>
          </div>
        </div>
      )}
      {result && <p ref={resultRef} className={result.ok ? 'te-meta' : 'hud-error'}>{t('editor.serverPreset.result.' + result.code)}</p>}
      {result && result.snippet && (
        <>
          <p className="te-meta hud-note">{t('editor.serverPreset.snippetNote')}</p>
          <textarea ref={snippetRef} className="hud-code" readOnly value={result.snippet} spellCheck="false"
            aria-label={t('editor.serverPreset.snippet')} onFocus={(e) => e.target.select()} />
          <div className="hud-actions">
            <button type="button" className="te-btn te-btn--secondary te-btn--sm"
              onClick={() => setCopied(copyField(snippetRef.current) ? t('editor.profile.copied') : t('editor.profile.selected'))}>
              <span>{t('editor.profile.copy')}</span>
            </button>
            {copied && <span className="te-meta">{copied}</span>}
          </div>
        </>
      )}
    </Group>
  )
}

function LookTab() {
  const layout = useLayout((l) => l)
  const admin = useHud('presetAdmin')
  useHud('presetsRev')
  const choices = presetChoices()
  const current = presetOf(layout)
  const defaultId = defaultPresetId()
  const defaultChoice = choices.find((choice) => choice[0] === defaultId)
  return (
    <>
      <Section id="preset" title={t('editor.preset.title')} summary={current ? presetLabel(current) : t('editor.preset.own')}>
        <Segment value={current ? current.id : ''} choices={choices} label={t('editor.preset.title')} onChange={applyPreset} />
        <p className="te-meta hud-note">{t('editor.preset.note')}</p>
        {defaultChoice && <p className="te-meta hud-note">{t('editor.preset.default', { name: defaultChoice[1] })}</p>}
        {admin && <PresetAdmin admin={admin} />}
      </Section>
      {LOOK_GROUPS.map((group) => (
        <OptionSection key={group.title} group={group} />
      ))}
    </>
  )
}

// ---------------------------------------------------------------------------
// Tab "Displays": grid, then the list by category. The details of the
// selected display sit directly below its row.
// ---------------------------------------------------------------------------

// `order` only where the reading order differs from the registry.
const WIDGET_GROUPS = [
  { key: 'status' },
  { key: 'player' },
  { key: 'world', order: ['compass', 'minimap', 'voice', 'voicecard'] },
  { key: 'vehicle', order: ['speedo', 'weapon', 'crosshair'] },
  { key: 'messages' },
]

function groupDefs(defs) {
  const known = {}
  const out = WIDGET_GROUPS.map((group) => {
    known[group.key] = true
    const list = defs.filter((d) => d.group === group.key)
    if (group.order) {
      const rank = (d) => {
        const i = group.order.indexOf(d.id)
        return i < 0 ? group.order.length : i
      }
      list.sort((a, b) => rank(a) - rank(b))
    }
    return { key: group.key, title: t('editor.group.' + group.key), defs: list }
  })
  out.push({ key: 'rest', title: t('editor.group.rest'), defs: defs.filter((d) => !known[d.group]) })
  return out.filter((group) => group.defs.length > 0)
}

function GridBar() {
  const grid = useG('grid')
  const size = useG('gridSize')
  const opt = OPT.gridSize
  return (
    <div className="hud-gridbar">
      <Toggle value={grid} label={OPT.grid.label} onChange={(on) => setG('grid', on)} />
      {grid && (
        <label className="hud-gridbar__size">
          <span className="te-label">{t('editor.size')}</span>
          <span className="te-slider">
            <input type="range" min={opt.min} max={opt.max} step={opt.step} value={size} aria-label={opt.label}
              onChange={(e) => setG('gridSize', Number(e.target.value))} />
          </span>
          <span className="te-num te-meta">{size}</span>
        </label>
      )}
    </div>
  )
}

function WidgetItem({ def, selected }) {
  const hidden = useLayout((l) => !!(l.w[def.id] && l.w[def.id].hidden))
  const ref = useRef(null)

  // Also after a click on the screen: bring the row into view.
  useEffect(() => {
    if (selected && ref.current) ref.current.scrollIntoView({ block: 'nearest' })
  }, [selected])

  return (
    <div ref={ref} className={'hud-witem' + (selected ? ' is-selected' : '')}>
      <div className="hud-wrow">
        <button type="button" className="hud-wrow__name" aria-expanded={selected}
          onClick={() => hud.set({ sel: selected ? null : def.id })}>
          <span className="hud-wrow__text">{def.name}</span>
          <Ic n="down" className="hud-wrow__chev" />
        </button>
        {def.required ? (
          <span className="te-meta hud-wrow__fixed" title={t('editor.widget.requiredTitle')}>{t('editor.widget.required')}</span>
        ) : (
          <Toggle value={!hidden} label="" ariaLabel={t('editor.widget.show', { name: def.name })} onChange={(on) => setWidget(def.id, { hidden: !on }, def.fallback)} />
        )}
      </div>
      {selected && <WidgetDetail def={def} />}
    </div>
  )
}

// Dark backgrounds for quick choice. Light ones work through the field, but
// are rarely readable under white text.
const BG_PALETTE = ['#131412', '#0c0d0c', '#14251b', '#121c2b', '#1f1530', '#2a1412', '#2a2112', '#1a2026']

/**
 * Opacity and colour of the background for this display only. Without its
 * own values it follows "Background of the displays" from the Look tab.
 */
function BackgroundControl({ def, entry }) {
  const globalBg = useG('bg')
  const own = Number.isFinite(entry.bgA) || !!entry.bgColor || !!entry.bgGlow
  return (
    <div className="hud-opt">
      <Slider label={t('editor.bg.opacity')} min={0} max={100} step={2} unit="%"
        value={Number.isFinite(entry.bgA) ? entry.bgA : globalBg}
        onChange={(v) => setWidget(def.id, { bgA: v }, def.fallback)} />
      <span className="te-label">{t('editor.bg.color')}</span>
      <ColorPicker
        key={def.id + ':bg'}
        value={entry.bgColor}
        fallbackToken="--te-bark-900"
        minV={0}
        palette={BG_PALETTE}
        onChange={(hex) => setWidget(def.id, { bgColor: hex }, def.fallback)}
        onReset={() => setWidget(def.id, { bgColor: undefined }, def.fallback)}
      />
      <Toggle value={!!entry.bgGlow} label={t('editor.glow')} onChange={(on) => setWidget(def.id, { bgGlow: on || undefined }, def.fallback)} />
      <div className="hud-actions">
        <button type="button" className="te-btn te-btn--ghost te-btn--sm" disabled={!own}
          onClick={() => setWidget(def.id, { bgA: undefined, bgColor: undefined, bgGlow: undefined }, def.fallback)}>
          <span>{t('editor.bg.reset')}</span>
        </button>
      </div>
    </div>
  )
}

function WidgetDetail({ def }) {
  const entry = useLayout((l) => l.w[def.id]) || def.fallback
  const preset = useLayout((l) => l.preset)

  function resetPosition() {
    const base = buildLayout(preset).w[def.id] || def.fallback
    setWidget(def.id, { ax: base.ax, ay: base.ay, x: base.x, y: base.y }, def.fallback)
  }

  return (
    <div className="hud-wdetail">
      {!def.noScale && (
        <Slider label={t('editor.size')} min={def.minScale || 50} max={200} step={5} unit="%" value={entry.scale || 100}
          onChange={(v) => setWidget(def.id, { scale: v }, def.fallback)} />
      )}
      {def.size && ['w', 'h'].map((key) => (
        <Slider key={key} label={t(key === 'w' ? 'editor.width' : 'editor.height')} min={def.size[key].min} max={def.size[key].max}
          step={10} value={Number.isFinite(entry[key]) ? entry[key] : def.size[key].value}
          onChange={(v) => setWidget(def.id, { [key]: v }, def.fallback)} />
      ))}
      {def.color && (
        <div className="hud-opt">
          <span className="te-label">{t('editor.color')}</span>
          <ColorPicker
            key={def.id}
            value={entry.color}
            fallbackToken={def.color}
            fallbackHex={def.suggest}
            onChange={(hex) => setWidget(def.id, { color: hex }, def.fallback)}
            onReset={() => setWidget(def.id, { color: undefined }, def.fallback)}
          />
          <Toggle value={!!entry.glow} label={t('editor.glow')} onChange={(on) => setWidget(def.id, { glow: on }, def.fallback)} />
        </div>
      )}
      {!def.noBg && <BackgroundControl def={def} entry={entry} />}
      {(def.options || []).map((opt) => (
        <OptionControl key={opt.key || opt.label} opt={opt} />
      ))}
      {def.locked ? (
        <p className="te-meta hud-note">{t('editor.widget.locked')}</p>
      ) : (
        <div className="hud-actions">
          <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={resetPosition}>
            <span>{t('editor.widget.resetPosition')}</span>
          </button>
          {def.size && (
            <button type="button" className="te-btn te-btn--ghost te-btn--sm" disabled={entry.w === undefined && entry.h === undefined}
              onClick={() => setWidget(def.id, { w: undefined, h: undefined }, def.fallback)}>
              <span>{t('editor.widget.resetSize')}</span>
            </button>
          )}
        </div>
      )}
    </div>
  )
}

function WidgetsTab({ defs }) {
  const sel = useHud('sel')
  const groups = useMemo(() => groupDefs(defs), [defs])
  return (
    <>
      <GridBar />
      <p className="te-meta hud-note">{t('editor.widgets.note')}</p>
      {groups.map((group) => (
        <section key={group.key} className="hud-wgroup">
          <h2 className="hud-wgroup__title">{group.title}</h2>
          <div className="hud-wlist">
            {group.defs.map((d) => (
              <WidgetItem key={d.id} def={d} selected={d.id === sel} />
            ))}
          </div>
        </section>
      ))}
    </>
  )
}

// ---------------------------------------------------------------------------
// Tab "Profile": share the layout as a code
// ---------------------------------------------------------------------------
function ProfileTab() {
  const layout = useLayout((l) => l)
  const code = useMemo(() => encodeLayout(layout), [layout])
  const outRef = useRef(null)
  const [copied, setCopied] = useState('')
  const [input, setInput] = useState('')
  const [error, setError] = useState('')

  function copy() {
    const el = outRef.current
    el.focus()
    el.select()
    let ok = false
    // navigator.clipboard needs a secure context and is missing in the NUI;
    // execCommand is the way that works there.
    try {
      ok = document.execCommand('copy')
    } catch (e) {
      ok = false
    }
    setCopied(ok ? t('editor.profile.copied') : t('editor.profile.selected'))
  }

  function apply() {
    const next = decodeLayout(input)
    if (!next) {
      setError(t('editor.profile.broken'))
      return
    }
    layoutStore.replace(next)
    setInput('')
    setError('')
    setCopied('')
  }

  return (
    <>
      <Group title={t('editor.profile.share')}>
        <p className="te-meta hud-note">{t('editor.profile.shareNote')}</p>
        <textarea ref={outRef} className="hud-code" readOnly value={code} spellCheck="false" aria-label={t('editor.profile.yourCode')}
          onFocus={(e) => e.target.select()} />
        <div className="hud-actions">
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" onClick={copy}>
            <span>{t('editor.profile.copy')}</span>
          </button>
          {copied && <span className="te-meta">{copied}</span>}
        </div>
      </Group>
      <Group title={t('editor.profile.import')}>
        <p className="te-meta hud-note">{t('editor.profile.importNote')}</p>
        <textarea className="hud-code" value={input} spellCheck="false" placeholder={t('editor.profile.paste')}
          aria-label={t('editor.profile.otherCode')} onChange={(e) => { setInput(e.target.value); setError('') }} />
        {error && <p className="hud-error">{error}</p>}
        <div className="hud-actions">
          <button type="button" className="te-btn te-btn--secondary te-btn--sm" onClick={apply} disabled={!input.trim()}>
            <span>{t('editor.profile.import')}</span>
          </button>
        </div>
      </Group>
    </>
  )
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

// Screen edge the window docks to. Remembered until the NUI reloads.
let dockSide = 'r'

function Panel() {
  const [tab, setTab] = useState('look')
  const [collapsed, setCollapsed] = useState(false)
  const [side, setSide] = useState(dockSide)
  const [confirmReset, setConfirmReset] = useState(false)
  const [entered, setEntered] = useState(false)
  const sel = useHud('sel')
  const defs = useAllDefs()
  const panelRef = useRef(null)
  const offset = useRef({ x: 0, y: 0 })
  const drag = useRef(null)

  // Fade only, no movement: the window is opened by a key.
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

  // Whoever clicks a display wants to adjust it.
  useEffect(() => {
    if (sel) setTab('widgets')
  }, [sel])

  // Live preview for Lua: minimap, unit, visible modules.
  useEffect(() => {
    let timer = 0
    const off = layoutStore.subscribe(() => {
      clearTimeout(timer)
      timer = setTimeout(pushSettings, 120)
    })
    return () => {
      clearTimeout(timer)
      off()
    }
  }, [])

  // ESC always closes. Arrow keys nudge the selected display.
  useEffect(() => {
    function onKey(e) {
      if (e.key === 'Escape') {
        e.preventDefault()
        saveAndClose()
        return
      }
      const step = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key]
      const id = hud.getKey('sel')
      const tag = e.target && e.target.tagName
      if (!step || !id || tag === 'INPUT' || tag === 'TEXTAREA') return
      const l = layoutStore.get()
      const def = BY_ID[id]
      if (def && def.locked) return
      const pos = l.w[id] || (def && def.fallback)
      if (!pos) return
      e.preventDefault()
      const by = e.shiftKey ? 1 : l.g.grid ? l.g.gridSize : 5
      setWidget(id, {
        x: pos.x + step[0] * by * (pos.ax === 'r' ? -1 : 1),
        y: pos.y + step[1] * by * (pos.ay === 'b' ? -1 : 1),
      })
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [])

  useEffect(() => {
    if (!confirmReset) return undefined
    const timer = setTimeout(() => setConfirmReset(false), 4000)
    return () => clearTimeout(timer)
  }, [confirmReset])

  // Dragging by the header. Directly via transform, without a rerender.
  function onHeadDown(e) {
    if (e.button !== 0 || e.target.closest('button')) return
    drag.current = { sx: e.clientX, sy: e.clientY, ox: offset.current.x, oy: offset.current.y }
    e.currentTarget.setPointerCapture(e.pointerId)
  }
  function onHeadMove(e) {
    const d = drag.current
    if (!d) return
    const el = panelRef.current
    const rect = el.getBoundingClientRect()
    let x = d.ox + e.clientX - d.sx
    let y = d.oy + e.clientY - d.sy
    // The header stays on screen, otherwise the window can no longer be grabbed.
    const left = rect.left - offset.current.x
    const top = rect.top - offset.current.y
    x = Math.max(-left, Math.min(window.innerWidth - rect.width - left, x))
    y = Math.max(-top, Math.min(window.innerHeight - 48 - top, y))
    offset.current = { x, y }
    el.style.transform = 'translate(' + x + 'px,' + y + 'px)'
  }
  function onHeadUp() {
    drag.current = null
  }

  // Move to the other edge. A dragged window docks cleanly again.
  function switchSide() {
    dockSide = side === 'r' ? 'l' : 'r'
    offset.current = { x: 0, y: 0 }
    panelRef.current.style.transform = ''
    setSide(dockSide)
  }

  function reset() {
    if (!confirmReset) {
      setConfirmReset(true)
      return
    }
    resetLayout()
    hud.set({ sel: null })
    setConfirmReset(false)
  }

  let cls = 'te-panel hud-editor__panel te-enter'
  if (entered) cls += ' te-enter--in'
  if (collapsed) cls += ' is-collapsed'
  if (side === 'l') cls += ' is-left'

  return (
    <section ref={panelRef} className={cls} aria-label={t('editor.title')}>
      <header className="te-masthead hud-editor__head" onPointerDown={onHeadDown} onPointerMove={onHeadMove}
        onPointerUp={onHeadUp} onPointerCancel={onHeadUp}>
        <span className="te-masthead__scale" aria-hidden="true" />
        <div className="te-masthead__titles">
          <h1 className="te-h3">{t('editor.title')}</h1>
          <span className="te-masthead__sub">{t('editor.subtitle')}</span>
        </div>
        <div className="te-masthead__right hud-editor__tools">
          <button type="button" className="te-btn te-btn--ghost te-btn--icon te-btn--sm"
            aria-label={side === 'r' ? t('editor.dockLeft') : t('editor.dockRight')} onClick={switchSide}>
            <Ic n={side === 'r' ? 'left' : 'right'} />
          </button>
          <button type="button" className="te-btn te-btn--ghost te-btn--icon te-btn--sm"
            aria-label={collapsed ? t('editor.expand') : t('editor.collapse')} onClick={() => setCollapsed(!collapsed)}>
            <Ic n={collapsed ? 'down' : 'up'} />
          </button>
          <button type="button" className="te-btn te-btn--ghost te-btn--icon te-btn--sm" aria-label={t('editor.saveClose')} onClick={saveAndClose}>
            <Ic n="close" />
          </button>
        </div>
      </header>

      {!collapsed && (
        <>
          <nav className="te-tabs" role="tablist">
            {TABS.map(([key, label]) => (
              <button key={key} type="button" role="tab" className={'te-tab' + (tab === key ? ' is-active' : '')}
                aria-selected={tab === key} onClick={() => setTab(key)}>
                {t(label)}
              </button>
            ))}
          </nav>
          {/* key: every tab starts at the top instead of inheriting the scroll position of the last one. */}
          <div key={tab} className={'hud-editor__body hud-editor__body--' + tab}>
            {tab === 'look' && <LookTab />}
            {tab === 'widgets' && <WidgetsTab defs={defs} />}
            {tab === 'profile' && <ProfileTab />}
          </div>
          <footer className="hud-editor__foot">
            <p className="te-meta hud-editor__help">
              <span>{t('editor.help.esc')}</span> <span>{t('editor.help.arrows')}</span>
            </p>
            <div className="hud-editor__footrow">
              <button type="button" className={'te-btn te-btn--sm ' + (confirmReset ? 'te-btn--danger' : 'te-btn--ghost')} onClick={reset}>
                <span>{confirmReset ? t('editor.resetConfirm') : t('editor.reset')}</span>
              </button>
              <button type="button" className="te-btn te-btn--primary" onClick={saveAndClose}>
                <span>{t('editor.save')}</span>
              </button>
            </div>
          </footer>
        </>
      )}
    </section>
  )
}

export default function Editor() {
  const edit = useHud('edit')
  if (!edit) return null
  return (
    <div className="hud-editor">
      <Panel />
    </div>
  )
}
