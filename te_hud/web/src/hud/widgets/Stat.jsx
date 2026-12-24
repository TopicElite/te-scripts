import Frame from '../Frame'
import { Ic } from '../icons'
import { pct } from '../format'
import { useHud } from '../../store/hud'
import { useG } from '../../store/layout'

/**
 * One status value: health, armour, food, drink, alcohol, air.
 * Each is a display of its own and can be moved on its own; the style
 * (ring, fill, bar) applies to all of them together.
 *
 * The value sits as --v on the element itself. Ring and fill read it in the
 * CSS; there is no animation between two values.
 */
export default function Stat({ def }) {
  const value = pct(useHud(def.stateKey))
  // Only air depends on a second key (under water). The other values depend
  // on a key that never changes.
  const swapped = useHud(def.swapKey || 'edit') === true && !!def.swapKey
  const edit = useHud('edit')
  const down = useHud('down') === true
  const style = useG('stat')
  const nums = useG('nums')
  const lowOnly = useG('lowOnly')
  const lowAt = useG('lowAt')

  if (!edit) {
    if (down) return null
    if (def.onlyAboveZero && value <= 0) return null
    // Air appears only under water, but there even when the supply is full.
    if (def.onlyWhenSwapped && !swapped) return null
    if (lowOnly && !def.onlyAboveZero) {
      if (value >= lowAt) return null
      // No armour is not a need, it is nothing.
      if (def.hideAtZero && value <= 0) return null
    }
  }

  const bar = style === 'bar'
  const showNum = bar || nums
  let cls = 'hud-st hud-st--' + style
  if (showNum && !bar) cls += ' has-n'

  return (
    <Frame def={def}>
      <div className={cls} style={{ '--v': value }}>
        <Ic n={swapped ? def.swapIcon : def.icon} />
        {bar && (
          <span className="hud-st__tr">
            <span style={{ transform: 'scaleX(' + value / 100 + ')' }} />
          </span>
        )}
        {showNum && <b>{value}</b>}
      </div>
    </Frame>
  )
}
