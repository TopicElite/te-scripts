import { useEffect, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Empty, Modal } from '../../components/ui'

/**
 * Hand the order on to a colleague.
 *
 * A modal and not a second window: it is a decision within the order, not a
 * place of its own. The distance to the colleague stands on the right in the
 * number column - that is what you choose by here.
 */
export default function HandoverPicker({ orderId, onDone, onFail, onCancel }) {
  const [colleagues, setColleagues] = useState(null)
  const [busy, setBusy] = useState(false)

  useEscape(() => onCancel())

  useEffect(() => {
    fetchNui('colleagues').then((response) => {
      setColleagues(response.ok ? response.colleagues : [])
    })
  }, [])

  async function handOver(targetSource) {
    setBusy(true)
    const response = await fetchNui('handOverOrder', { orderId, targetSource })
    setBusy(false)

    if (response.ok) onDone(response.order)
    else onFail(response)
  }

  return (
    <Modal
      title={t('orders.handover')}
      desc={t('orders.order_no', { id: orderId })}
      onClose={onCancel}
      actions={
        <button className="te-btn te-btn--ghost te-btn--sm" onClick={onCancel}>
          <span>{t('app.cancel')}</span>
        </button>
      }
    >
      {colleagues === null && <Empty icon="clock" title={t('app.loading')} />}
      {colleagues?.length === 0 && <Empty icon="people" title={t('orders.no_colleagues')} />}

      {colleagues?.length > 0 && (
        <div className="te-list mech-handover">
          {colleagues.map((colleague) => (
            <div
              key={colleague.source}
              className={`te-item ${busy ? 'is-disabled' : ''}`}
              role="button"
              tabIndex={0}
              onClick={() => !busy && handOver(colleague.source)}
              onKeyDown={(event) => {
                if (event.key === 'Enter' && !busy) handOver(colleague.source)
              }}
            >
              <Icon name="person" className="te-item__icon" />
              <div className="te-item__main">
                <div className="te-item__title">{colleague.name}</div>
                <div className="te-item__sub">
                  <span className="te-item__sub-text">{colleague.grade}</span>
                </div>
              </div>
              <span className="te-item__figure">{colleague.distance} m</span>
            </div>
          ))}
        </div>
      )}
    </Modal>
  )
}
