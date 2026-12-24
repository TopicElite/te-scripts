import { useMemo, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { formatAmount, formatMoney, t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Empty, Foot, Masthead, Panel, Scene, StatusChip } from '../../components/ui'
import { MeshField } from '../../components/Mesh'
import ReceiverPicker from '../estimate/ReceiverPicker'

const SEVERITY_ORDER = { critical: 0, major: 1, minor: 2 }

// The system's three grades, no more: critical is alert, everything below is
// a transition. A fourth grade is none (ch. 05).
const SEVERITY_TONE = { critical: 'alert', major: 'warn' }

function faultDetail(fault) {
  if (fault.count) return t('diagnostics.affected', { n: fault.count })

  // For a wear part the number says how much is USED UP - over 100 means
  // overdue. Without the word behind it, '64 %' reads just as well as
  // 'still 64 % good'.
  if (fault.optional) {
    const used = t('diagnostics.used', { n: fault.percent ?? 0 })
    return (fault.percent ?? 0) >= 100 ? `${used} · ${t('diagnostics.overdue')}` : used
  }

  // Damage (engine, body, paint) says that it is damage. '13 %' alone read as
  // a condition - so as almost broken.
  if (fault.percent) return t('diagnostics.damage', { n: fault.percent })
  return null
}

function bySeverity(a, b) {
  const rank = (f) => SEVERITY_ORDER[f.severity] ?? 9
  if (rank(a) !== rank(b)) return rank(a) - rank(b)

  // Same grade: the more worn part on top.
  return (b.percent ?? 0) - (a.percent ?? 0)
}

/**
 * A finding. Maintenance items can be chosen, damage cannot - that is the
 * reason the vehicle stands here.
 */
function Fault({ fault, selectable, checked, onToggle }) {
  const detail = faultDetail(fault)

  const body = (
    <>
      <Icon name={selectable ? 'wrench' : 'alert'} className="te-activity__icon" />
      <div className="te-activity__body">
        <div className="te-activity__title">{fault.label}</div>
        {detail && <div className="te-meta">{detail}</div>}
      </div>
      {typeof fault.price === 'number' && fault.price > 0 && (
        <span className="te-meta te-num">
          {formatMoney(fault.price)}
        </span>
      )}
      {fault.severity && (
        <StatusChip tone={SEVERITY_TONE[fault.severity]}>
          {t(`diagnostics.severity.${fault.severity}`)}
        </StatusChip>
      )}
    </>
  )

  if (!selectable) return <div className="te-activity">{body}</div>

  return (
    <label className={`te-activity mech-pick${checked ? ' is-on' : ''}`}>
      <input
        type="checkbox"
        className="mech-pick__box"
        checked={checked}
        onChange={onToggle}
      />
      {body}
    </label>
  )
}

/**
 * The result of reading out the faults.
 *
 * The total is the key figure - the customer decides by it. Below stand
 * first the damage, then the due maintenance: that does not go on the
 * invoice unasked, but it is in the findings so the mechanic can offer it.
 */
export default function DiagnosisPanel({ payload, onClose }) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const [picked, setPicked] = useState(() => new Set())

  // The extra discount the workshop gives. The customer's agreed discount
  // comes from the server and is not up for choice.
  const [discount, setDiscount] = useState(0)
  const [picking, setPicking] = useState(false)

  useEscape(() => (picking ? setPicking(false) : onClose()))

  const all = payload.faults ?? []
  const damage = useMemo(() => all.filter((f) => !f.optional).sort(bySeverity), [all])
  const due = useMemo(() => all.filter((f) => f.optional).sort(bySeverity), [all])

  // On the right are twelve items: six assemblies and six wear parts. Without
  // a separation that reads as one long list where engine and engine oil look
  // the same - but they wear for quite different reasons.
  const groups = useMemo(() => [
    { key: 'core', title: t('diagnostics.core_title'), items: due.filter((f) => f.group === 'core') },
    { key: 'service', title: t('diagnostics.due_title'), items: due.filter((f) => f.group !== 'core') },
  ].filter((g) => g.items.length > 0), [due])

  // The server's total covers the damage. What is clicked on top comes with
  // its single price - 'Pricing.orderTotal' is additive over the items, so
  // both add up.
  const total = (payload.total ?? 0)
    + due.reduce((sum, f) => (picked.has(f.id) ? sum + (f.price ?? 0) : sum), 0)

  function toggle(id) {
    setPicked((current) => {
      const next = new Set(current)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  }

  const services = [
    ...(payload.services ?? []),
    ...due.filter((f) => picked.has(f.id))
      .flatMap((f) => Array.from({ length: f.units ?? 1 }, () => f.service)),
  ]

  // What is broken goes along as display only: the customer should see the
  // reason, not only the items. Nothing is computed from it.
  const faultPayload = damage.map((fault) => ({
    label: fault.label,
    detail: faultDetail(fault),
  }))

  async function sendEstimate(target) {
    setBusy(true)
    setError(null)

    const response = await fetchNui('estimateSend', {
      plate: payload.plate,
      services,
      faults: faultPayload,
      target,
      discount,
    })

    setBusy(false)
    setPicking(false)

    if (response.ok) return onClose()
    setError(response.reason ?? 'app.error')
  }

  return (
    <Scene>
      <Panel className="te-panel--diag">
        <Masthead
          icon="alert"
          title={t('diagnostics.title')}
          sub={<span className="te-plate">{payload.plate}</span>}
          onClose={onClose}
        />

        {/* Key figure area with mesh (ch. 04). The two finding columns below
            have none: they are dense lists, the mesh would come across as
            noise there. At 62rem the area is clearly wider than the guide
            values of the preview, hence a smaller density for the same node
            count. */}
        <MeshField className="te-figure" density={2.0}>
          <div className="te-figure__amount">
            <span className="te-figure__currency">$</span>
            {formatAmount(total)}
          </div>
          <div className="te-figure__row">
            <span>
              <span className="te-label">{t('diagnostics.found')}</span>
              <span className="te-num">{damage.length}</span>
            </span>
            {picked.size > 0 && (
              <span className="te-meta">{t('diagnostics.selected', { n: picked.size })}</span>
            )}
          </div>
        </MeshField>

        <div className="te-rail te-rail--plain" />

        {/* The towing fee, if this vehicle was towed, so the mechanic sees the
            same total as the customer's estimate.

            A row of its own ABOVE the findings and explicitly NOT clickable:
            the trip happened, there is nothing to choose. It is already in
            'payload.total' (server/modules/repair.lua). */}
        {payload.towing && (
          <div className="mech-card__block">
            <span className="te-label">{t('diagnostics.towing_title')}</span>
            <div className="te-activity">
              <Icon name="car" className="te-activity__icon" />
              <div className="te-activity__body">
                <div className="te-activity__title">{payload.towing.label}</div>
                <div className="te-meta">{t('diagnostics.towing_hint')}</div>
              </div>
              <span className="te-meta te-num">
                {formatMoney(payload.towing.price)}
              </span>
            </div>
          </div>
        )}

        {/* Side by side instead of stacked: with a crashed vehicle the list
            got longer than the screen, and of all things the clickable
            maintenance was at the very bottom. If one of the two sides is
            missing, the other takes the full width. */}
        <div className={`mech-card__block mech-diag${
          damage.length === 0 || due.length === 0 ? ' mech-diag--single' : ''}`}
        >
          {damage.length === 0 && due.length === 0 && (
            <Empty icon="success" title={t('diagnostics.no_faults')} />
          )}

          {damage.length > 0 && (
            <div className="mech-diag__col">
              <span className="te-label">{t('diagnostics.faults_title')}</span>
              {damage.map((fault) => (
                <Fault key={`${fault.id}-${fault.service}`} fault={fault} />
              ))}
            </div>
          )}

          {due.length > 0 && (
            <div className="mech-diag__col">
              <span className="te-meta mech-diag__hint">{t('diagnostics.due_hint')}</span>

              {groups.map((group) => (
                <div key={group.key} className="mech-diag__group">
                  <span className="te-label">{group.title}</span>
                  {group.items.map((fault) => (
                    <Fault
                      key={`${fault.id}-${fault.service}`}
                      fault={fault}
                      selectable
                      checked={picked.has(fault.id)}
                      onToggle={() => toggle(fault.id)}
                    />
                  ))}
                </div>
              ))}
            </div>
          )}
        </div>

        <Foot note={error ? t(error) : t('estimate.send_hint')} bad={!!error}>
          <div className="mech-foot__actions">
            <label className="te-field mech-diag__discount">
              <span className="te-meta">{t('estimate.discount_label')}</span>
              <input
                type="number"
                min="0"
                max="100"
                value={discount}
                onChange={(event) => setDiscount(Number(event.target.value) || 0)}
              />
            </label>

            <button
              className="te-btn te-btn--primary te-btn--sm"
              disabled={busy || services.length === 0}
              onClick={() => setPicking(true)}
            >
              <span>{t('estimate.send')}</span>
            </button>
          </div>
        </Foot>

        {picking && (
          <ReceiverPicker
            busy={busy}
            onPick={sendEstimate}
            onCancel={() => setPicking(false)}
          />
        )}
      </Panel>
    </Scene>
  )
}
