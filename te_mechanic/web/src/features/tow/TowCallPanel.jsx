import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { formatMoney, t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Empty, Foot, Masthead, Panel, Scene, StatusChip } from '../../components/ui'
import { MeshField } from '../../components/Mesh'

/**
 * A business in the choice.
 *
 * Unstaffed ones stay VISIBLE and are not left out: the player should see
 * that the workshop exists and that nobody works there right now. They
 * cannot be chosen - 'is-disabled' carries that, the state stands as a chip
 * next to it.
 *
 * No green/red for "staffed/unstaffed" (rule 1): staffed is the normal case
 * and gets the neutral chip, unstaffed is the transition and gets 'warn'.
 */
function WorkshopRow({ workshop, selected, disabled, onPick }) {
  const open = workshop.onDuty === true
  const dead = disabled || !open

  function pick() {
    if (!dead) onPick(workshop.id)
  }

  return (
    <div
      className={`te-item ${selected ? 'is-selected' : ''} ${dead ? 'is-disabled' : ''}`}
      role="button"
      tabIndex={dead ? -1 : 0}
      aria-disabled={dead}
      onClick={pick}
      onKeyDown={(event) => {
        if (event.key === 'Enter' || event.key === ' ') {
          event.preventDefault()
          pick()
        }
      }}
    >
      <Icon name="wrench" className="te-item__icon" />

      <div className="te-item__main">
        <div className="te-item__title">{workshop.label}</div>
        <div className="te-item__sub">
          <StatusChip tone={open ? undefined : 'warn'}>
            {open
              ? t('tow.staffed', { n: workshop.staff ?? 0 })
              : t('tow.unstaffed')}
          </StatusChip>
          {typeof workshop.distance === 'number' && (
            <span className="te-item__sub-text">
              {t('tow.away', { n: workshop.distance })}
            </span>
          )}
        </div>
      </div>

      {selected && <Icon name="check" className="te-item__chevron" />}
    </div>
  )
}

/**
 * The towing service at the customer.
 *
 * The choice IS the confirmation. A yes/no would have nothing to decide -
 * whoever clicked the option at the vehicle has already decided. What is to
 * be decided is WHO comes.
 *
 * What the workshop learns stands with it - visible and not as a footnote.
 * It is little, and that is exactly why it can be shown: name, plate,
 * location, number. No vehicle condition.
 */
export default function TowCallPanel({ payload, onClose }) {
  const [busy, setBusy] = useState(false)
  const [picked, setPicked] = useState(null)

  useEscape(() => onClose())

  const tow = payload ?? {}
  const workshops = tow.workshops ?? []
  const share = tow.share ?? {}
  const move = tow.mode === 'move'

  const open = workshops.filter((entry) => entry.onDuty)

  async function submit() {
    if (!picked || busy) return

    setBusy(true)
    await fetchNui('towSubmit', { workshop: picked })
    setBusy(false)
    onClose(true)
  }

  return (
    <Scene>
      <Panel className="te-panel--card">
        <Masthead
          icon="car"
          title={t(move ? 'tow.move_title' : 'tow.title')}
          sub={<span className="te-plate">{tow.plate}</span>}
          onClose={onClose}
        />

        <div className="te-rail te-rail--plain" />

        {/* What is shared. Stands BEFORE the list: it belongs to the decision,
            not behind it. Four rows, with the real values - a list of field
            names would be a form about a form. */}
        {/* This is the record header of this card - the order as the workshop
            gets it - and therefore the area that carries the mesh (ch. 04).
            Density as for the inspection sticker: the same narrow card
            (34rem), the same role. The business list below has none, it is
            a dense list. */}
        <MeshField className="te-mesh-field" density={2.4}>
        <div className="mech-card__block">
          <span className="te-label">{t('tow.share_title')}</span>
          <div className="te-hint">{t('tow.share_text')}</div>

          <div className="mech-detail__row">
            <span className="te-meta">{t('tow.share_name')}</span>
            <span className="te-meta">{share.name || t('tow.share_unknown')}</span>
          </div>
          <div className="mech-detail__row">
            <span className="te-meta">{t('tow.share_plate')}</span>
            <span className="te-num">{tow.plate}</span>
          </div>
          <div className="mech-detail__row">
            <span className="te-meta">{t('tow.share_spot')}</span>
            <span className="te-meta">{t('tow.share_spot_value')}</span>
          </div>
          <div className="mech-detail__row">
            <span className="te-meta">{t('tow.share_phone')}</span>
            <span className="te-num">{share.phone || t('tow.share_no_phone')}</span>
          </div>
        </div>
        </MeshField>{/* /te-mesh-field */}

        <div className="te-rail te-rail--plain" />

        <div className="mech-scroll mech-card__block">
          <span className="te-label">{t('tow.pick_title')}</span>

          {workshops.length === 0 ? (
            <Empty icon="wrench" title={t('tow.none_title')} text={t('tow.none_text')} />
          ) : (
            <div className="te-list mech-list">
              {workshops.map((workshop) => (
                <WorkshopRow
                  key={workshop.id}
                  workshop={workshop}
                  selected={picked === workshop.id}
                  disabled={busy}
                  onPick={setPicked}
                />
              ))}
            </div>
          )}
        </div>

        <Foot
          note={move
            ? t('tow.move_foot')
            : t('tow.fee_foot', { amount: formatMoney(tow.fee) })}
          bad={open.length === 0}
        >
          <div className="mech-foot__actions">
            <button
              className="te-btn te-btn--primary te-btn--sm"
              disabled={busy || !picked}
              onClick={submit}
            >
              <span>{t(move ? 'tow.move_confirm' : 'tow.confirm')}</span>
            </button>
            <button
              className="te-btn te-btn--ghost te-btn--sm"
              disabled={busy}
              onClick={() => onClose()}
            >
              <span>{t('tow.abort')}</span>
            </button>
          </div>
        </Foot>
      </Panel>
    </Scene>
  )
}
