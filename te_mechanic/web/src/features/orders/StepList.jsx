import { formatMoney, t } from '../../hooks/useLocale'
import { StatusChip } from '../../components/ui'

const STATIONS = ['lift', 'paintbooth', 'dyno']

// A FEE is a position, not work: so far only towing (shared/order.lua,
// 'Order.towStep'). It has no station, no duration and no part, its amount
// stands on the step itself.
//
// It therefore gets NO buttons. The server rejects start, reset and skip on
// a fee anyway (server/order/steps.lua, 'accessibleStep') - a button that is
// guaranteed to do nothing is worse than none.
function isFee(step) {
  return typeof step.fixedPrice === 'number'
}

function stepMeta(step) {
  if (isFee(step)) return t('steps.fee')

  const parts = [t(`steps.state.${step.state}`)]

  if (step.variant) parts.push(step.variant)
  if (step.station) parts.push(STATIONS.includes(step.station) ? t(`steps.station.${step.station}`) : step.station)
  // What exactly is missing comes from the server with the step
  // ('step.blocked'). Before, only 'part needed' stood here - the mechanic had
  // to start, read the message and reset the step to find out.
  if (step.state === 'blocked') {
    parts.push(step.blocked
      ? t('steps.part_missing', { parts: step.blocked })
      : t('steps.part_required'))
  }

  return parts.join(' · ')
}

function StepActions({ step, index, busy, onAction }) {
  // 'blocked' means: the start failed on the stock. Nothing was taken, so
  // there is nothing to reset either - the way out is to restock and start
  // again.
  const isBlocked = step.state === 'blocked'
  const canStart = step.state === 'pending' || isBlocked
  const isActive = step.state === 'active'
  const isFinal = step.state === 'done' || step.state === 'skipped'
  // The same states 'Steps.reset' accepts (server/order/steps.lua). A finished
  // step is on the vehicle and on the invoice; resetting it is always refused.
  const canReset = isActive || step.state === 'skipped'

  // All step buttons are secondary. An order has up to twelve rows - one
  // primary button per row would be a wall of green (ch. 05).
  return (
    <div className="mech-step__actions">
      {canStart && (
        <button className="te-btn te-btn--secondary te-btn--sm" disabled={busy}
          onClick={() => onAction('start', index)}>
          <span>{t(isBlocked ? 'steps.retry' : 'steps.start')}</span>
        </button>
      )}
      {isActive && (
        <button className="te-btn te-btn--secondary te-btn--sm" disabled={busy}
          onClick={() => onAction('finish', index)}>
          <span>{t('steps.state.done')}</span>
        </button>
      )}
      {canReset && (
        <button className="te-btn te-btn--ghost te-btn--sm" disabled={busy}
          onClick={() => onAction('reset', index)}>
          <span>{t('steps.reset')}</span>
        </button>
      )}
      {!isFinal && (
        <button className="te-btn te-btn--ghost te-btn--sm" disabled={busy}
          onClick={() => onAction('skip', index)}>
          <span>{t('steps.skip')}</span>
        </button>
      )}
    </div>
  )
}

/**
 * The step list.
 *
 * The state stands next to it as a status chip, and only when it differs
 * from the normal case: 'blocked' is a fault, everything else is already in
 * the sub line. There are three state grades, not a fourth (ch. 05).
 */
export default function StepList({ steps, busy, editable, onAction }) {
  if (!steps?.length) {
    return <div className="te-meta">{t('app.empty')}</div>
  }

  return (
    <div>
      {steps.map((step, position) => {
        const index = position + 1

        return (
          <div key={index} className="mech-step">
            <div className="mech-step__main">
              <div className="te-row-title te-truncate">{step.label}</div>
              <div className="te-meta te-truncate">{stepMeta(step)}</div>
            </div>

            {step.state === 'blocked' && (
              <StatusChip tone="alert">{t('steps.state.blocked')}</StatusChip>
            )}

            {/* The amount stands on the fee itself - that is all it contains,
                and the customer should be able to read on the invoice what he
                pays for. Right-aligned and in mono, like every number in a
                list. */}
            {isFee(step) && (
              <span className="te-meta te-num">
                {formatMoney(step.fixedPrice)}
              </span>
            )}

            {editable && !isFee(step) && (
              <StepActions step={step} index={index} busy={busy} onAction={onAction} />
            )}
          </div>
        )
      })}
    </div>
  )
}
