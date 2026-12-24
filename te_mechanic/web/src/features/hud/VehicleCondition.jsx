import { useEffect, useState } from 'react'
import { isEnvBrowser, useNuiEvent } from '../../hooks/useNui'
import { formatDate, formatNumber, t } from '../../hooks/useLocale'
import { MarkIcon, PartIcon } from './ConditionIcons'

// The vehicle condition at the wheel.
//
// Like the work HUD it hangs on no panel: it runs while the player drives and
// has no focus. Only what needs attention is shown - Lua decides that
// (Config.VehicleHud.showFrom), it is only displayed here.
//
// Two separate pieces without a background of their own: plate and mileage
// in one corner, the tile row with inspection sticker and wear in another.
// Both sit where the config puts them (position/offset and
// iconPosition/iconOffset, in vh).

// The mileage comes in METRES, not in kilometres.
//
// That is how it is stored in the database too (column 'mileage' of the
// vehicle table, filled by 'Db.addMileage' with the parameter 'meters'), and
// the service book therefore converts: 'Math.floor(book.mileage / 1000)' in
// ServiceBookPanel.jsx. The HUD divides the same way.
//
// One decimal, not zero: the service book shows a large number for the
// total, the HUD runs along while driving. Rounded to whole kilometres it
// would show "0 km" for minutes on short trips, and the next look would show
// "1 km" - that looks broken.
const mileage = (km) => formatNumber(km, { minimumFractionDigits: 1, maximumFractionDigits: 1 })

// 'top-left' and a distance in vh become top/left - the same unit as the
// server HUD, so both sit the same at every resolution.
function placement(corner, offset, fallback) {
  const [vertical, horizontal] = (corner || fallback.position).split('-')

  return {
    [vertical]: `${offset?.y ?? fallback.y}vh`,
    [horizontal]: `${offset?.x ?? fallback.x}vh`,
  }
}

// The condition colours the tile: the system knows exactly three grades, and
// 'ok' is the neutral one.
function toneOf(state) {
  if (state === 'failed' || state === 'critical') return 'crit'
  if (state === 'worn') return 'warn'
  return 'ok'
}

// The inspection sticker only gets a tile when it is missing, expired or
// expiring soon.
function inspectionTag(inspection) {
  if (!inspection) return null
  if (inspection.none) return { tone: 'crit', title: t('vehiclehud.inspection_none') }
  if (inspection.expired) return { tone: 'crit', title: t('vehiclehud.inspection_expired') }
  if (inspection.expiringSoon) {
    return {
      tone: 'warn',
      title: t('vehiclehud.inspection_soon', { date: (inspection.expiresAt ? formatDate(inspection.expiresAt) : inspection.until_) ?? '?' }),
    }
  }
  return null
}

function Tile({ tone, percent, title, text, children }) {
  return (
    <div className={`mech-vi__item mech-vi__item--${tone}`} title={title}>
      {children}
      <span className="mech-vi__text">{text}</span>
      <span className="mech-vi__stripe">
        <span
          className="mech-vi__fill"
          style={{ width: `${Math.max(0, Math.min(100, percent))}%` }}
        />
      </span>
    </div>
  )
}

export default function VehicleCondition() {
  const [data, setData] = useState(null)

  useNuiEvent('hud:vehicle', (message) => setData(message.vehicle || null))

  useEffect(() => {
    if (!isEnvBrowser() || !window.location.search.includes('vehicle')) return

    setData({
      plate: 'TE 12 345',
      mileage: 128450,
      inspection: { expiringSoon: true, until_: '30.09.2026' },
      position: 'top-left',
      iconPosition: 'bottom-right',
      entries: [
        { part: 'oil', label: 'Engine oil', percent: 12, state: 'critical' },
        { part: 'brakes', label: 'Brake pads', percent: 31, state: 'worn' },
        { part: 'battery', label: 'Battery', percent: 54, state: 'worn' },
      ],
    })
  }, [])

  if (!data) return null

  const entries = data.entries ?? []
  const showMileage = typeof data.mileage === 'number'
  const showCard = !!data.plate || showMileage
  const inspection = inspectionTag(data.inspection)

  // Nothing to report and nothing to show: then the display disappears entirely.
  if (!showCard && entries.length === 0 && !inspection) return null

  return (
    <>
      {showCard && (
        <div
          className="mech-vc"
          style={placement(data.position, data.offset, { position: 'top-left', y: 9, x: 2 })}
        >
          {data.plate && (
            <div className="mech-vc__line">
              <span className="mech-vc__icon"><MarkIcon name="plate" /></span>
              <span className="mech-vc__plate">{data.plate}</span>
            </div>
          )}
          {showMileage && (
            <div className="mech-vc__line">
              <span className="mech-vc__icon"><MarkIcon name="mileage" /></span>
              <span className="mech-vc__value">
                {t('vehiclehud.mileage', { km: mileage(data.mileage / 1000) })}
              </span>
            </div>
          )}
        </div>
      )}

      {(entries.length > 0 || inspection) && (
        <div
          className="mech-vi"
          style={placement(data.iconPosition, data.iconOffset, { position: 'bottom-right', y: 15, x: 4 })}
        >
          {inspection && (
            <Tile
              tone={inspection.tone}
              percent={100}
              title={inspection.title}
              text={t('vehiclehud.tag_inspection')}
            >
              <MarkIcon name="inspection" />
            </Tile>
          )}
          {entries.map((entry) => (
            <Tile
              key={entry.part}
              tone={toneOf(entry.state)}
              percent={entry.percent}
              title={`${entry.label} · ${entry.percent} %`}
              text={t('vehiclehud.tag_percent', { percent: entry.percent })}
            >
              <PartIcon part={entry.part} />
            </Tile>
          ))}
        </div>
      )}
    </>
  )
}
