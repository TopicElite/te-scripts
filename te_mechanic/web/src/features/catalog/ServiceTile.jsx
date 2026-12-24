import { formatMoney, t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import ServiceIcon from './ServiceIcon'
import { entryPrice } from './grouping'

// Colour, chameleon and rims need a palette, a colour picker or a long grid
// - that fits into no tile.
export function isComplex(variants) {
  return variants?.kind === 'color'
    || variants?.kind === 'chameleon'
    || variants?.kind === 'wheels'
    // Extras are multiple choice: that does not fit into a tile with
    // back/next, they need the checkbox list in the panel.
    || variants?.kind === 'toggles'
}

function variantLabel(variants, value) {
  if (!variants || !value || value === true) return null

  // Stock exists on every mod slot, also on the rims. Without 'wheels' the
  // tile said "Variant 0", because -1 is in no label list.
  if ((variants.kind === 'mod' || variants.kind === 'wheels' || variants.kind === 'livery')
      && value.index === -1) {
    return t('catalog.variant_stock')
  }
  if (value.index !== undefined) {
    return variants.labels?.[value.index] ?? t('catalog.variant_n', { n: value.index + 1 })
  }
  // Extras: not "Variant 3", but how many are on.
  if (value.extras) {
    const on = Object.values(value.extras).filter(Boolean).length
    return t('catalog.extras_short', { n: on })
  }
  if (value.rgb) return t('catalog.free_color')
  if (value.color !== undefined) return t('catalog.variant_color', { n: value.color })

  return null
}

function variantCount(variants) {
  if (!variants) return null
  if (variants.kind === 'wheels') {
    return (variants.groups ?? []).reduce((sum, group) => sum + group.count, 0)
  }
  if (variants.kind === 'chameleon') return variants.paints?.length ?? variants.count
  if (variants.kind === 'toggles') return variants.items?.length ?? 0
  return variants.count
}

function InlineOptions({ variants, value, fitted, onChange }) {
  // For the livery only if it can be removed (variants.stock,
  // client/vehicle/variants.lua) - otherwise it stayed on forever.
  const allowStock = variants.kind === 'mod' || (variants.kind === 'livery' && variants.stock)
  const current = value?.index ?? (variants.kind === 'mod' ? -1 : null)
  const options = []

  if (allowStock) {
    options.push({
      key: 'stock',
      index: -1,
      label: fitted ? t('catalog.remove_fitted') : t('catalog.variant_stock'),
    })
  }

  for (let index = 0; index < variants.count; index += 1) {
    options.push({
      key: index,
      index,
      label: variants.labels?.[index] ?? t('catalog.variant_n', { n: index + 1 }),
    })
  }

  return (
    <div className="te-segment mech-opts">
      {options.map((option) => (
        <button
          key={option.key}
          className={current === option.index ? 'is-active' : ''}
          onClick={() => onChange({ ...(value === true ? null : value), index: option.index })}
        >
          <span>{option.label}</span>
          {fitted?.index === option.index && (
            <span className="te-meta">{t('catalog.fitted')}</span>
          )}
        </button>
      ))}
    </div>
  )
}

// A member that is already fitted (member.installed, see CatalogPanel) stays
// and says "fitted" but takes no click - ordered, it would be paid twice.
function Members({ entry, selected, fitted, onPick }) {
  return (
    <div className="te-segment mech-opts">
      {entry.members.map((member) => (
        <button
          key={member.id}
          className={member.id === selected?.id ? 'is-active' : ''}
          aria-disabled={member.installed || undefined}
          onClick={() => !member.installed && onPick(member)}
        >
          <span>{member.label}</span>
          <span className="te-meta">
            {member.id === fitted?.id || member.installed
              ? t('catalog.fitted')
              : formatMoney(member.price)}
          </span>
        </button>
      ))}
    </div>
  )
}

/**
 * A service as a tile.
 *
 * The system's tile: picture area with icon and price tag, below name and
 * sub line. Selected it is highlighted NEUTRALLY, not green - green is
 * reserved in the window for the one primary button (ch. 02).
 *
 * Expanded, the block does NOT go into the tile but becomes a row of its own
 * over the full grid width below: a variant list cannot be read in a 168px
 * tile, and a grid where one tile gets three times as high as its neighbours
 * falls apart.
 */
export default function ServiceTile({
  entry, category, variants, selection, fitted, expanded,
  onToggle, onPick, onChange, onRemove, onDetail, onHover,
}) {
  const group = entry.kind === 'group'

  const selected = group
    ? entry.members.find((member) => selection[member.id] !== undefined) ?? null
    : (selection[entry.id] !== undefined ? entry.service : null)

  const service = group ? (selected ?? entry.members[0]) : entry.service

  const fittedMember = group
    ? entry.members.find((member) => fitted[member.id] !== undefined) ?? null
    : (fitted[entry.id] !== undefined ? entry.service : null)

  const available = group || entry.service.available
  const serviceVariants = variants[service.id]
  const picked = Boolean(selected)
  const value = selected ? selection[selected.id] : undefined

  const expandable = group || Boolean(serviceVariants)
  const price = group && !selected ? entryPrice(entry) : service.price
  const count = variantCount(serviceVariants)

  const sub = !available
    ? t(entry.service.reason ?? 'catalog.unavailable')
    : picked
      ? (variantLabel(serviceVariants, value) ?? (group ? selected.label : t('catalog.picked')))
      : group
        ? (entry.hint ?? t('catalog.variant_count', { n: entry.members.length }))
        : count
          ? t('catalog.variant_count', { n: count })
          : t('catalog.no_variants')

  const classes = [
    'te-tile',
    'mech-tile',
    picked ? 'is-selected' : '',
    available ? '' : 'is-locked',
  ].filter(Boolean).join(' ')

  return (
    <>
      <div
        className={classes}
        role="button"
        tabIndex={available ? 0 : -1}
        title={available ? undefined : t(entry.service?.reason ?? 'catalog.unavailable')}
        onMouseEnter={onHover}
        onClick={() => available && onToggle(entry)}
        onKeyDown={(event) => {
          if (!available) return
          if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault()
            onToggle(entry)
          }
        }}
      >
        {/* The chevron sits at the height of the icon and all the way right,
            not in a row of its own below: in a tile of 8.5rem a row holding
            only an arrow is wasted height. */}
        <div className="te-tile__art">
          <ServiceIcon serviceId={service.id} category={category} />
          {available && expandable && (
            <Icon
              name="chevron"
              className={`te-item__chevron mech-tile__chevron ${expanded ? 'is-open' : ''}`}
            />
          )}
        </div>

        <div className="te-tile__body">
          <div className="te-tile__name te-truncate">
            {group ? entry.label : entry.service.label}
          </div>
          <div className="te-tile__note te-truncate">{sub}</div>

          <div className="te-tile__foot mech-tile__foot">
            <span className="te-item__figure mech-tile__price">
              {group && !selected ? `${t('catalog.price_from')} ` : ''}
              {formatMoney(price)}
            </span>
            {fittedMember && !picked && (
              <span className="te-meta">{t('catalog.fitted')}</span>
            )}
            {picked && <Icon name="check" className="mech-tile__check" />}
          </div>
        </div>
      </div>

      {expanded && (
        <div className="te-item-detail mech-tile__detail">
          {group && (
            <Members
              entry={entry}
              selected={selected}
              fitted={fittedMember}
              onPick={(member) => onPick(entry, member)}
            />
          )}

          {serviceVariants && !isComplex(serviceVariants) && (
            <InlineOptions
              variants={serviceVariants}
              value={value}
              fitted={fitted[service.id]}
              onChange={(next) => onChange(service.id, next)}
            />
          )}

          <div className="mech-detail__row">
            {serviceVariants && isComplex(serviceVariants) && (
              <button
                className="te-btn te-btn--secondary te-btn--block"
                onClick={() => onDetail(entry.id)}
              >
                <span>{t('catalog.choose_variant')}</span>
              </button>
            )}

            {picked && (
              <button className="te-btn te-btn--danger" onClick={() => onRemove(selected.id)}>
                <span>{t('catalog.remove')}</span>
              </button>
            )}
          </div>
        </div>
      )}
    </>
  )
}
