import { useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'

/**
 * The input above the service book view.
 *
 * No capital label above the field: the placeholder says what goes in
 * (ch. 03). The primary button of the view is 'Read out' - it is the action
 * this is about.
 */
export default function PlateBar({ busy, onSubmit }) {
  const [plate, setPlate] = useState('')

  async function readNearest() {
    const response = await fetchNui('nearestPlate')
    if (!response.ok) return

    setPlate(response.plate)
    onSubmit(response.plate)
  }

  return (
    <div className="mech-filter mech-filter--row">
      <label className="te-field te-field--num">
        <Icon name="search" />
        <input
          value={plate}
          placeholder={t('servicebook.plate_hint')}
          maxLength={12}
          aria-label={t('servicebook.plate')}
          onChange={(event) => setPlate(event.target.value.toUpperCase())}
          onKeyDown={(event) => {
            if (event.key === 'Enter') onSubmit(plate)
            if (event.key === 'Escape' && plate) {
              event.stopPropagation()
              setPlate('')
            }
          }}
        />
      </label>

      <button className="te-btn te-btn--secondary" disabled={busy} onClick={readNearest}>
        <span>{t('servicebook.read_nearest')}</span>
      </button>

      <button
        className="te-btn te-btn--primary"
        disabled={busy || !plate.trim()}
        onClick={() => onSubmit(plate)}
      >
        <span>{t('servicebook.open')}</span>
      </button>
    </div>
  )
}
