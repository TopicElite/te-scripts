import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { formatAmount, formatDate, formatStamp, t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import { Empty, Foot, StatusChip } from '../../components/ui'
import { MeshField } from '../../components/Mesh'
import PlateBar from './PlateBar'
import ConditionList from './ConditionList'

// Paint protection. The times come as Unix seconds from the server, because
// the client has no clock of its own that could be trusted.
//
// No 'good' chip: protection that holds is the normal
// case and gets the neutral chip. Only what is missing is coloured (ch. 05).
function protectionState(protection) {
  if (!protection) return null

  if (protection.wax) {
    return {
      tone: null,
      label: t('servicebook.protection_wax'),
      meta: formatDate(protection.wax, true),
    }
  }

  if (protection.sealTier) {
    return {
      tone: null,
      label: t('servicebook.protection_seal', { tier: protection.sealTier }),
      meta: protection.sealUntil ? formatDate(protection.sealUntil, true) : null,
    }
  }

  return { tone: 'warn', label: t('servicebook.protection_none'), meta: null }
}

// Inspection sticker. As with paint protection, the expiry comes as Unix
// seconds ('expiresAt') and is formatted here. 'until_' is the finished text
// from the server and only the fallback.
function inspectionDate(inspection) {
  return inspection.expiresAt ? formatDate(inspection.expiresAt, true) : inspection.until_
}

// The remainder. Under a day in hours, under an hour in minutes.
//
// Otherwise every sticker expiring today shows "0 days left". Same grading as in
// server/vehicle/inspection.lua and server/workshop/custody.lua, so a
// remaining time is counted the same everywhere in game.
function inspectionRemaining(inspection) {
  if (inspection.days >= 2) return t('servicebook.inspection_days', { days: inspection.days })
  if (inspection.days === 1) return t('servicebook.inspection_day')
  if (inspection.hours >= 2) return t('servicebook.inspection_hours', { hours: inspection.hours })
  if (inspection.hours === 1) return t('servicebook.inspection_hour')

  // The server sends 'minutes' along; an older answer without the field
  // falls back to the old display.
  const minutes = inspection.minutes
  if (typeof minutes !== 'number') return t('servicebook.inspection_hour')

  if (minutes >= 2) return t('servicebook.inspection_minutes', { minutes })
  return t('servicebook.inspection_minute')
}

function inspectionState(inspection) {
  if (!inspection || inspection.none) {
    return { tone: 'alert', label: t('servicebook.inspection_none'), meta: null }
  }
  if (inspection.expired) {
    return { tone: 'alert', label: t('servicebook.inspection_expired'), meta: inspectionDate(inspection) }
  }

  const remaining = inspectionRemaining(inspection)

  return {
    tone: null,
    label: t('servicebook.inspection_valid'),
    meta: remaining ? `${inspectionDate(inspection)} · ${remaining}` : inspectionDate(inspection),
  }
}

function History({ log }) {
  if (!log?.length) {
    return <p className="te-meta">{t('servicebook.no_entries')}</p>
  }

  return (
    <div className="te-table-wrap">
      <table className="te-table">
        <thead>
          <tr>
            <th>{t('servicebook.entry_date')}</th>
            <th>{t('servicebook.mileage')}</th>
            <th>{t('servicebook.entry_work')}</th>
          </tr>
        </thead>
        <tbody>
          {log.map((entry, index) => {
            const work = [].concat(entry.parts ?? []).join(', ')

            return (
              <tr key={`${entry.at}-${index}`}>
                <td className="te-num">{formatStamp(entry.at)}</td>
                <td className="te-num">{formatAmount(entry.km ?? 0)} km</td>
                <td>
                  <div className="te-truncate" title={work}>{work}</div>
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

/**
 * The service book of a vehicle.
 *
 * The mileage is the key figure - one per view, and here it is the one the
 * mechanic measures everything else by. Plate, inspection and paint
 * protection stand as a flat key figure row next to it instead of three
 * framed thirds (ch. 10).
 */
export default function ServiceBookPanel() {
  const [book, setBook] = useState(null)
  const [error, setError] = useState(null)
  const [busy, setBusy] = useState(false)

  async function load(plate) {
    if (!plate?.trim()) return

    setBusy(true)
    const response = await fetchNui('serviceBook', { plate: plate.trim() })
    setBusy(false)

    setBook(response.ok ? response : null)
    setError(response.ok ? null : (response.reason ?? 'app.error'))
  }

  const inspection = book ? inspectionState(book.inspection) : null
  const protection = book ? protectionState(book.protection) : null
  const due = book?.due ?? []

  return (
    <>
      <PlateBar busy={busy} onSubmit={load} />
      <div className="te-rail" />

      <div className="mech-scroll">
        {!book && (
          <Empty
            icon="car"
            title={error ? t(error) : t('servicebook.pick_vehicle')}
          />
        )}

        {book && (
          <>
            {/* The mileage is the key figure area of this section - one number
                on a lot of air, with the master data below. Mesh only here:
                due dates, condition lists and history below are dense lists
                (ch. 04). The width is that of the tablet (60rem), hence a
                smaller density than the guide values of the preview. */}
            <MeshField className="te-figure" density={2.0}>
              <div className="te-figure__amount">
                {formatAmount(Math.floor((book.mileage ?? 0) / 1000))}
                <span className="te-figure__decimals mech-figure__unit">km</span>
              </div>
              <div className="te-figure__row">
                <span>
                  <span className="te-label">{t('servicebook.plate')}</span>
                  <span className="te-plate">{book.plate}</span>
                </span>
                <span>
                  <span className="te-label">{t('servicebook.inspection')}</span>
                  <StatusChip tone={inspection.tone}>{inspection.label}</StatusChip>
                  {/* The date belongs next to it, not in the chip: the chip
                      carries the state, the rest is its value. */}
                  {inspection.meta && <span className="te-meta">{inspection.meta}</span>}
                </span>
                {protection && (
                  <span>
                    <span className="te-label">{t('servicebook.protection')}</span>
                    <StatusChip tone={protection.tone}>{protection.label}</StatusChip>
                    {protection.meta && <span className="te-meta">{protection.meta}</span>}
                  </span>
                )}
              </div>
            </MeshField>

            {book.mileageGap > 0 && (
              <p className="mech-section__note">
                {t('servicebook.mileage_gap', { km: formatAmount(book.mileageGap) })}
              </p>
            )}

            <div className="te-rail te-rail--plain" />

            <section className="mech-section">
              <span className="te-label">{t('servicebook.due')}</span>
              <div className="mech-section__body">
                {due.length ? (
                  due.map((entry) => (
                    <div key={entry.part} className="te-req te-req--missing">
                      <Icon name="clock" className="te-req__icon" />
                      {entry.label}
                    </div>
                  ))
                ) : (
                  <p className="te-meta">{t('servicebook.nothing_due')}</p>
                )}
              </div>
            </section>

            <ConditionList title={t('servicebook.service_parts')} entries={book.service} />
            <ConditionList title={t('servicebook.core_parts')} entries={book.core} />

            <section className="mech-section">
              <span className="te-label">{t('servicebook.history')}</span>
              <div className="mech-section__body">
                <History log={book.log} />
              </div>
            </section>
          </>
        )}
      </div>

      <Foot note={error ? t(error) : t('servicebook.hint')} bad={!!error} />
    </>
  )
}
