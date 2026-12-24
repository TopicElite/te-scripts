import { createPortal } from 'react-dom'
import { useG } from '../store/layout'
import { Ic } from '../hud/icons'
import { t } from '../i18n'

function rgb(hex) {
  const n = parseInt(String(hex).slice(1), 16)
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255].join(',')
}

/**
 * Preview of the interaction menu (ox_target) while its section in the HUD
 * menu is open. Rebuilds the look of ox_target/web/style.css (same sizes at
 * 100 %); the real interface belongs to ox_target, which gets the values via
 * client/modules/target.lua.
 */
const OPTIONS = [
  ['lock', 'editor.target.unlock'],
  ['eye', 'editor.target.search'],
  ['wrench', 'editor.target.repair'],
]

export default function TargetPreview() {
  const color = useG('tgtColor') || '#00b600'
  const scale = (useG('tgtScale') || 100) / 100
  const style = { '--tp-accent': color, '--tp-accent-rgb': rgb(color), '--tp-s': scale }

  return createPortal(
    <div className="tp-root" style={style} aria-hidden="true">
      <div className="tp-eye">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round">
          <path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7z" />
          <circle cx="12" cy="12" r="3" />
        </svg>
      </div>
      <div className="tp-options">
        {OPTIONS.map(([icon, label], i) => (
          <div key={label} className={'tp-opt' + (i === 1 ? ' is-on' : '')}>
            <span className="tp-icon"><Ic n={icon} /></span>
            <span className="tp-label">{t(label)}</span>
          </div>
        ))}
      </div>
    </div>,
    document.body,
  )
}
