import Frame from '../Frame'
import { Ic } from '../icons'
import { useHud } from '../../store/hud'
import { t } from '../../i18n'

/** Voice and radio: microphone, range as steps, radio channel. */
export default function Voice({ def }) {
  const v = useHud('voice')
  if (!v) return null

  // As many steps as yaca-voice actually has (8 on the server). The upper
  // limit only catches broken values.
  const ranges = Math.max(1, Math.min(16, v.ranges || 3))
  const steps = []
  for (let i = 1; i <= ranges; i++) {
    steps.push(
      <span key={i} className={i <= v.range ? 'is-on' : undefined} style={{ height: 14 * (0.4 + (0.6 * i) / ranges) + 'px' }} />,
    )
  }

  const icon = v.muted ? 'micoff' : v.megaphone ? 'megaphone' : 'mic'
  let mic = 'hud-voice__mic'
  if (v.muted) mic += ' is-muted'
  else if (v.talking) mic += ' is-talking'

  return (
    <Frame def={def}>
      <div className="hud-panel hud-voice">
        <span className={mic}>
          <Ic n={icon} />
        </span>
        <span className="hud-voice__rng">{steps}</span>
        {v.radio !== false && v.radio !== undefined && v.radio !== null && (
          <span className={'hud-voice__radio' + (v.radioTalking ? ' is-talking' : '')}>
            <span className="hud-muted">{t('hud.voice.radio')}</span>
            <span className="hud-num">{v.radio}</span>
          </span>
        )}
      </div>
    </Frame>
  )
}
