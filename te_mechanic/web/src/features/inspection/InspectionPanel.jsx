import { formatDate, t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Masthead, Panel, Scene } from '../../components/ui'
import { MeshField } from '../../components/Mesh'

/**
 * The inspection sticker as the police read it during a check.
 *
 * It is read in passing, at the open car window: on top, in one word, where
 * you stand, below it the one detail for it. Plate and VIN follow as a
 * record - they name the car, they are not the message.
 */

/**
 * What the server sent, as headline and the line below.
 *
 * The text is NOT coloured: green is rationed and no status colour, and red
 * for 'expired' would be the same mix-up with a different sign (ch. 02). The
 * system dot next to the headline carries the tone, the word itself stays
 * neutral.
 *
 * 'remaining' comes formatted from server/vehicle/inspection.lua. The date
 * is formatted here from 'expiresAt' (Unix seconds), so it shows the player's
 * zone, not the server's; 'until_' is the fallback.
 */
function validUntil(inspection) {
  return inspection.expiresAt ? formatDate(inspection.expiresAt, true) : inspection.until_
}

function readState(inspection) {
  if (!inspection || inspection.none) {
    return {
      tone: 'alert',
      title: t('inspection.state_none'),
      text: t('inspection.none_hint'),
      date: null,
      note: null,
    }
  }

  if (inspection.expired) {
    return {
      tone: 'alert',
      title: t('inspection.state_expired'),
      text: t('inspection.since'),
      date: validUntil(inspection),
      note: null,
    }
  }

  // The server decides 'expiringSoon' from Config.Inspection.remindBeforeDays.
  // A sticker due in two days is neither fine nor a case for the alarm tone -
  // that is what the stage before is for.
  return {
    tone: inspection.expiringSoon ? 'warn' : null,
    title: t('inspection.state_valid'),
    text: t('inspection.until'),
    date: validUntil(inspection),
    note: inspection.remaining,
  }
}

export default function InspectionPanel({ payload, onClose }) {
  useEscape(() => onClose())

  const inspection = payload.inspection ?? {}
  const state = readState(inspection)

  const dot = state.tone === 'alert'
    ? 'te-dot te-dot--alert'
    : state.tone === 'warn'
      ? 'te-dot mech-inspect__dot--warn'
      : 'te-dot'

  return (
    <Scene>
      <Panel className="te-panel--card">
        <Masthead
          icon="shield"
          title={t('inspection.title')}
          onClose={onClose}
        />

        {/* The record header carries the mesh - one area over the whole
            message, not one per line (ch. 04: otherwise the mesh breaks at
            every edge). The master data behind the hairline has none: it is
            a value table. */}
        <MeshField className="te-mesh-field mech-inspect__head" density={2.4}>
        {/* The headline. The dot is not a kicker but the state in the
            system's grade - so it stands NEXT TO the line. */}
        <div className="mech-inspect__lead">
          <span className={dot} aria-hidden="true" />
          <h2 className="te-h1 te-truncate" title={state.title}>{state.title}</h2>
        </div>

        <p className="mech-inspect__detail">
          {state.text}
          {state.date && <> <span className="te-num">{state.date}</span></>}
        </p>

        {state.note && <p className="te-meta mech-inspect__note">{state.note}</p>}

        {/* The forged sticker is the finding the check continues for - so it
            stands at the headline and not down with the master data. Whether
            it is noticed is rolled by the server
            (Config.Inspection.forgery.detectionChance). */}
        {inspection.suspicious && (
          <div className="mech-inspect__flag">
            <Icon name="alert" className="te-req__icon" />
            <span>{t('inspection.forged')}</span>
          </div>
        )}
        </MeshField>{/* /te-mesh-field */}

        <div className="te-rail te-rail--plain" />

        <div className="mech-inspect__facts">
          <dl className="te-kv">
            <dt>{t('inspection.plate')}</dt>
            <dd><span className="te-plate">{payload.plate}</span></dd>

            {/* The VIN is a second server call and may fail. Leaving it out
                then reads like a vehicle without a number - so it says that
                it is missing. */}
            <dt>{t('inspection.vin')}</dt>
            <dd className={payload.vin ? 'te-num' : 'te-muted'}>
              {payload.vin || t('inspection.vin_unknown')}
            </dd>
          </dl>
        </div>
      </Panel>
    </Scene>
  )
}

/**
 * Browser preview (?inspection=valid|soon|expired|none|fake).
 *
 * The resource's mocks are otherwise in mock/mockData.js; this one lives with
 * the component because only it needs it.
 */
export function mockInspection(variant) {
  const base = { plate: 'TE 12 345', vin: 'WTE4711ABC0815' }

  if (variant === 'none') {
    return { ...base, inspection: { valid: false, none: true } }
  }

  if (variant === 'expired') {
    return {
      ...base,
      inspection: {
        valid: false, expired: true,
        until_: '11.09.2026 08:04', expiresAt: 1789113840,
        days: -13, hours: -319, minutes: -19140, expiringSoon: false,
      },
    }
  }

  if (variant === 'fake') {
    return {
      ...base,
      inspection: {
        valid: true, expired: false,
        until_: '21.10.2026 14:37', expiresAt: 1792629420,
        days: 26, hours: 640, minutes: 38400,
        remaining: '26 days left', expiringSoon: false, suspicious: true,
      },
    }
  }

  if (variant === 'soon') {
    return {
      ...base,
      inspection: {
        valid: true, expired: false,
        until_: '25.09.2026 06:12', expiresAt: 1790309520,
        days: 0, hours: 8, minutes: 466,
        remaining: '8 hours left', expiringSoon: true,
      },
    }
  }

  return {
    ...base,
    inspection: {
      valid: true, expired: false,
      until_: '21.10.2026 14:37', expiresAt: 1792629420,
      days: 26, hours: 640, minutes: 38400,
      remaining: '26 days left', expiringSoon: false,
    },
  }
}
