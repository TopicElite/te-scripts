import { useState } from 'react'
import { iconPath, isImageIcon, useKeydown } from './parts'
import { toList } from './rich'
import { useG } from '../store/layout'
import { useHudSel } from '../store/hud'
import { t } from '../i18n'

/**
 * Radial menu: te_hud's own (client/radial/radial.lua, key Z) and everything
 * scripts register through lib.addRadialItem / lib.registerRadial.
 *
 * Look modelled on a clothing wheel: opaque disc, rounded ring fields with a
 * gap, the highlighted field as a glowing button, title and description in the
 * middle. Accent colour, size and position are set by every player in the HUD
 * menu (layout.g: radColor, radScale, radPos).
 *
 *   Click on a field       pick the entry
 *   Centre or right click  one page back, else one menu back, else close
 *   Digits 1-8             pick a field (clockwise from 12 o'clock)
 *   Backspace              like the centre
 *   ESC                    close, from anywhere
 */
const PAGE = 8
const C = 300
const DISC = 296
const OUTER = 280
const INNER = 152
const HUB = 128
const FUGE = 7

function polar(radius, deg) {
  const rad = ((deg - 90) * Math.PI) / 180
  return { x: C + radius * Math.cos(rad), y: C + radius * Math.sin(rad) }
}

// Ring field with rounded corners and an evenly wide gap.
function segmentPath(midDeg, stepDeg, R, Ri, count) {
  const P = (p) => `${(C + p.x).toFixed(2)} ${(C + p.y).toFixed(2)}`

  if (count <= 1) {
    return `M ${C - R} ${C} A ${R} ${R} 0 1 1 ${C + R} ${C} A ${R} ${R} 0 1 1 ${C - R} ${C} Z `
      + `M ${C - Ri} ${C} A ${Ri} ${Ri} 0 1 0 ${C + Ri} ${C} A ${Ri} ${Ri} 0 1 0 ${C - Ri} ${C} Z`
  }

  const mid = ((midDeg - 90) * Math.PI) / 180
  const t1 = mid - ((stepDeg / 2) * Math.PI) / 180
  const t2 = mid + ((stepDeg / 2) * Math.PI) / 180
  const h = FUGE / 2

  const corner = (theta, sign, centerRadius, arcRadius, r) => {
    const ux = Math.cos(theta)
    const uy = Math.sin(theta)
    const nx = -Math.sin(theta) * sign
    const ny = Math.cos(theta) * sign
    const t = Math.sqrt(Math.max(0, centerRadius * centerRadius - (h + r) * (h + r)))
    const c = { x: nx * (h + r) + ux * t, y: ny * (h + r) + uy * t }
    return {
      edge: { x: nx * h + ux * t, y: ny * h + uy * t },
      arc: { x: (c.x * arcRadius) / centerRadius, y: (c.y * arcRadius) / centerRadius },
    }
  }

  let r = 12
  while (r > 1) {
    const probe = corner(t1, 1, Ri + r, Ri, r).arc
    const a = Math.atan2(probe.y, probe.x)
    if (Math.atan2(Math.sin(a - mid), Math.cos(a - mid)) < -0.004) break
    r -= 1
  }

  const o1 = corner(t1, 1, R - r, R, r)
  const o2 = corner(t2, -1, R - r, R, r)
  const i2 = corner(t2, -1, Ri + r, Ri, r)
  const i1 = corner(t1, 1, Ri + r, Ri, r)
  const large = stepDeg > 180 ? 1 : 0
  return `M ${P(o1.arc)} A ${R} ${R} 0 ${large} 1 ${P(o2.arc)} A ${r} ${r} 0 0 1 ${P(o2.edge)} `
    + `L ${P(i2.edge)} A ${r} ${r} 0 0 1 ${P(i2.arc)} A ${Ri} ${Ri} 0 ${large} 0 ${P(i1.arc)} `
    + `A ${r} ${r} 0 0 1 ${P(i1.edge)} L ${P(o1.edge)} A ${r} ${r} 0 0 1 ${P(o1.arc)} Z`
}

// Label on at most two short lines.
function wrap(label, width) {
  const words = String(label === undefined || label === null ? '' : label).replace(/\\n/g, ' ').split(/\s+/).filter(Boolean)
  const lines = []
  let line = ''
  words.forEach((word) => {
    if (line === '') line = word
    else if ((line + ' ' + word).length <= width) line += ' ' + word
    else {
      lines.push(line)
      line = word
    }
  })
  if (line !== '') lines.push(line)
  const cut = lines.slice(0, 2).map((l) => (l.length > width + 1 ? `${l.slice(0, width)}…` : l))
  if (lines.length > 2) cut[1] = `${cut[1].replace(/…$/, '')}…`
  return cut
}

// ---------------------------------------------------------------------------
// Colours from the player's one accent colour. No color-mix: CEF 103 does not
// know it.
// ---------------------------------------------------------------------------
function rgbOf(hex) {
  const n = parseInt(String(hex).slice(1), 16)
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

function mix(rgb, target, amount) {
  return rgb.map((v, i) => Math.round(v + (target[i] - v) * amount))
}

const css = (rgb) => `rgb(${rgb.join(',')})`
const raw = (rgb) => rgb.join(',')

function palette(hex) {
  const a = rgbOf(/^#[0-9a-f]{6}$/i.test(hex || '') ? hex : '#3dff5f')
  const black = [0, 0, 0]
  const white = [255, 255, 255]
  return {
    '--rd-accent': css(a),
    '--rd-accent-rgb': raw(a),
    '--rd-from': css(mix(a, black, 0.16)),
    '--rd-to': css(mix(a, black, 0.55)),
    '--rd-on': css(mix(a, black, 0.92)),
    '--rd-border-rgb': raw(mix(a, black, 0.6)),
    '--rd-bg2': css(mix(a, black, 0.82)),
    '--rd-panel': css(mix(a, black, 0.93)),
    '--rd-glass-rgb': raw(mix(a, white, 0.55)),
  }
}

// ---------------------------------------------------------------------------

function Icon({ icon, x, y, size, className }) {
  if (isImageIcon(icon)) {
    return <image href={icon} x={x - size / 2} y={y - size / 2} width={size} height={size} />
  }
  const path = iconPath(icon)
  if (!path) return null
  return (
    <g className={className} transform={`translate(${(x - size / 2).toFixed(2)} ${(y - size / 2).toFixed(2)}) scale(${size / 24})`}>
      <path d={path} />
    </g>
  )
}

function Ring({ props, emit, leaving, preview }) {
  const logo = useHudSel('config', (c) => c.logo) || ''
  const items = toList(props.items)
  const paged = items.length > PAGE
  const per = paged ? PAGE - 1 : PAGE
  const pages = paged ? Math.ceil(items.length / per) : 1

  const [page, setPage] = useState(() => (
    typeof props.option === 'number' ? Math.min(pages - 1, Math.floor(props.option / per)) : 0
  ))
  // The preview in the HUD menu shows a highlighted field so the glow is visible.
  const [hover, setHover] = useState(preview ? 1 : null)

  const fields = items
    .slice(page * per, page * per + per)
    .map((item, offset) => ({ item, index: page * per + offset }))
  if (paged && page < pages - 1) fields.push({ more: true })

  const deepest = page > 0 || Boolean(props.sub)

  function center() {
    if (leaving) return
    if (page > 0) setPage(page - 1)
    else if (props.sub) emit('back')
    else emit('close')
    setHover(null)
  }

  function pick(field) {
    if (leaving || !field) return
    if (field.more) {
      setPage(page + 1)
      setHover(null)
    } else emit('click', field.index)
  }

  useKeydown((event) => {
    if (leaving || preview) return
    if (event.key === 'Escape') {
      event.preventDefault()
      emit('close')
    } else if (event.key === 'Backspace') {
      event.preventDefault()
      center()
    } else if (/^[1-8]$/.test(event.key)) {
      pick(fields[Number(event.key) - 1])
    }
  })

  function onKey(event, action) {
    if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault()
      action()
    }
  }

  // At least three slots, so a single entry does not become a full circle.
  const slots = Math.max(3, fields.length)
  const step = 360 / slots
  const mid = (OUTER + INNER) / 2

  const hovered = hover === 'hub' ? null : fields[hover]
  const hoverItem = hovered && !hovered.more ? hovered.item : null
  const menuTitle = props.title || t('surfaces.radial.title')

  let hubTitle = menuTitle
  let hubSub = deepest ? t('surfaces.radial.centerBack') : t('surfaces.radial.centerClose')
  if (hovered && hovered.more) {
    hubTitle = t('surfaces.radial.more')
    hubSub = t('surfaces.radial.page', { page: page + 2, pages })
  } else if (hoverItem) {
    hubTitle = hoverItem.label
    hubSub = hoverItem.menu ? t('surfaces.radial.submenu') : t('surfaces.radial.select')
  } else if (hover === 'hub') {
    hubTitle = deepest ? t('surfaces.back') : t('surfaces.close')
    hubSub = ''
  }

  // Description of the highlighted entry small under the title (no card under
  // the wheel).
  const desc = hoverItem && hoverItem.description ? wrap(hoverItem.description, 26) : []

  return (
    <>
      <svg
        className="sf-radial__ring"
        viewBox="0 0 600 600"
        onContextMenu={(event) => {
          event.preventDefault()
          center()
        }}
      >
        <defs>
          <linearGradient id="rdDisc" x1="0.15" y1="0" x2="0.85" y2="1">
            <stop offset="0%" style={{ stopColor: 'var(--rd-bg1)' }} />
            <stop offset="55%" style={{ stopColor: 'var(--rd-panel)' }} />
            <stop offset="100%" style={{ stopColor: 'var(--rd-bg2)' }} />
          </linearGradient>
          <linearGradient id="rdHot" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" style={{ stopColor: 'var(--rd-from)' }} />
            <stop offset="100%" style={{ stopColor: 'var(--rd-to)' }} />
          </linearGradient>
          <linearGradient id="rdHub" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" style={{ stopColor: 'var(--rd-panel)' }} />
            <stop offset="100%" style={{ stopColor: 'var(--rd-bg1)' }} />
          </linearGradient>
          <filter id="rdGlow" x="-30%" y="-30%" width="160%" height="160%">
            <feGaussianBlur in="SourceAlpha" stdDeviation="7" result="blur" />
            <feFlood style={{ floodColor: 'rgba(var(--rd-accent-rgb),.55)' }} result="color" />
            <feComposite in="color" in2="blur" operator="in" result="glow" />
            <feMerge>
              <feMergeNode in="glow" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>
        </defs>

        <circle className="sf-radial__disc" cx={C} cy={C} r={DISC} fill="url(#rdDisc)" />

        {fields.map((field, slot) => {
          const angle = slot * step
          const p = polar(mid, angle)
          const label = field.more ? t('surfaces.radial.more') : field.item.label
          const lines = wrap(label, slots <= 6 ? 14 : 11)
          const icon = field.more ? 'right' : field.item.icon
          const hasIcon = isImageIcon(icon) || iconPath(icon)
          const labelTop = p.y + (hasIcon ? 16 : 4) - ((lines.length - 1) * 14) / 2

          return (
            <g
              // eslint-disable-next-line react/no-array-index-key
              key={slot}
              className={'sf-radial__seg' + (hover === slot ? ' is-on' : '')}
              role="button"
              tabIndex={0}
              aria-label={String(label).replace(/\s+/g, ' ')}
              onMouseEnter={() => setHover(slot)}
              onMouseLeave={() => setHover((h) => (h === slot ? null : h))}
              onFocus={() => setHover(slot)}
              onClick={() => pick(field)}
              onKeyDown={(event) => onKey(event, () => pick(field))}
            >
              <path className="sf-radial__shape" d={segmentPath(angle, step, OUTER, INNER, slots)} fillRule="evenodd" />
              {hasIcon ? <Icon icon={icon} x={p.x} y={p.y - 14} size={28} className="sf-radial__icon" /> : null}
              <text className="sf-radial__label" x={p.x.toFixed(2)} y={labelTop.toFixed(2)} textAnchor="middle">
                {lines.map((line, row) => (
                  // eslint-disable-next-line react/no-array-index-key
                  <tspan key={row} x={p.x.toFixed(2)} dy={row === 0 ? 0 : 14}>{line}</tspan>
                ))}
              </text>
            </g>
          )
        })}

        <g
          className={'sf-radial__hub' + (hover !== null ? ' is-on' : '')}
          role="button"
          tabIndex={0}
          aria-label={deepest ? t('surfaces.back') : t('surfaces.close')}
          onMouseEnter={() => setHover('hub')}
          onMouseLeave={() => setHover((h) => (h === 'hub' ? null : h))}
          onClick={center}
          onKeyDown={(event) => onKey(event, center)}
        >
          <circle className="sf-radial__hub-ring" cx={C} cy={C} r={HUB + 5} />
          <circle className="sf-radial__hub-disc" cx={C} cy={C} r={HUB} fill="url(#rdHub)" />
          {hoverItem || hover === 'hub' || (hovered && hovered.more) ? (
            <>
              <circle className="sf-radial__badge" cx={C} cy={C - 40} r={24} />
              <Icon
                icon={hoverItem ? hoverItem.icon : hovered && hovered.more ? 'right' : deepest ? 'left' : 'close'}
                x={C} y={C - 40} size={24} className="sf-radial__badge-icon"
              />
            </>
          ) : logo ? (
            <image className="sf-radial__logo" href={logo} x={C - 26} y={C - 68} width={52} height={52} />
          ) : null}
          <text className="sf-radial__hub-title" x={C} y={C + 6} textAnchor="middle">{wrap(hubTitle, 16)[0]}</text>
          {desc.length ? (
            <text className="sf-radial__hub-desc" x={C} y={C + 28} textAnchor="middle">
              {desc.map((line, row) => (
                // eslint-disable-next-line react/no-array-index-key
                <tspan key={row} x={C} dy={row === 0 ? 0 : 15}>{line}</tspan>
              ))}
            </text>
          ) : (
            <text className="sf-radial__hub-sub" x={C} y={C + 28} textAnchor="middle">{hubSub}</text>
          )}
        </g>
      </svg>

    </>
  )
}

// Example for the preview in the HUD menu (Appearance > Radial menu). Getters,
// so the texts follow the language at the moment they are read.
export const RADIAL_PREVIEW = {
  get title() {
    return t('surfaces.radial.title')
  },
  get items() {
    return [
      { label: t('surfaces.preview.radial.dispatch'), icon: 'shield', description: t('surfaces.preview.radial.dispatchText'), menu: true },
      { label: t('surfaces.preview.radial.interact'), icon: 'person', description: t('surfaces.preview.radial.interactText'), menu: true },
      { label: t('surfaces.preview.radial.carry'), icon: 'hand-holding', description: t('surfaces.preview.radial.carryText') },
      { label: t('surfaces.preview.radial.photo'), icon: 'camera', description: t('surfaces.preview.radial.photoText') },
      { label: 'HUD', icon: 'desktop', description: t('surfaces.preview.radial.hudText'), menu: true },
      { label: t('surfaces.preview.radial.settings'), icon: 'gear', description: t('surfaces.preview.radial.settingsText'), menu: true },
    ]
  },
}

export default function Radial({ id, props, emit, leaving, preview }) {
  const color = useG('radColor')
  const scale = useG('radScale')
  const pos = useG('radPos')
  const style = { ...palette(color), '--rd-scale': (scale || 100) / 100, '--rd-x': pos === 'right' ? '65%' : '50%' }

  // The shell stays when switching into a submenu, only the ring is rebuilt
  // with the new id (page back to the start).
  return (
    <div className={`sf-radial ${leaving ? 'is-leaving' : ''} ${preview ? 'is-preview' : ''}`} style={style}>
      <Ring key={id} props={props} emit={emit} leaving={leaving} preview={preview} />
    </div>
  )
}
