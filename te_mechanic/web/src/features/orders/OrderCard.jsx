import { formatMoney, formatStamp, t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import { ConfirmButton, Progress, StatusChip } from '../../components/ui'
import { MeshField } from '../../components/Mesh'
import StepList from './StepList'
import DiscountPicker from './DiscountPicker'
import { firstOpenStep, isEditable, progress, stateLabel, stateTone } from './orderState'

// Before the work an estimate asks for the deposit; later it only asks for the
// consent an order written up for somebody else still lacks. Billing charges no
// more than the customer agreed to (server/workshop/api.lua, sendQuote).
function canQuote(order, mine) {
  if (!mine) return false
  const agreed = order.approved != null && order.approved >= order.price

  if (order.state === 'open' || order.state === 'accepted') return !agreed
  if (order.state === 'working' || order.state === 'done') return !agreed
  return false
}

// A finished order ends in one of two ways, and the mechanic chooses: the car
// stays in the workshop garage for pickup, or it goes straight back to the
// customer.
//
// Only from 'billed', not already from 'done'. After the handover nobody
// bills anything - if it were possible before, it would be the easiest way
// to get finished work without an invoice.
function canDeliver(order) {
  return order.state === 'billed'
}

// Handing back works as long as it is not reported done. The states are the
// same ones 'Order.canTransition' on the server lets back to 'open' - if
// something else stood here, the card would show a button the server
// rejects.
function canRelease(order) {
  return order.state === 'accepted' || order.state === 'working'
}

function mainAction(order, mine, percent) {
  if (order.state === 'open') {
    return { label: t('orders.accept'), event: 'acceptOrder' }
  }
  if (mine && percent === 100 && (order.state === 'working' || order.state === 'accepted')) {
    return { label: t('orders.complete'), event: 'completeOrder' }
  }
  // Done but not billed: the invoice failed. The same call bills again
  // (client/ui/nui.lua) - before there was no button for it, and the order
  // blocked its vehicle.
  if (mine && order.state === 'done') {
    return { label: t('orders.bill_again'), event: 'completeOrder' }
  }
  return null
}

/**
 * An order row on the board.
 *
 * The shape is that of the system list: icon, title with plate badge and sub
 * line, on the right a number column and the state. The amount stands
 * right-aligned with tabular figures, so the amounts of the list line up
 * (ch. 05).
 */
export default function OrderCard({
  order, expanded, busy, mine, isBoss, onToggle, onAction, onStep, onHandover, onHover,
  discountRange,
}) {
  const percent = progress(order.steps)
  // Management may complete and re-bill another mechanic's order too;
  // 'Accept' only depends on the state anyway.
  const primary = mainAction(order, mine || isBoss, percent)
  const editable = mine && isEditable(order)

  // What management may do on ANOTHER mechanic's order - and only that.
  //
  // 'editable' is deliberately left alone. Buttons hang on it whose server
  // side deliberately stayed with the assigned mechanic: the handover to a
  // colleague (Lifecycle.handOver), the estimate (ownOrder without a
  // management exception) and the automatic steps. Loosening 'editable' across
  // the board would show management buttons the server then rejects with
  // 'order.not_yours' - worse than no button.
  const mayMove = editable || (isBoss && isEditable(order))
  const firstOpen = firstOpenStep(order)
  // Do NOT fall back to 'order.customer': that is the raw identifier
  // ('char1:0f35102871c6a3163a45...'), and it showed up in the middle of the
  // order list where a name belongs. The server deliberately leaves customers
  // reported offline nameless (Repository.describe), so we say so here
  // instead of showing a string that helps nobody.
  const customer = order.customerName || (order.customer ? t('orders.customer_offline') : null)
  const parties = [customer, order.mechanicName].filter(Boolean).join(' · ')

  return (
    <>
      <div
        className={`te-item ${expanded ? 'is-selected' : ''}`}
        role="button"
        tabIndex={0}
        onMouseEnter={onHover}
        onClick={() => onToggle(order.id)}
        onKeyDown={(event) => {
          if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault()
            onToggle(order.id)
          }
        }}
      >
        <Icon name="car" className="te-item__icon" />

        <div className="te-item__main">
          <div className="te-item__title">{order.vehicleLabel ?? order.plate}</div>
          <div className="te-item__sub">
            <span className="te-plate">{order.plate}</span>
            <span className="te-item__sub-text">{parties}</span>
          </div>
        </div>

        {/* Rush order and custody are STATES, not categories - hence status
            chips and no colour dots of their own. */}
        {(order.rush === 1 || order.rush === true) && (
          <StatusChip tone="warn">{t('orders.rush')}</StatusChip>
        )}

        {order.custody === 1 && (
          <StatusChip>{order.pickup === 1 ? t('pickup.ready') : t('nav.custody')}</StatusChip>
        )}

        <span className="te-item__figure">{formatMoney(order.price)}</span>

        <StatusChip tone={stateTone(order)}>
          {stateLabel(order)}
        </StatusChip>

        <Icon name="chevron" className="te-item__chevron" />
      </div>

      {/* The row itself carries NO mesh: it is a dense list row, and ch. 04
          explicitly excludes those. The area for it sits in the expanded
          head below. */}
      {expanded && (
        <div className="te-item-detail">
          {/* The head of the expanded order carries the mesh area: order
              number, discount, deposit and progress belong together and are
              the record that matters.

              ONE area over all four blocks, not four small ones - at the edge
              of two areas the mesh breaks (ch. 04). Density 3.0 is the
              system's guide value for exactly this case, the expanded list
              block: because merging pushes the node count towards the lower
              limit of 10, it is higher than for the large panels.

              The step list below the separator explicitly stays outside -
              there is no free space there, and the mesh would come across as
              noise. */}
          <MeshField className="te-mesh-field" density={3.0}>
            <div className="te-row" style={{ justifyContent: 'space-between' }}>
              <span className="te-meta">{t('orders.order_no', { id: order.id })}</span>
              <span className="te-num te-meta">{formatStamp(order.createdAt) || '—'}</span>
            </div>

            {/* Everyone on duty, as long as it is not billed - the way the
                server accepts it ('te_mechanic:setDiscount'). The field used
                to hang on 'editable', i.e. on one's OWN order: a voucher could
                only be entered on a customer's tuning order after accepting
                it, and so it was never found. */}
            {isEditable(order) && (
              <DiscountPicker
                order={order}
                range={discountRange}
                busy={busy}
                onAction={onAction}
              />
            )}

            {order.deposit > 0 && (
              <div className="te-row" style={{ justifyContent: 'space-between', marginTop: 'var(--te-s3)' }}>
                <span className="te-label">{t('quote.deposit')}</span>
                <span className="te-num">{formatMoney(order.deposit)}</span>
              </div>
            )}

            <div style={{ marginTop: 'var(--te-s4)' }}>
              <Progress title={t('orders.progress_short')} percent={percent}
                running={order.state === 'working'} />
            </div>
          </MeshField>

          <div className="te-rail te-rail--plain" style={{ margin: 'var(--te-s3) 0' }} />

          <StepList
            steps={order.steps}
            busy={busy}
            editable={editable}
            onAction={(action, index) => onStep(order, action, index)}
          />

          {/* All steps in one go. Going through the menu is the actual work
              on an order with twelve positions. */}
          {editable && mine && firstOpen && (
            <div className="mech-detail__row">
              <button
                className="te-btn te-btn--secondary te-btn--block"
                disabled={busy}
                onClick={() => onStep(order, 'startAuto', firstOpen)}
              >
                <span>{t('orders.auto_steps')}</span>
              </button>
            </div>
          )}

          {canQuote(order, mine) && (
            <div className="mech-detail__row">
              <button
                className="te-btn te-btn--secondary te-btn--block"
                disabled={busy}
                onClick={() => onAction('sendQuote', order.id, { plate: order.plate })}
              >
                <span>{t('quote.send')}</span>
              </button>
            </div>
          )}

          {mayMove && (
            <div className="mech-detail__row">
              {/* Only the assigned mechanic hands over: 'Lifecycle.handOver'
                  requires him, and it needs someone standing next to it. */}
              {editable && (
                <button className="te-btn te-btn--secondary" disabled={busy}
                  onClick={() => onHandover(order.id)}>
                  <span>{t('orders.handover')}</span>
                </button>
              )}

              {/* Back to the board, so a colleague can take it over. Unlike
                  the handover this needs nobody standing next to it - and
                  unlike cancelling, the order stays with its finished
                  steps. */}
              {canRelease(order) && (
                <button className="te-btn te-btn--secondary" disabled={busy}
                  onClick={() => onAction('releaseOrder', order.id)}>
                  <span>{t('orders.release')}</span>
                </button>
              )}

              <ConfirmButton
                disabled={busy}
                label={t('orders.cancel')}
                question={t('orders.cancel_confirm')}
                onConfirm={() => onAction('cancelOrder', order.id)}
              />
            </div>
          )}

          {canDeliver(order) && (
            <div className="mech-detail__row">
              {/* Only while the car really stands in the workshop garage. */}
              {order.custody === 1 && (
                <button
                  className="te-btn te-btn--secondary"
                  disabled={busy}
                  onClick={() => onAction('releasePickup', order.id,
                    order.pickup === 1 ? { cancel: true } : undefined)}
                >
                  <span>{order.pickup === 1 ? t('pickup.revoke') : t('pickup.release')}</span>
                </button>
              )}

              <button className="te-btn te-btn--secondary" disabled={busy}
                onClick={() => onAction('handOverVehicle', order.id)}>
                <span>{t('pickup.handover')}</span>
              </button>
            </div>
          )}

          {/* Reject while nobody has accepted. */}
          {order.state === 'open' && (
            <div className="mech-detail__row">
              <ConfirmButton
                className="te-btn--block"
                disabled={busy}
                label={t('orders.decline')}
                question={t('orders.decline_confirm')}
                onConfirm={() => onAction('cancelOrder', order.id)}
              />
            </div>
          )}

          {/* ONE primary button per view. This is it. */}
          {primary && (
            <div className="mech-detail__row">
              <button
                className="te-btn te-btn--primary te-btn--block"
                disabled={busy}
                onClick={() => onAction(primary.event, order.id, order.state === 'done' ? { again: true } : undefined)}
              >
                <span>{primary.label}</span>
              </button>
            </div>
          )}
        </div>
      )}
    </>
  )
}
