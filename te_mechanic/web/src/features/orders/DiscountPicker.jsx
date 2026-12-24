import { useEffect, useState } from 'react'
import { t } from '../../hooks/useLocale'

// The discount the business gives itself. The range comes from the server
// (Config.Pricing), '0' means none.
//
// Typed freely and not chosen: a list over the whole range would be too long
// to click (1 to 100), and the estimate has an input field next to it anyway
// - two controls for the same number would be one too many. Taken over when
// the field is left or with the enter key.
//
// The hooks stand BEFORE the exit without a range: if the range only arrives
// after the first draw, the number of hooks would change otherwise, and
// React aborts the card.
export default function DiscountPicker({ order, range, busy, onAction }) {
  const current = order.discount ?? 0
  const [value, setValue] = useState(current)

  useEffect(() => { setValue(current) }, [current])

  if (!range || !range.max || range.max < range.min) return null

  function commit() {
    const raw = Number(value) || 0

    // 0 means 'none' and lies outside the range - otherwise the smallest
    // allowed rate would also be the smallest possible one.
    const percent = raw <= 0
      ? 0
      : Math.min(Math.max(raw, range.min ?? 0), range.max)

    setValue(percent)
    if (percent !== current) onAction('setDiscount', order.id, { percent })
  }

  return (
    <div className="te-row" style={{ justifyContent: 'space-between', marginTop: 'var(--te-s3)' }}>
      <span className="te-label">{t('orders.discount')}</span>
      <label className="te-field te-field--num" style={{ width: '9rem' }}>
        <input
          type="number"
          min={0}
          max={range.max}
          value={value}
          disabled={busy}
          aria-label={t('orders.discount')}
          onChange={(event) => setValue(event.target.value)}
          onBlur={commit}
          onKeyDown={(event) => { if (event.key === 'Enter') commit() }}
        />
        <span className="te-dim">%</span>
      </label>
    </div>
  )
}
