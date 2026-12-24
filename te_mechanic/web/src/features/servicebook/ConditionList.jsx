import { Gauge } from '../../components/ui'

/**
 * Condition of the parts.
 *
 * Here the condition bar is right: the fill shows severity - little left
 * means red, not "little done" (ch. 05).
 */
export default function ConditionList({ title, entries }) {
  if (!entries?.length) return null

  return (
    <section className="mech-section">
      <span className="te-label">{title}</span>
      <div className="mech-section__body">
        {entries.map((entry) => {
          const left = Math.max(0, 100 - (entry.percent ?? 0))

          return (
            <Gauge key={entry.part} label={entry.label} percent={left} value={`${left} %`} />
          )
        })}
      </div>
    </section>
  )
}
