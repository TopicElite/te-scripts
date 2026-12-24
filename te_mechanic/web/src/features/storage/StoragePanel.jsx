import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import { Foot, StatusChip } from '../../components/ui'

// The storage IS an inventory stash. So it also shows the inventory's view:
// one press here, the tablet closes, the inventory opens.
//
// There is ONE storage per business. The shelves in the workshop are walking
// targets and all point into it - so they only appear as a hint in the
// footer. Parts are bought by the business in a wholesale shop of the
// inventory.
//
// The tablet opens EVERYWHERE, the storage does not: it can only be opened
// while the mechanic stands at a shelf of his business (Config.Storage.reach).
// 'atStorage' says whether he does, and is sent along while the tablet is
// open - whoever walks there sees the button unlock without closing
// anything.
//
// Locked and not hidden: a button that disappears looks like a bug. One that
// is grey and says why next to it is information.
export default function StoragePanel({ payload, onHover }) {
  const [busy, setBusy] = useState(false)

  const areas = payload?.workshop?.areas ?? []
  const near = payload?.workshop?.atStorage === true
  const blocked = busy || !near

  async function open() {
    setBusy(true)
    await fetchNui('openStash', {})
    setBusy(false)
  }

  const shelves = areas.map((area) => t(`storage.area.${area}`)).join(' · ')

  return (
    <>
      <div className="te-list mech-list" onMouseLeave={() => onHover?.(-1)}>
        {/* ONE element, no element in an element: the rebuild had left a card
            in a card here. */}
        <div
          className={`te-item ${blocked ? 'is-disabled' : ''}`}
          role="button"
          tabIndex={blocked ? -1 : 0}
          aria-disabled={blocked}
          onMouseEnter={() => onHover?.(0)}
          onClick={() => !blocked && open()}
          onKeyDown={(event) => {
            if ((event.key === 'Enter' || event.key === ' ') && !blocked) {
              event.preventDefault()
              open()
            }
          }}
        >
          <Icon name="box" className="te-item__icon" />
          <div className="te-item__main">
            <div className="te-item__title">{t('storage.title')}</div>
            <div className="te-item__sub">
              {!near && <StatusChip tone="warn">{t('storage.too_far_chip')}</StatusChip>}
              <span className="te-item__sub-text">
                {near ? t('storage.open_hint') : t('storage.too_far')}
              </span>
            </div>
          </div>
          {near && <Icon name="chevron" className="te-item__chevron" />}
        </div>
      </div>

      <Foot note={shelves ? t('storage.shelves', { shelves }) : t('storage.no_areas')} />
    </>
  )
}
