import { useCallback, useEffect, useRef, useState } from 'react'
import { t } from '../../hooks/useLocale'
import { Tabs } from '../../components/ui'

// Rims are the longest list in the catalog. Up and down move column-wise
// through the grid, left and right in order.

function useColumnCount(gridRef, deps) {
  const [columns, setColumns] = useState(1)

  useEffect(() => {
    const grid = gridRef.current
    if (!grid) return

    function measure() {
      const items = Array.from(grid.children)
      if (items.length === 0) return

      const top = items[0].offsetTop
      const inFirstRow = items.filter((item) => item.offsetTop === top).length
      setColumns(Math.max(1, inFirstRow))
    }

    measure()

    const observer = new ResizeObserver(measure)
    observer.observe(grid)
    return () => observer.disconnect()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps)

  return columns
}

function nextIndex(key, current, count, columns) {
  const column = current % columns

  // The last row is rarely full: one column further can lie behind the end of
  // the list. Then it continues at the front instead of on an index that does
  // not exist.
  const inList = (index) => (index >= 0 && index < count ? index : 0)

  if (key === 'ArrowRight') return (current + 1) % count
  if (key === 'ArrowLeft') return (current - 1 + count) % count

  if (key === 'ArrowDown') {
    const below = current + columns
    if (below < count) return below

    return inList((column + 1) % columns)
  }

  if (key === 'ArrowUp') {
    const above = current - columns
    if (above >= 0) return above

    const target = (column - 1 + columns) % columns
    let last = -1

    for (let index = target; index < count; index += columns) last = index
    return inList(last)
  }

  return current
}

export default function WheelOptions({ variants, value, fitted, onChange }) {
  const groups = variants.groups ?? []
  const [group, setGroup] = useState(
    () => groups.find((entry) => entry.wheelType === value?.wheelType) ?? groups[0],
  )

  const gridRef = useRef(null)
  const columns = useColumnCount(gridRef, [group?.wheelType, groups.length])

  // "Stock" is index -1, as on every other mod slot.
  //
  // This tile was the only one missing here: whoever had fitted aftermarket
  // rims once could not get back to the stock rims - the grid only shows the
  // existing rims, and it starts at 0. Sent without a rim type: the wheel
  // type belongs to an aftermarket rim, the stock wheel has its own.
  const stock = value?.index === -1
  const count = group?.count ?? 0
  const current = !stock && value?.wheelType === group?.wheelType ? (value?.index ?? 0) : 0

  // Names come from the game (client/vehicle/variants.lua, 'labelFor'). If
  // they are missing - old tablet, add-on rim without a stored name -,
  // nothing changes: then 'names' is empty and only numbers are shown.
  const names = group?.labels ?? []
  const selectedName = stock ? null : names[current] ?? null
  const hasNames = names.length > 0

  const onKeyDown = useCallback((event) => {
    if (!group || count === 0) return
    if (!event.key.startsWith('Arrow')) return

    const target = event.target
    if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA')) return

    event.preventDefault()

    const index = nextIndex(event.key, current, count, columns)
    if (index !== current) onChange({ index, wheelType: group.wheelType })
  }, [group, count, columns, current, onChange])

  useEffect(() => {
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [onKeyDown])

  useEffect(() => {
    const grid = gridRef.current
    if (!grid) return

    const item = grid.children[current]
    if (item) item.scrollIntoView({ block: 'nearest' })
  }, [current, group])

  if (!group) return null

  return (
    <>
      <Tabs
        className="mech-tabs--wrap"
        tabs={groups.map((entry) => ({ id: String(entry.wheelType), label: entry.label }))}
        active={String(group.wheelType)}
        onSelect={(id) => setGroup(groups.find((entry) => String(entry.wheelType) === id))}
      />

      <div className="mech-section">
        {/* Stock stands ABOVE the grid and not in it: it belongs to no rim
            type, and in the grid it would be one number among a hundred. */}
        <div className="te-segment mech-opts">
          <button
            className={stock ? 'is-active' : ''}
            onClick={() => onChange({ index: -1 })}
          >
            <span>{fitted ? t('catalog.remove_fitted') : t('catalog.variant_stock')}</span>
          </button>
        </div>

        {/* The name of the SELECTED rim.
            The grid stays a grid of numbers - with up to a hundred entries
            per rim type a list of words would be unusable. The name still
            belongs on screen (players asked for it), so it stands here, where
            there is a row anyway. Without it the key hint stands alone. */}
        <p className="te-meta">
          {selectedName ? `${selectedName} · ` : ''}{t('catalog.wheel_keys')}
        </p>

        {/* The longest list of the catalog - hence a grid of numbers and not
            a row of words. */}
        <div className={`mech-wheels${hasNames ? ' mech-wheels--named' : ''}`} ref={gridRef}>
          {Array.from({ length: count }, (_, index) => (
            <button
              key={index}
              className={`te-btn te-btn--secondary te-btn--sm ${
                !stock && value?.index === index && value?.wheelType === group.wheelType
                  ? 'is-picked' : ''
              }`}
              onClick={() => onChange({ index, wheelType: group.wheelType })}
              title={names[index] ?? undefined}
            >
              {/* The number stays even when there is a name: people remember
                  and say "rim 14", and where GTA has no name stored, it is
                  the only thing left. */}
              {hasNames ? (
                <>
                  <span className="mech-wheel__nr">{index + 1}</span>
                  <span className="mech-wheel__name">{names[index] ?? ''}</span>
                </>
              ) : (
                <span>{index + 1}</span>
              )}
            </button>
          ))}
        </div>
      </div>
    </>
  )
}
