import { useEffect, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Empty, Modal } from '../../components/ui'

/**
 * Who the estimate goes to.
 *
 * Built like the order handover (features/orders/HandoverPicker): the same
 * list, the same distance on the right in the number column. It is the same
 * question - who of the people here gets this - and should not look
 * different.
 *
 * The difference: here EVERYONE nearby is listed, not only colleagues, and
 * the mechanic himself is included.
 */
export default function ReceiverPicker({ onPick, onCancel, busy }) {
  const [people, setPeople] = useState(null)

  useEscape(() => onCancel())

  async function load() {
    setPeople(null)

    const response = await fetchNui('estimateRecipients', {})
    setPeople(response.ok ? (response.players ?? []) : [])
  }

  useEffect(() => { load() }, [])

  return (
    <Modal
      title={t('estimate.receiver')}
      desc={t('estimate.receiver_hint')}
      onClose={onCancel}
      actions={
        <>
          <button className="te-btn te-btn--ghost te-btn--sm" onClick={load} disabled={busy}>
            <span>{t('estimate.refresh')}</span>
          </button>
          <button className="te-btn te-btn--ghost te-btn--sm" onClick={onCancel}>
            <span>{t('app.cancel')}</span>
          </button>
        </>
      }
    >
      {people === null && <Empty icon="clock" title={t('app.loading')} />}
      {people?.length === 0 && <Empty icon="people" title={t('estimate.nobody')} />}

      {people?.length > 0 && (
        <div className="te-list mech-handover">
          {people.map((person) => (
            <div
              key={person.source}
              className={`te-item ${busy ? 'is-disabled' : ''}`}
              role="button"
              tabIndex={0}
              onClick={() => !busy && onPick(person.source, person.name)}
              onKeyDown={(event) => {
                if (event.key === 'Enter' && !busy) onPick(person.source, person.name)
              }}
            >
              <Icon name="person" className="te-item__icon" />
              <div className="te-item__main">
                <div className="te-item__title">{person.name}</div>
                <div className="te-item__sub">
                  <span className="te-item__sub-text">
                    {person.isSelf ? t('estimate.you') : t('estimate.customer')}
                  </span>
                </div>
              </div>
              <span className="te-item__figure">{person.distance} m</span>
            </div>
          ))}
        </div>
      )}
    </Modal>
  )
}
