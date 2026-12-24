import { useCallback, useEffect, useMemo, useState } from 'react'
import { fetchNui, useNuiEvent } from '../../hooks/useNui'
import { reasonText, t } from '../../hooks/useLocale'
import { Empty, Foot, SearchField, Tabs } from '../../components/ui'
import OrderCard from './OrderCard'
import HandoverPicker from './HandoverPicker'
import { withBusy } from './orderState'

// 'Mine' shows what still needs work - a CANCELLED order is not part of it.
//
// Otherwise a cancelled order stays in the mechanic's list, and the next click
// on "Cancel" brings "Something went wrong": no transition leads out of
// 'cancelled' (shared/order.lua).
const CLOSED = { billed: true, cancelled: true }

// Only management sees 'All', and the tab is the reason the feature exists.
//
// The server has always delivered ALL orders of the business
// (Repository.byWorkshop only filters by 'workshop', never by 'mechanic') -
// they were invisible only because of this table: a colleague's order in
// 'accepted' or 'working' falls through 'open' (no), 'mine' (no) and 'done'
// (no) and so stood in no list. Such orders lay stuck for days and locked
// their plates.
const FILTERS = {
  open: (order) => order.state === 'open',
  mine: (order, identifier) => order.mechanic === identifier && !CLOSED[order.state],
  all: (order) => !CLOSED[order.state],
  done: (order) => order.state === 'done' || order.state === 'billed',
}

// Lua reports these itself, with the values in the text (client/ui/nui.lua).
const TOLD_BY_LUA = { sendQuote: true, setDiscount: true, releasePickup: true, handOverVehicle: true }

function matches(order, term) {
  if (!term) return true

  const haystack = [order.plate, order.vehicleLabel, order.customerName, order.customer]
    .filter(Boolean)
    .join(' ')
    .toLowerCase()

  return haystack.includes(term)
}

export default function OrdersPanel({ identifier, onHover, onExpanded }) {
  const [orders, setOrders] = useState([])
  const [tab, setTab] = useState('open')
  const [search, setSearch] = useState('')
  const [expanded, setExpanded] = useState(null)
  const [busy, setBusy] = useState(false)
  const [handover, setHandover] = useState(null)
  // Why the last action was refused; a refusal without a word looks like a dead button.
  const [error, setError] = useState(null)
  // The allowed discount range comes from the server, so the tablet does not
  // offer what the server then rejects.
  const [discountRange, setDiscountRange] = useState({ min: 1, max: 0 })
  // Comes from the server's answer, not from the player's job
  // (server/order/api.lua). Here it only controls the display; every action
  // is checked again on the server.
  const [isBoss, setIsBoss] = useState(false)

  const reload = useCallback(async () => {
    const response = await fetchNui('listOrders')
    setOrders(response.ok ? response.orders : [])

    if (response.ok) {
      setDiscountRange({ min: response.minDiscount ?? 1, max: response.maxDiscount ?? 0 })
      setIsBoss(response.isBoss === true)
    }
  }, [])

  useEffect(() => {
    reload()
  }, [reload])

  // If someone loses the right (duty ended, rank changed) while the 'All' tab
  // was active, the list would point at a filter that no longer exists -
  // 'FILTERS[tab]' would be undefined and the call a crash.
  useEffect(() => {
    if (tab === 'all' && !isBoss) setTab('open')
  }, [tab, isBoss])

  useEffect(() => {
    onExpanded?.(expanded !== null)
  }, [expanded, onExpanded])

  // An order dropped out while the board was open - cancelled or declined,
  // by whoever. The board fetches the state itself instead of showing the
  // old one (Lua: 'te_mechanic:orderClosed').
  useNuiEvent('orderClosed', () => { reload() })
  useNuiEvent('ordersChanged', () => { reload() })
  useNuiEvent('orderUpdated', () => { reload() })

  function replaceOrder(updated) {
    if (!updated) return
    setOrders((current) => current.map((order) => (order.id === updated.id ? updated : order)))
  }

  // 'extra' for everything that has to go along besides the order number -
  // the estimate needs the plate, because Lua finds the vehicle by it and the
  // server needs its value to compute.
  const runAction = useCallback(async (event, orderId, extra) => {
    // Via 'withBusy': it releases 'busy' even when Lua does not answer.
    // Without it the whole card stayed greyed out as soon as a Lua callback
    // hung - and the most common case for that is exactly the button you
    // need then ("Bill again").
    setError(null)
    const response = await withBusy(setBusy,
      () => fetchNui(event, { orderId, ...extra }))
    if (!response.ok && !TOLD_BY_LUA[event]) setError(reasonText(response))

    // Completing bills right away and returns no described order (no names,
    // no new state) - the board then fetches the state itself, billed ones
    // are under 'Completed' there.
    if (response.ok && event !== 'completeOrder') {
      replaceOrder(response.order)
      return
    }
    reload()
  }, [reload])

  // 'start' hands over to the game: the panel closes and the mechanic does the
  // work at the vehicle, so there is no updated order to put back here.
  // 'startAuto' is the same, only Lua then appends the remaining steps - and
  // therefore also needs the complete order.
  const runStep = useCallback(async (order, action, index) => {
    setError(null)
    const response = await withBusy(setBusy, () => fetchNui('stepAction', {
      action,
      orderId: order.id,
      index,
      order: (action === 'start' || action === 'startAuto') ? order : undefined,
    }))

    if (!response.ok) return setError(reasonText(response))
    if (!response.deferred) replaceOrder(response.order)
  }, [])

  const inTab = useMemo(
    () => orders.filter((order) => FILTERS[tab](order, identifier)),
    [orders, tab, identifier],
  )

  const term = search.trim().toLowerCase()
  const visible = inTab.filter((order) => matches(order, term))

  function countIn(id) {
    return orders.filter((order) => FILTERS[id](order, identifier)).length
  }

  // The number on the tab answers the question the mechanic has when the
  // tablet opens: is anything pending? It counts the tab, not the search.
  const tabs = [
    { id: 'open', label: t('orders.open'), count: countIn('open') },
    { id: 'mine', label: t('orders.mine'), count: countIn('mine') },
    ...(isBoss ? [{ id: 'all', label: t('orders.all'), count: countIn('all') }] : []),
    { id: 'done', label: t('orders.done'), count: countIn('done') },
  ]

  return (
    <>
      <Tabs tabs={tabs} active={tab} onSelect={(id) => { setTab(id); setError(null) }} />

      <div className="mech-filter">
        <SearchField
          value={search}
          onChange={setSearch}
          count={term ? `${visible.length} / ${inTab.length}` : null}
          placeholder={t('orders.search')}
        />
      </div>

      <div className="te-rail" />

      <div className="te-list mech-list" onMouseLeave={() => onHover?.(-1)}>
        {visible.length === 0 && <Empty icon="case" title={t('orders.no_orders')} />}

        {/* A rush order is paid right of way. If it drowns in the list, the
            customer paid for nothing. */}
        {visible.map((order, index) => (
          <OrderCard
            key={order.id}
            order={order}
            expanded={expanded === order.id}
            busy={busy}
            mine={order.mechanic === identifier || tab === 'mine'}
            isBoss={isBoss}
            onToggle={(id) => setExpanded(expanded === id ? null : id)}
            onAction={runAction}
            onStep={runStep}
            discountRange={discountRange}
            onHandover={setHandover}
            onHover={() => onHover?.(index)}
          />
        ))}
      </div>

      <Foot note={error || t('orders.count', { n: visible.length })} bad={!!error} />

      {handover !== null && (
        <HandoverPicker
          orderId={handover}
          onDone={(order) => {
            replaceOrder(order)
            setHandover(null)
          }}
          onFail={(response) => {
            setError(reasonText(response))
            setHandover(null)
          }}
          onCancel={() => setHandover(null)}
        />
      )}
    </>
  )
}
