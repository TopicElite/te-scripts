import { useEffect, useRef, useState } from 'react'
import { isEnvBrowser, useNuiEvent } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'

const EMPTY = { task: null, hint: null, cancel: false, key: null }

function Key({ children }) {
  return <kbd className="te-key">{children}</kbd>
}

/**
 * The running work step.
 *
 * Filled neutrally with running struts: progress is not success, and
 * "in progress" needs no colour change (ch. 05).
 */
function Bar({ label, duration, token, cancel }) {
  const [run, setRun] = useState(false)
  // The remaining time, second by second. Before, the TOTAL duration stood
  // here and never changed: for a step over 65 seconds '65.0s' stood on
  // screen the whole time, and the only sign of progress was a bar six
  // tenths of a millimetre high.
  const [left, setLeft] = useState(duration)

  // Two paints, not one: a fill that is mounted at full width has nothing to
  // animate from, and the bar would be finished before it was ever drawn.
  useEffect(() => {
    setRun(false)
    const frame = requestAnimationFrame(() => requestAnimationFrame(() => setRun(true)))
    return () => cancelAnimationFrame(frame)
  }, [token])

  useEffect(() => {
    setLeft(duration)

    const ends = Date.now() + duration
    // Four times a second: the tenths should run, not jump.
    const tick = setInterval(() => setLeft(Math.max(0, ends - Date.now())), 250)

    return () => clearInterval(tick)
  }, [token, duration])

  return (
    <div className="mech-hud-bar">
      {/* Without the running struts: the bar falls via transform, and
          transform scales its pattern too - at 10 % fill the struts would be
          squeezed tenfold. It shows the progress itself anyway, the struts
          are for bars without a known duration. */}
      <div className="te-progress">
        <div className="te-progress__head">
          <span className="te-row-title">{label}</span>
          <span className="te-progress__time">{(left / 1000).toFixed(1)}s</span>
        </div>
        {/* The bar runs via transform, not via the width: a width animation
            makes the browser recompute and repaint every frame, and CEF
            shares the graphics card with the running game (ch. 06). */}
        <div className="te-progress__track">
          <div
            className="te-progress__fill mech-fill--timed"
            style={{
              transform: `scaleX(${run ? 1 : 0})`,
              transitionDuration: `${run ? duration : 0}ms`,
            }}
          />
        </div>

        {/* Only where Lua allows it. Showing a cancel key that does nothing
            would be worse than none. */}
        {cancel && (
          <div className="te-guide__keys" style={{ marginTop: 0 }}>
            <Key>{t('hud.key_cancel')}</Key>
            <span>{t('hud.cancel')}</span>
          </div>
        )}
      </div>
    </div>
  )
}

export default function WorkHud() {
  const [hud, setHud] = useState(EMPTY)
  const [progress, setProgress] = useState(null)
  const token = useRef(0)

  useNuiEvent('hud', (data) => setHud(data.hud ?? EMPTY))
  useNuiEvent('hud:progress', (data) => {
    if (!data.progress) return setProgress(null)

    token.current += 1
    setProgress({ ...data.progress, token: token.current })
  })

  useEffect(() => {
    if (!isEnvBrowser() || !window.location.search.includes('hud')) return

    setHud({
      task: { label: 'Brakes stage 2', order: 1042, plate: 'TE 12 345' },
      hint: 'Push the tool cart to the vehicle',
      cancel: true,
      key: { key: 'X', label: 'Park the tool cart' },
    })
    setProgress({ label: 'Fetching the part …', duration: 20000, token: 1 })
  }, [])

  const { task, hint, cancel, key } = hud
  const showCard = Boolean(task || hint)

  return (
    <>
      {/* The system's hint card (TE UI components, "The hint card"). The
          green edge is the only accent it has - and the reason no second one
          is added here. */}
      {showCard && (
        <aside className="te-guide">
          <span className="te-guide__edge" aria-hidden="true" />

          {task && (task.order || task.plate) && (
            <div className="te-guide__head">
              {task.order && (
                <span className="te-guide__tag">{t('hud.order', { id: task.order })}</span>
              )}
              {task.plate && <span className="te-plate">{task.plate}</span>}
            </div>
          )}

          {task && <div className="te-guide__task">{task.label}</div>}

          {hint && <div className="te-guide__text">{hint}</div>}

          {cancel && (
            <div className="te-guide__keys">
              <Key>{t('hud.key_cancel')}</Key>
              <span>{t('hud.cancel')}</span>
            </div>
          )}
        </aside>
      )}

      {key && (
        <div className="te-hint mech-hud-key">
          <Key>{key.key}</Key>
          <span>{key.label}</span>
        </div>
      )}

      {progress && (
        <Bar
          label={progress.label}
          duration={progress.duration}
          token={progress.token}
          cancel={progress.cancel}
        />
      )}
    </>
  )
}
