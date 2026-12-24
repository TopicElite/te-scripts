import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import { ConfirmButton, Empty, Foot, StatusChip } from '../../components/ui'

/**
 * An open tow order.
 *
 * What stands here is everything the workshop gets - and there is no more:
 * who calls, with what, where, and under which number he can be reached. NO
 * vehicle condition. The mechanic sees what the car lacks when he is there;
 * a remote diagnosis would be a readout without a readout.
 */
// 'busy' locks accepting, 'rejectBusy' only the decline button. Two
// flags, because the reasons differ: whoever already tows a car cannot
// accept a second one - he may still decline, that is a statement about the
// business and not about him.
function TowRow({ tow, busy, rejectBusy, onAccept, onReject, onAbort }) {
  return (
    <div
      className={`te-item ${tow.mine ? 'is-selected' : ''} ${busy ? 'is-disabled' : ''}`}
      style={{ cursor: 'default' }}
    >
      <Icon name="car" className="te-item__icon" />

      <div className="te-item__main">
        <div className="te-item__title">
          <span className="te-plate">{tow.plate}</span>
          {tow.customer && <span className="te-meta"> · {tow.customer}</span>}
        </div>

        <div className="te-item__sub">
          {tow.mine && <StatusChip>{t('tow.row_mine')}</StatusChip>}
          {tow.colleague && <StatusChip>{t('tow.row_colleague', { name: tow.colleague })}</StatusChip>}
          <span className="te-item__sub-text">
            {typeof tow.distance === 'number' ? t('tow.away', { n: tow.distance }) : t('tow.away_unknown')}
            {typeof tow.waited === 'number' ? ` · ${t('tow.waited', { n: tow.waited })}` : ''}
            {tow.phone ? ` · ${tow.phone}` : ''}
          </span>
        </div>
      </div>

      {/* Only for other people's orders; what you tow yourself you give back
          ('Give order back' in the footer). A colleague's order only reaches
          the management, and all it may do is end it (server: Towing.abort). */}
      {tow.colleague && (
        <ConfirmButton
          className="te-btn--sm"
          disabled={rejectBusy}
          label={t('tow.abort_job')}
          question={t('orders.cancel_confirm')}
          onConfirm={() => onAbort(tow.plate)}
        />
      )}
      {!tow.mine && !tow.colleague && (
        <>
          <button
            className="te-btn te-btn--ghost te-btn--sm"
            disabled={rejectBusy}
            onClick={() => onReject(tow.plate)}
          >
            <span>{t('tow.reject')}</span>
          </button>
          <button
            className="te-btn te-btn--primary te-btn--sm"
            disabled={busy}
            onClick={() => onAccept(tow.plate)}
          >
            <span>{t('tow.accept')}</span>
          </button>
        </>
      )}
    </div>
  )
}

/**
 * The tow orders in the tablet.
 *
 * Accepting and giving back happens here. The list comes with the tablet's
 * snapshot and is sent along ('update') while it is open: an order coming in
 * while the mechanic looks should appear without closing and reopening the
 * tablet.
 */
export default function TowPanel({ payload }) {
  const [busy, setBusy] = useState(false)

  const tows = payload?.tows ?? []
  const carrying = payload?.carrying ?? null

  async function accept(plate) {
    if (busy || carrying) return

    setBusy(true)
    await fetchNui('towAccept', { plate })
    setBusy(false)
  }

  // Unlike 'accept' also allowed when you already tow a car yourself:
  // declining means "not this business", not "I am fetching it".
  async function reject(plate) {
    if (busy) return

    setBusy(true)
    await fetchNui('towReject', { plate })
    setBusy(false)
  }

  // End for good - the customer is gone. Belongs next to giving back and not
  // in its place: giving back means "not me, but someone else", cancelling
  // means "this order is done".
  // Without a plate: the one towed right now.
  async function abort(plate) {
    if (busy) return

    setBusy(true)
    await fetchNui('towAbort', plate ? { plate } : {})
    setBusy(false)
  }

  async function release() {
    if (busy) return

    setBusy(true)
    await fetchNui('towRelease', {})
    setBusy(false)
  }

  return (
    <>
      <div className="mech-scroll">
        {tows.length === 0 ? (
          <Empty icon="car" title={t('tow.empty_title')} text={t('tow.empty_text')} />
        ) : (
          <div className="te-list mech-list">
            {tows.map((tow) => (
              <TowRow
                key={tow.plate}
                tow={tow}
                busy={busy || (carrying && !tow.mine && !tow.colleague)}
                rejectBusy={busy}
                onAccept={accept}
                onReject={reject}
                onAbort={abort}
              />
            ))}
          </div>
        )}
      </div>

      <Foot note={carrying ? t('tow.foot_carrying', { plate: carrying }) : t('tow.foot')}>
        {carrying && (
          <div className="mech-foot__actions">
            <button
              className="te-btn te-btn--ghost te-btn--sm"
              disabled={busy}
              onClick={release}
            >
              <span>{t('tow.release')}</span>
            </button>

            <button
              className="te-btn te-btn--danger te-btn--sm"
              disabled={busy}
              onClick={() => abort()}
            >
              <span>{t('tow.abort_job')}</span>
            </button>
          </div>
        )}
      </Foot>
    </>
  )
}
