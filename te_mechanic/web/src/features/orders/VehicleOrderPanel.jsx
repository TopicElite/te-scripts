import { useCallback, useState } from 'react'
import { fetchNui, useNuiEvent } from '../../hooks/useNui'
import { formatAmount, t, reasonText } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { ConfirmButton, Foot, Masthead, Panel, Progress, Scene, StatusChip } from '../../components/ui'
import { MeshField } from '../../components/Mesh'
import StepList from './StepList'
import DiscountPicker from './DiscountPicker'
import { firstOpenStep, isEditable, progress, stateLabel, stateTone, withBusy } from './orderState'

/**
 * Who has the order - and the way to take it or hand it back.
 *
 * The button is secondary: the one primary button of this view is at the
 * bottom and completes the order (ch. 05).
 */
function Assignment({ order, mine, isBoss, busy, onAction }) {
  const unassigned = !order.mechanic

  return (
    <div className="te-row" style={{ justifyContent: 'space-between', gap: 'var(--te-s4)' }}>
      <div style={{ minWidth: 0 }}>
        <div className="te-row-title">
          {unassigned
            ? t('orders.unassigned')
            : mine ? t('orders.yours') : t('orders.taken_by')}
        </div>
        <div className="te-meta">
          {unassigned
            ? t('orders.unassigned_hint')
            : (order.mechanicName || t('orders.mechanic_offline'))}
        </div>
      </div>

      {unassigned ? (
        <button
          className="te-btn te-btn--secondary te-btn--sm"
          disabled={busy || order.state !== 'open'}
          onClick={() => onAction('acceptOrder')}
        >
          <span>{t('orders.accept')}</span>
        </button>
      ) : (
        (mine || isBoss) && (
          <button className="te-btn te-btn--secondary te-btn--sm" disabled={busy}
            onClick={() => onAction('releaseOrder')}>
            <span>{t('orders.release')}</span>
          </button>
        )
      )}
    </div>
  )
}

/**
 * The order card at the vehicle.
 *
 * Narrow, because the mechanic stands at the car and has to keep seeing it.
 * The amount is the key figure of the card - exactly once, on top in the header.
 */
export default function VehicleOrderPanel({ payload, onClose }) {
  const [order, setOrder] = useState(payload.order)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  // Feedback that is not an error - "completed and billed". Neutral in the
  // footer, not green: green is reserved for the primary button.
  const [notice, setNotice] = useState(null)

  useEscape(() => onClose())

  const mine = order.mechanic === payload.identifier
  // From the server, not from one's own job (server/order/api.lua,
  // 'orderForPlate'). Here it only controls which buttons appear.
  const isBoss = payload.isBoss === true
  // Management may cancel and complete another mechanic's order too. Steps
  // and handover stay with the assigned mechanic - the same split as in
  // OrderCard.
  const mayMove = (mine || isBoss) && isEditable(order)
  const percent = progress(order.steps)
  // An order reported done is closed for the steps (server: 'order.closed').
  // Only billing remains - see the button below.
  const editable = mine && isEditable(order) && order.state !== 'done'
  const firstOpen = firstOpenStep(order)

  // Every action is followed by a fresh read: the colleague's name and the step
  // states come from the server, and half of the actions change both.
  const reload = useCallback(async () => {
    const response = await fetchNui('orderForPlate', { plate: order.plate })

    if (response.ok) {
      setOrder(response.order)
      setError(null)
      return
    }

    // A billed OR cancelled order is no longer returned by 'orderForPlate'
    // (Repository.activeForPlate leaves both out). For a card that just billed
    // or cancelled, that is the normal case and no error - the card then
    // keeps its last state.

    if (response.reason === 'order.none_for_vehicle' && !isEditable(order)) return

    setError(reasonText(response))
  }, [order.plate, order.state])

  // 'withBusy' releases 'busy' even when Lua does not answer - otherwise the
  // whole card stays greyed out exactly when you need it.
  //
  // 'extra' carries what an action needs besides the order number - the rate
  // for the discount.
  const runAction = useCallback(async (event, extra) => {
    const response = await withBusy(setBusy,
      () => fetchNui(event, { orderId: order.id, ...extra }))

    if (!response.ok) return setError(reasonText(response))

    const next = response.order

    // TAKE OVER the state sent along, do not throw it away.
    //
    // That is not a shortcut but the only way: a cancelled order is no longer
    // returned by 'orderForPlate', so the reload below finds nothing. Discarding
    // the answer would leave the card on "Accepted" with "Cancel" clickable,
    // and the second click would bring "Something went wrong", because no
    // transition leads out of 'cancelled' (shared/order.lua).
    //
    // The names are only in the server's described version; the answer
    // carries the raw order.
    if (next) {
      setOrder((current) => ({
        ...current,
        ...next,
        mechanicName: next.mechanicName ?? current.mechanicName,
        customerName: next.customerName ?? current.customerName,
      }))
      setError(null)

      // No reload gets anything out of a closed order any more.
      if (!isEditable(next)) return
    }

    await reload()
  }, [order.id, reload])

  // A colleague moved this order on (step done, accepted, handed over). Quiet:
  // nobody pressed anything here, so a failed read keeps the card as it is.
  useNuiEvent('orderUpdated', async ({ id }) => {
    if (id !== order.id) return

    const response = await fetchNui('orderForPlate', { plate: order.plate })
    if (response.ok && response.order?.id === id) setOrder(response.order)
  })

  // The order dropped out elsewhere - someone else cancelled or declined it
  // while this card was open. Without these lines it kept showing "Accepted"
  // with buttons the server rejects.
  useNuiEvent('orderClosed', ({ id, state, payment }) => {
    if (id !== order.id) return

    // Billed is not "closed elsewhere": the completing card already says how it ended.
    const billed = state === 'billed'
    setOrder((current) => ({ ...current, state: state ?? 'cancelled', payment: payment ?? current.payment }))
    setError(null)
    if (!billed) setNotice('orders.closed_elsewhere')
  })

  // Completing bills in one go (client/ui/nui.lua). The answer says how it
  // went - there is NO reload afterwards: a billed order is no longer returned
  // by 'orderForPlate', and the reload attempt was exactly what wrote "There
  // is no order for this vehicle" onto the card while it still showed
  // "Working".
  const complete = useCallback(async () => {
    const response = await withBusy(setBusy,
      () => fetchNui('completeOrder', { orderId: order.id, again: order.state === 'done' }))

    if (!response.ok) {
      setNotice(null)
      return setError(reasonText(response))
    }

    setOrder((current) => ({
      ...current,
      ...(response.order ?? {}),
      // Only the server's described version has the names - the answer
      // carries the raw order.
      mechanicName: current.mechanicName,
      customerName: current.customerName,
      state: response.state ?? (response.billed ? 'billed' : 'done'),
      payment: response.payment ?? current.payment,
    }))
    setError(null)
    setNotice(response.billed
      ? (response.payment === 'pending' ? 'orders.completed_invoiced' : 'orders.completed_billed')
      : 'orders.completed_unbilled')
  }, [order.id, order.state])

  const runStep = useCallback(async (action, index) => {
    const response = await withBusy(setBusy, () => fetchNui('stepAction', {
      action,
      orderId: order.id,
      index,
      // 'startAuto' needs the order just like 'start': Lua then works through
      // the remaining steps from this copy.
      order: (action === 'start' || action === 'startAuto') ? order : undefined,
    }))

    if (!response.ok) return setError(reasonText(response))
    if (response.deferred) return

    await reload()
  }, [order, reload])

  return (
    <Scene align="left">
      <Panel className="te-panel--card">
        <Masthead
          icon="car"
          title={order.vehicleLabel ?? order.plate}
          // Do NOT fall back to 'order.customer': that is the raw identifier
          // ('char1:0f35...'). The server deliberately leaves customers
          // reported offline nameless (Repository.describe) - then we say so
          // instead of showing a string that helps nobody. Same treatment as
          // in OrderCard; this card is the one the mechanic has open while
          // working.
          sub={<><span className="te-plate">{order.plate}</span>
            <span>{order.customerName || t('orders.customer_offline')}</span></>}
          onClose={onClose}
        />

        {/* ONE mesh area over price AND progress, not one each. With a canvas
            under each of two neighbouring blocks, each has its own node set:
            lines cannot cross the separator, the cursor only ever affects one
            - the mesh breaks at the edge (ch. 04). And because merging halves
            the node count (2x10 -> 1x10), the density is raised accordingly. */}
        <MeshField className="te-mesh-field" density={2.6}>
          <div className="mech-card__figure">
            <div className="te-figure__amount">
              <span className="te-figure__currency">$</span>
              {formatAmount(order.price)}
            </div>
            <div className="te-row" style={{ justifyContent: 'space-between', marginTop: 'var(--te-s4)' }}>
              <span className="te-meta">{t('orders.order_no', { id: order.id })}</span>
              <div className="te-row" style={{ gap: 'var(--te-s2)' }}>
                {/* Rush order here too, not only on the board: whoever opens
                    the order via the vehicle should see that it has to go
                    first. Same condition as in OrderCard. */}
                {(order.rush === 1 || order.rush === true) && (
                  <StatusChip tone="warn">{t('orders.rush')}</StatusChip>
                )}
                <StatusChip tone={stateTone(order)}>
                  {stateLabel(order)}
                </StatusChip>
              </div>
            </div>

            {/* Here too and not only on the board: this card is the one the
                mechanic has open when he accepts a customer order - and that
                is exactly where the voucher field was looked for. Same
                condition as in OrderCard. */}
            {isEditable(order) && (
              <DiscountPicker
                order={order}
                range={payload.discountRange}
                busy={busy}
                onAction={(event, _orderId, extra) => runAction(event, extra)}
              />
            )}
          </div>

          <div className="mech-card__block">
            <Progress title={t('orders.progress_short')} percent={percent}
              running={order.state === 'working'} />
          </div>
        </MeshField>

        <div className="te-rail te-rail--plain" />

        <div className="mech-card__block">
          <Assignment order={order} mine={mine} isBoss={isBoss} busy={busy} onAction={runAction} />
        </div>

        <div className="mech-card__steps">
          <span className="te-label" style={{ marginBottom: 'var(--te-s2)' }}>
            {t('steps.title')}
          </span>

          <StepList
            steps={order.steps ?? []}
            busy={busy}
            editable={editable}
            onAction={runStep}
          />

          {/* All steps in one go.
              Here and not only in the tablet: the work happens AT THE VEHICLE,
              and this card is the one the mechanic has open then. */}
          {editable && firstOpen && (
            <button
              className="te-btn te-btn--secondary te-btn--block"
              style={{ marginTop: 'var(--te-s3)' }}
              disabled={busy}
              onClick={() => runStep('startAuto', firstOpen)}
            >
              <span>{t('orders.auto_steps')}</span>
            </button>
          )}
        </div>

        <Foot
          note={error ? t(error) : notice ? t(notice) : t('orders.progress', { percent })}
          bad={!!error}
        >
          <div className="mech-foot__actions">
            {/* Also on 'done', as long as it is not billed.
                If the invoice gets stuck, cancelling is the only way to free
                the vehicle again - without it the finished order blocks every
                further one for the same plate. The server explicitly logs this
                cancel as "closed without invoice"
                (server/order/lifecycle.lua). */}
            {mayMove && (
              <ConfirmButton
                className="te-btn--sm"
                disabled={busy}
                label={t('orders.cancel')}
                question={t('orders.cancel_confirm')}
                onConfirm={() => runAction('cancelOrder')}
              />
            )}
            {/* Also on 'done': then the invoice failed the first time, and the
                same button bills again. */}
            {mayMove && percent === 100 && (
              <button className="te-btn te-btn--primary te-btn--sm" disabled={busy}
                onClick={complete}>
                <span>{order.state === 'done' ? t('orders.bill_again') : t('orders.complete')}</span>
              </button>
            )}
          </div>
        </Foot>
      </Panel>
    </Scene>
  )
}
