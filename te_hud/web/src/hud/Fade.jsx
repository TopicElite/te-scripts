import { useEffect, useState } from 'react'
import { useHud, useHudSel } from '../store/hud'

// As long as the transition in hud.css (.hud-fade).
const OUT_MS = 450

/**
 * Fade with the logo of the settings (FadeLogo) while a script darkens the screen (client/modules/fade.lua).
 * The area is always in the tree (else no soft fade in and out), the image only while it is seen - a hidden
 * GIF would keep running.
 */
export default function Fade() {
  const on = useHud('fade')
  const logo = useHudSel('config', (c) => c.fadeLogo) || ''
  const [mounted, setMounted] = useState(on)

  useEffect(() => {
    if (on) {
      setMounted(true)
      return undefined
    }
    const t = setTimeout(() => setMounted(false), OUT_MS)
    return () => clearTimeout(t)
  }, [on])

  return (
    <div className={'hud-fade' + (on ? ' is-on' : '')} aria-hidden="true">
      {mounted && logo && <img className="hud-fade__logo" src={logo} alt="" />}
    </div>
  )
}
