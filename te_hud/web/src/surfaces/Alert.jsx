import { useEffect, useRef } from 'react'
import { WindowHead, trapTab, useKeydown } from './parts'
import { RichText } from './rich'
import { t } from '../i18n'

/**
 * Confirmation dialog (lib.alertDialog).
 *
 * Answers with 'confirm' or 'cancel'. ESC is always 'cancel', even without a
 * cancel button - that is how ox_lib did it, and a window that ESC does not
 * get you out of is a bug report.
 *
 * The script sets the button labels through 'labels'. Without them the generic
 * text shows; the name of the action is always better ("Scrap" instead of
 * "Confirm").
 */
const SIZES = ['xs', 'sm', 'md', 'lg', 'xl']

export default function Alert({ props, emit }) {
  const labels = props.labels && !Array.isArray(props.labels) ? props.labels : {}
  const size = SIZES.indexOf(props.size) === -1 ? 'md' : props.size

  // Against the double click: exactly one answer goes to Lua.
  const sent = useRef(false)
  const win = useRef(null)
  const confirm = useRef(null)

  function answer(value) {
    if (sent.current) return
    sent.current = true
    emit('close', value)
  }

  // Enter confirms without the mouse having to touch the window first.
  useEffect(() => {
    if (confirm.current) confirm.current.focus()
  }, [])

  useKeydown((event) => {
    if (event.key === 'Escape') {
      event.preventDefault()
      answer('cancel')
    } else {
      trapTab(event, win.current)
    }
  })

  return (
    <div className={`sf-modal ${props.centered ? '' : 'sf-modal--top'}`}>
      <div
        className={`sf-win sf-win--${size} sf-pop`}
        ref={win}
        role="alertdialog"
        aria-modal="true"
        aria-label={String(props.header || '')}
      >
        <WindowHead title={String(props.header || '')} onClose={() => answer('cancel')} />

        <div className={`sf-body ${props.overflow ? 'sf-body--short' : ''}`}>
          <RichText text={props.content} />
        </div>

        <div className="sf-actions">
          {props.cancel ? (
            <button type="button" className="te-btn te-btn--ghost" onClick={() => answer('cancel')}>
              <span>{labels.cancel || t('surfaces.cancel')}</span>
            </button>
          ) : null}
          <button
            type="button"
            className="te-btn te-btn--primary"
            ref={confirm}
            onClick={() => answer('confirm')}
          >
            <span>{labels.confirm || t('surfaces.confirm')}</span>
          </button>
        </div>
      </div>
    </div>
  )
}
