import { useEffect, useRef, useState } from 'react'
import { fetchNui, useNuiEvent } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'

// View and vehicle controls. They sit in the same column as the services,
// not as a floating bar far away from everything else that is clicked.

const VIEWS = ['front', 'left', 'right', 'rear']

// GTA's door indices: 0 front left, 1 front right, 4 bonnet, 5 trunk.
const DOORS = [
  { index: 0, key: 'door_left' },
  { index: 1, key: 'door_right' },
  { index: 4, key: 'hood' },
  { index: 5, key: 'trunk' },
]

export default function StageControls() {
  const [view, setView] = useState(null)
  const [interior, setInterior] = useState(false)
  const [open, setOpen] = useState({})
  const [honking, setHonking] = useState(false)

  // The interior is also reached by zooming in, not only via the button -
  // otherwise it would show the opposite of what is visible.
  useNuiEvent('orbit', (data) => {
    setInterior(data.interior === true)
    if (data.interior) setView('interior')
    else if (view === 'interior') setView(null)
  })

  // The horn sounds as long as the button is held.
  //
  // Before, Lua ran a fixed duration of 1.2 s and the button was locked that
  // long - a short tone, however long you pressed.
  //
  // 'onPointerUp' alone is not enough: whoever moves off the button with it
  // pressed or loses the window gets no up any more, and the horn would keep
  // going. So 'leave' and 'cancel' end it too. As the last net, Lua stops by
  // itself after ten seconds.
  // Kept twice: 'honking' draws the button, 'honkingRef' decides.
  //
  // The keyboard handlers below hang on 'window' and are registered once. If
  // they asked 'honking', they would forever see the value from the first
  // pass - a ref always reads the current state.
  const honkingRef = useRef(false)

  async function hornDown(event) {
    // CAPTURE the pointer.
    //
    // Without it the button was only a short tap: 'setHonking' redraws the
    // button (class 'is-active'), it shifts by a hair, the pointer counts as
    // outside - and 'onPointerLeave' ended the horn the same moment it
    // started.
    //
    // With 'setPointerCapture' all following events go to this button,
    // wherever the pointer moves. 'leave' cannot interfere any more, and the
    // 'up' surely lands here.
    if (honkingRef.current) return
    honkingRef.current = true

    // For the key there is no pointer event - then capturing is skipped.
    try {
      event?.currentTarget?.setPointerCapture?.(event.pointerId)
    } catch {
      // Older interface without pointer capture: then 'onPointerCancel' still
      // applies, and at the latest the emergency brake in Lua.
    }

    setHonking(true)
    await fetchNui('vehicleHorn', { on: true })
  }

  async function hornUp() {
    if (!honkingRef.current) return
    honkingRef.current = false
    setHonking(false)
    await fetchNui('vehicleHorn', { on: false })
  }

  // Holding E honks, just like the button.
  //
  // The game controls do not help here: the mechanic does not sit in the
  // vehicle, and 'INPUT_VEH_HORN' only works from the driver's seat. While
  // the menu is open, though, the interface has the keyboard - so the key is
  // taken here and the same two messages as the button are sent.
  //
  // 'event.repeat' has to go: a held key fires 'keydown' at the repeat rate,
  // and each of them would restart the horn - exactly the choppy result we
  // want to get rid of.
  useEffect(() => {
    function isE(event) {
      if (event.key !== 'e' && event.key !== 'E') return false

      const target = event.target
      if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA')) return false

      return true
    }

    function runter(event) {
      if (!isE(event) || event.repeat) return
      event.preventDefault()
      hornDown()
    }

    function hoch(event) {
      if (!isE(event)) return
      hornUp()
    }

    // Also release when the window is left: otherwise the key stays pressed
    // while the player is elsewhere.
    window.addEventListener('keydown', runter)
    window.addEventListener('keyup', hoch)
    window.addEventListener('blur', hornUp)

    return () => {
      window.removeEventListener('keydown', runter)
      window.removeEventListener('keyup', hoch)
      window.removeEventListener('blur', hornUp)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  async function focus(next) {
    setView(next)
    const response = await fetchNui('orbitFocus', { view: next })
    setInterior(response?.interior === true)
  }

  async function toggleInterior() {
    const next = !interior
    setInterior(next)
    setView(next ? 'interior' : null)
    await fetchNui('orbitInterior', { on: next })
  }

  async function door(entry) {
    const response = await fetchNui('vehicleDoor', { index: entry.index })
    if (!response?.ok) return

    setOpen((current) => ({ ...current, [entry.index]: response.open }))
  }

  return (
    <div className="mech-stagectl">
      <div className="te-segment mech-opts">
        {VIEWS.map((entry) => (
          <button
            key={entry}
            className={view === entry ? 'is-active' : ''}
            onClick={() => focus(entry)}
          >
            <span>{t(`catalog.view_${entry}`)}</span>
          </button>
        ))}

        <button
          className={interior ? 'is-active' : ''}
          onClick={toggleInterior}
        >
          <span>{t('catalog.view_interior')}</span>
        </button>
      </div>

      <div className="te-segment mech-opts">
        <button
          className={honking ? 'is-active' : ''}
          onPointerDown={hornDown}
          onPointerUp={hornUp}
          onPointerCancel={hornUp}
        >
          <span>{t('catalog.action_horn')}</span>
        </button>

        {DOORS.map((entry) => (
          <button
            key={entry.index}
            className={open[entry.index] ? 'is-active' : ''}
            onClick={() => door(entry)}
          >
            <span>{t(`catalog.action_${entry.key}`)}</span>
          </button>
        ))}
      </div>
    </div>
  )
}
