import { t } from '../../hooks/useLocale'

// Vehicle extras: roof rack, bull bar, aerial, roof sign.
//
// They do not fit the pattern of all other choices. There the customer picks
// EXACTLY ONE variant and the tile shows it; here any number can be on at
// once. Hence checkboxes instead of a list, and hence the value is a mapping
// number -> on/off instead of an index.
//
// WHICH extras exist is up to the model (DoesExtraExist, see
// client/vehicle/variants.lua). The list comes finished from the client -
// there is deliberately no assumption here about what a vehicle could have.
export default function ExtraOptions({ variants, value, fitted, onChange }) {
  const items = variants?.items ?? []

  // The starting state: what is on at the vehicle right now. Without it all
  // checkboxes would be empty on open, and a customer adding just ONE extra
  // would have cancelled all others by accident.
  const current = value?.extras ?? fitted?.extras ?? {}

  const isOn = (id) => current[String(id)] === true

  const toggle = (id) => {
    const next = {}

    // Always send ALL extras of the model, not just the tapped one. The value
    // is the target state of the whole vehicle - a missing extra would simply
    // be unknown to the installation and stay as it was.
    for (const entry of items) {
      next[String(entry.id)] = entry.id === id ? !isOn(entry.id) : isOn(entry.id)
    }

    onChange({ extras: next })
  }

  const active = items.filter((entry) => isOn(entry.id)).length

  return (
    <section className="mech-section">
      <span className="te-label">
        {t('catalog.extras_on', { n: active, total: items.length })}
      </span>

      <div className="te-segment mech-opts">
        {items.map((entry) => (
          <button
            key={entry.id}
            className={isOn(entry.id) ? 'is-active' : ''}
            onClick={() => toggle(entry.id)}
          >
            {entry.label}
          </button>
        ))}
      </div>
    </section>
  )
}
