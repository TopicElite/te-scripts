import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { formatAmount, formatMoney, t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Foot, Masthead, Panel, Scene } from '../../components/ui'
import { MeshField } from '../../components/Mesh'

/**
 * An item of the estimate.
 *
 * The condition stands next to it where there is one: whoever reads 11,000 $
 * for a brake system wants to know how worn it is.
 */
function Line({ line }) {
  return (
    <div className="te-activity">
      <Icon name={line.core ? 'alert' : 'wrench'} className="te-activity__icon" />
      <div className="te-activity__body">
        <div className="te-activity__title">
          {line.label}
          {line.units > 1 && <span className="te-meta"> · {line.units}×</span>}
        </div>
        {typeof line.condition === 'number' && (
          <div className="te-meta">{t('estimate.condition', { n: line.condition })}</div>
        )}
      </div>
      <span className="te-meta te-num">{formatMoney(line.price)}</span>
    </div>
  )
}

/**
 * The estimate at the customer.
 *
 * He sees the same as the mechanic: what was found, what is proposed against
 * it, what condition the affected parts are in and what it costs. The order
 * only comes into being when he accepts - so the two buttons are the only
 * place where the window triggers something.
 */
export default function EstimatePanel({ payload, onClose }) {
  const [busy, setBusy] = useState(false)

  useEscape(() => onClose())

  const lines = payload.lines ?? []
  const faults = payload.faults ?? []

  const core = lines.filter((line) => line.core)
  const rest = lines.filter((line) => !line.core)

  async function answer(accepted) {
    setBusy(true)
    await fetchNui('estimateAnswer', { id: payload.id, accepted })
    setBusy(false)
    onClose(true)
  }

  return (
    <Scene>
      <Panel className="te-panel--card">
        <Masthead
          icon="case"
          title={t('estimate.title')}
          sub={<span className="te-plate">{payload.plate}</span>}
          onClose={onClose}
        />

        {/* The key figure area carries the mesh (ch. 04: "On generous areas:
            key figure areas, record headers"). A single large number on a
            lot of air - exactly the area it is meant for. The item list below
            gets none: it is a dense list. */}
        <MeshField className="te-figure" density={2.4}>
          <div className="te-figure__amount">
            <span className="te-figure__currency">$</span>
            {formatAmount(payload.total ?? 0)}
          </div>
          <div className="te-figure__row">
            <span className="te-meta">
              {payload.workshop}
              {payload.mechanic ? ` · ${payload.mechanic}` : ''}
            </span>
          </div>
        </MeshField>

        <div className="te-rail te-rail--plain" />

        <div className="mech-scroll mech-card__block">
          {faults.length > 0 && (
            <div className="mech-diag__group">
              <span className="te-label">{t('estimate.faults_title')}</span>
              {faults.map((fault, index) => (
                <div key={`${fault.label}-${index}`} className="te-activity">
                  <Icon name="alert" className="te-activity__icon" />
                  <div className="te-activity__body">
                    <div className="te-activity__title">{fault.label}</div>
                    {fault.detail && <div className="te-meta">{fault.detail}</div>}
                  </div>
                </div>
              ))}
            </div>
          )}

          {core.length > 0 && (
            <div className="mech-diag__group">
              <span className="te-label">{t('diagnostics.core_title')}</span>
              {core.map((line) => <Line key={line.service} line={line} />)}
            </div>
          )}

          {rest.length > 0 && (
            <div className="mech-diag__group">
              <span className="te-label">{t('estimate.lines_title')}</span>
              {rest.map((line) => <Line key={line.service} line={line} />)}
            </div>
          )}

          <div className="mech-diag__group">
            <div className="mech-detail__row">
              <span className="te-meta">{t('estimate.subtotal')}</span>
              <span className="te-num">{formatMoney(payload.subtotal)}</span>
            </div>

            {payload.atCost && (
              <div className="mech-detail__row">
                <span className="te-meta">{t('estimate.at_cost')}</span>
              </div>
            )}

            {!payload.atCost && payload.discount > 0 && (
              <div className="mech-detail__row">
                <span className="te-meta">
                  {payload.discountKind === 'regular'
                    ? t('estimate.discount_regular', { n: payload.discount })
                    : t('estimate.discount', { n: payload.discount })}
                </span>
              </div>
            )}

            {!payload.atCost && payload.extra > 0 && (
              <div className="mech-detail__row">
                <span className="te-meta">
                  {t('estimate.extra', { n: payload.extra })}
                </span>
              </div>
            )}

            <div className="mech-detail__row">
              <span className="te-label">{t('estimate.total')}</span>
              <span className="te-num">{formatMoney(payload.total)}</span>
            </div>

            {payload.deposit > 0 && (
              <div className="mech-detail__row">
                <span className="te-meta">{t('estimate.deposit')}</span>
                <span className="te-num">{formatMoney(payload.deposit)}</span>
              </div>
            )}
          </div>
        </div>

        <Foot note={t('estimate.foot')}>
          <div className="mech-foot__actions">
            <button
              className="te-btn te-btn--primary te-btn--sm"
              disabled={busy}
              onClick={() => answer(true)}
            >
              <span>{t('estimate.accept')}</span>
            </button>
            <button
              className="te-btn te-btn--ghost te-btn--sm"
              disabled={busy}
              onClick={() => answer(false)}
            >
              <span>{t('estimate.decline')}</span>
            </button>
          </div>
        </Foot>
      </Panel>
    </Scene>
  )
}
