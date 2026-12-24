import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { formatMoney, t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Foot, Masthead, Panel, Progress, Scene } from '../../components/ui'

/**
 * The custody lot from the CUSTOMER's view.
 *
 * He sees two things here: how far the workshop is with his vehicle and how
 * he gets it back.
 *
 * The confirmation stays in the card instead of opening another window:
 * whoever presses 'Take back' sees in the same place what that means.
 */
function OrderRow({ order, busy, onReclaim }) {
  const [asking, setAsking] = useState(false)

  const total = order.total ?? 0
  const done = order.done ?? 0
  const open = Math.max(0, total - done)
  const percent = total > 0 ? Math.floor((done / total) * 100) : 0

  return (
    <div className={`mech-custody__row${asking ? ' is-asking' : ''}`}>
      <div className="te-row" style={{ justifyContent: 'space-between' }}>
        <div className="te-row">
          <Icon name="car" className="te-activity__icon" />
          <div>
            <div className="te-activity__title">{order.vehicle || order.plate}</div>
            <span className="te-plate">{order.plate}</span>
          </div>
        </div>

        {/* If everything is done and billed, the customer only picks up - that
            needs no confirmation and certainly no warning about open work
            being lost. */}
        {!asking && (
          <button
            className={`te-btn te-btn--sm ${order.ready ? 'te-btn--primary' : 'te-btn--secondary'}`}
            disabled={busy}
            onClick={() => (order.ready ? onReclaim(order) : setAsking(true))}
          >
            <span>{order.ready ? t('custody.collect') : t('custody.reclaim')}</span>
          </button>
        )}
      </div>

      {/* Without an order there is no progress a bar could show - only the
          reason why the car stands here. */}
      <div style={{ marginTop: 'var(--te-s3)' }}>
        {order.orderless ? (
          <div className="te-meta">{t('custody.no_order')}</div>
        ) : (
          <Progress
            title={total > 0
              ? t('custody.progress', { done, total })
              : t('custody.not_started')}
            percent={percent}
            running={percent > 0 && percent < 100}
          />
        )}
      </div>

      {/* The warning only when something really is open. */}
      {asking && (
        <div className="mech-custody__ask">
          <div className={open > 0 ? 'te-meta te-meta--warn' : 'te-meta'}>
            {open > 0
              ? t('custody.desk_warning', { n: open })
              : t('custody.reclaim_ready')}
          </div>

          {/* What it costs, before he agrees. With work he never agreed to the
              server refuses, so he reads the reason here already. */}
          {order.unagreed ? (
            <div className="te-meta te-meta--warn">{t('custody.unpaid_work')}</div>
          ) : (
            <div className="te-text">{t('custody.reclaim_cost', { amount: formatMoney(order.due ?? 0) })}</div>
          )}

          <div className="mech-detail__row" style={{ marginTop: 'var(--te-s3)' }}>
            <button
              className="te-btn te-btn--primary te-btn--sm"
              disabled={busy}
              onClick={() => onReclaim(order)}
            >
              <span>{t('custody.confirm')}</span>
            </button>
            <button
              className="te-btn te-btn--ghost te-btn--sm"
              disabled={busy}
              onClick={() => setAsking(false)}
            >
              <span>{t('custody.back')}</span>
            </button>
          </div>
        </div>
      )}
    </div>
  )
}

export default function CustodyPanel({ payload, onClose }) {
  const [busy, setBusy] = useState(false)

  useEscape(() => onClose())

  const orders = payload.orders ?? []

  async function reclaim(order) {
    setBusy(true)
    await fetchNui('custodyReclaim', { orderId: order.id, plate: order.plate })
    setBusy(false)
    onClose()
  }

  return (
    <Scene>
      <Panel className="te-panel--card">
        <Masthead
          icon="case"
          title={t('custody.desk_title')}
          sub={payload.workshop}
          onClose={onClose}
        />

        <div className="mech-scroll mech-card__block">
          {orders.map((order) => (
            <OrderRow
              key={order.id}
              order={order}
              busy={busy}
              onReclaim={reclaim}
            />
          ))}
        </div>

        <Foot note={t('custody.foot')} />
      </Panel>
    </Scene>
  )
}
