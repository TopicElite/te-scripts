import { useEffect, useMemo, useRef } from 'react'
import Frame from '../Frame'
import { Ic } from '../icons'
import { num, pct } from '../format'
import { addSink } from '../drive'
import { useHud } from '../../store/hud'
import { useG } from '../../store/layout'
import { isDisabled } from '../disabled'
import { t } from '../../i18n'

/**
 * The speedometer in three styles (digital, round, bar) for all vehicle types.
 *
 * Two data paths:
 *  - `veh` and `mech` from the state change rarely and render normally.
 *  - Speed, rpm, gear and altitude come ~15 times per second and are written
 *    by drive.js straight into the elements below (refs). No setState, no
 *    rerender.
 */

const SEGS = 26
const SEG_RED = 22
const ARC = 0.75 // the arc of the round speedometer covers 270 degrees
const R_SPEED = 102
const R_RPM = 80
const C_SPEED = 2 * Math.PI * R_SPEED
const C_RPM = 2 * Math.PI * R_RPM

const PART_ICON = {
  brakes: 'brake', brake: 'brake', oil: 'oil', engine: 'engine', tires: 'tire', tyres: 'tire',
  tire: 'tire', battery: 'battery', spark: 'bolt', sparkplugs: 'bolt',
}

function Lamp({ icon, tone }) {
  return (
    <span className={tone ? 'is-' + tone : undefined}>
      <Ic n={icon} />
    </span>
  )
}

/** Indicator lamps. A dark symbol means "off", not "does not exist"; what the
 *  vehicle does not have is not shown at all. */
function Indicators({ veh, motor }) {
  const road = veh.type === 'car' || veh.type === 'bike'
  return (
    <div className="hud-inds">
      {road && <Lamp icon="left" tone={veh.indL ? 'on' : null} />}
      {veh.belt !== undefined && veh.belt !== null && !isDisabled('belt') && <Lamp icon="belt" tone={veh.belt ? 'on' : 'warn'} />}
      {motor && <Lamp icon="cruise" tone={veh.cruise ? 'on' : null} />}
      {motor && <Lamp icon="light" tone={veh.lights === 2 ? 'high' : veh.lights === 1 ? 'on' : null} />}
      {motor && <Lamp icon="engine" tone={veh.engineDamaged ? 'crit' : veh.engineOn ? 'on' : null} />}
      <Lamp icon="lock" tone={veh.locked ? 'on' : null} />
      {road && <Lamp icon="right" tone={veh.indR ? 'on' : null} />}
    </div>
  )
}

function inspectionText(insp) {
  if (insp.state === 'soon') return t('hud.inspection.days', { days: insp.days || 0 })
  if (insp.state === 'expired') return t('hud.inspection.expired')
  return t('hud.inspection.missing')
}

function WearLamps({ mech }) {
  const wear = Array.isArray(mech.wear) ? mech.wear.slice(0, 4) : []
  const insp = isDisabled('inspection') ? null : mech.inspection
  if (!wear.length && !insp) return null
  return (
    <span className="hud-lamps">
      {wear.map((w) => (
        <span key={w.part} className={'hud-lamp is-' + (w.state === 'crit' ? 'crit' : 'warn')}>
          <Ic n={PART_ICON[w.part] || 'wrench'} />
          {pct(w.percent)}
        </span>
      ))}
      {insp && (
        <span className={'hud-lamp is-' + (insp.state === 'soon' ? 'warn' : 'crit')}>
          <Ic n="tuv" />
          {inspectionText(insp)}
        </span>
      )}
    </span>
  )
}

function Gauge({ icon, value, className }) {
  return (
    <div className={'hud-fuel' + (className ? ' ' + className : '')}>
      <Ic n={icon} />
      <span className="hud-fuel__tr">
        <span style={{ transform: 'scaleX(' + pct(value) / 100 + ')' }} />
      </span>
    </div>
  )
}

function Modes({ mech }) {
  const tags = []
  if (mech.antilag !== undefined && mech.antilag !== null) tags.push(['ANTILAG', !!mech.antilag])
  if (mech.drift) tags.push(['DRIFT', true])
  if (mech.neon !== undefined && mech.neon !== null) tags.push(['NEON', !!mech.neon])
  if (!tags.length) return null
  return (
    <span className="hud-modes">
      {tags.map(([label, on]) => (
        <span key={label} className={'hud-mode' + (on ? ' is-on' : '')}>
          {label}
        </span>
      ))}
    </span>
  )
}

function tickStep(max) {
  if (max <= 90) return 5
  if (max <= 340) return 10
  return 20
}

function Dial({ max, sharp, refs }) {
  // The scale depends only on the upper limit and is not built per frame.
  const ticks = useMemo(() => {
    const out = []
    const step = tickStep(max)
    // With round upper limits like 300 the numbers stand every 50, so the
    // scale ends on its final value (0, 50 ... 300) and not at 280.
    const fifties = step === 10 && max % 50 === 0
    for (let i = 0, n = 0; i <= max + 0.001; i += step, n++) {
      const a = ((135 + (i / max) * 270) * Math.PI) / 180
      const major = fifties ? i % 50 === 0 : n % 2 === 0
      const cx = Math.cos(a)
      const sy = Math.sin(a)
      const r1 = major ? 86 : 91
      out.push(
        <line key={'l' + i} className={major ? 'is-major' : undefined}
          x1={(110 + cx * 96).toFixed(1)} y1={(110 + sy * 96).toFixed(1)}
          x2={(110 + cx * r1).toFixed(1)} y2={(110 + sy * r1).toFixed(1)} />,
      )
      if (fifties ? i % 50 === 0 : n % 4 === 0) {
        out.push(
          <text key={'t' + i} x={(110 + cx * 72).toFixed(1)} y={(110 + sy * 72).toFixed(1)}>
            {i}
          </text>,
        )
      }
    }
    return out
  }, [max])

  return (
    <svg viewBox="0 0 220 220">
      <circle className="hud-dial__disc" cx="110" cy="110" r="108" />
      <g transform="rotate(135 110 110)" strokeLinecap={sharp ? 'butt' : 'round'}>
        <circle className="hud-dial__track" cx="110" cy="110" r={R_SPEED} strokeWidth="5" strokeDasharray={C_SPEED * ARC + ' ' + C_SPEED} />
        <circle ref={refs.sarc} className="hud-dial__speed" cx="110" cy="110" r={R_SPEED} strokeWidth="5" strokeDasharray={'0 ' + C_SPEED} />
        {refs.hasRpm && (
          <>
            <circle className="hud-dial__track" cx="110" cy="110" r={R_RPM} strokeWidth="3" strokeDasharray={C_RPM * ARC + ' ' + C_RPM} />
            <circle className="hud-dial__red" cx="110" cy="110" r={R_RPM} strokeWidth="3" strokeLinecap="butt"
              strokeDasharray={C_RPM * ARC * 0.14 + ' ' + C_RPM} strokeDashoffset={-C_RPM * ARC * 0.86} />
            <circle ref={refs.rarc} className="hud-dial__rpm" cx="110" cy="110" r={R_RPM} strokeWidth="3" strokeDasharray={'0 ' + C_RPM} />
          </>
        )}
      </g>
      {ticks}
    </svg>
  )
}

export default function Speedo({ def }) {
  const veh = useHud('veh')
  const mechRaw = useHud('mech')
  const style = useG('speedo')
  const shape = useG('shape')
  const unitPref = useG('unit')
  const mOdo = useG('mOdo')
  const mWear = useG('mWear')
  const mNos = useG('mNos')
  const mMode = useG('mMode')
  const spPass = useG('spPass')

  const speedRef = useRef(null)
  const gearRef = useRef(null)
  const rpmRef = useRef(null)
  const segsRef = useRef(null)
  const sarcRef = useRef(null)
  const rarcRef = useRef(null)
  const altRef = useRef(null)

  const type = veh ? veh.type : null
  // Passengers see the full speedometer only if they have switched it on.
  const full = !!(veh && (veh.driver !== false || spPass !== false))
  const max = veh && veh.maxSpeed > 0 ? veh.maxSpeed : 300

  // Write path of the fast values. Each spot remembers what was last in the
  // DOM and writes only on a visible change.
  useEffect(() => {
    if (!full) return undefined
    const lastSeen = { s: -1, g: undefined, rpm: -1, seg: -1, sarc: -1, rarc: -1, alt: null }

    return addSink((cur, gear) => {
      const s = Math.max(0, Math.round(cur.s))
      if (s !== lastSeen.s) {
        lastSeen.s = s
        if (speedRef.current) speedRef.current.textContent = s
      }

      if (gearRef.current && gear !== lastSeen.g) {
        lastSeen.g = gear
        gearRef.current.textContent = gear === 0 ? 'R' : gear == null ? 'N' : gear
      }

      const r = Math.max(0, Math.min(1, cur.r))
      if (rpmRef.current) {
        const q = Math.round(r * 200) / 200
        if (q !== lastSeen.rpm) {
          lastSeen.rpm = q
          rpmRef.current.style.transform = 'scaleX(' + q + ')'
        }
      }
      if (segsRef.current) {
        const on = Math.round(r * SEGS)
        if (on !== lastSeen.seg) {
          // Only touch the segments that actually flip.
          const kids = segsRef.current.children
          const prev = Math.max(0, lastSeen.seg)
          for (let i = Math.min(on, prev); i < Math.max(on, prev) && i < kids.length; i++) {
            kids[i].classList.toggle('is-on', i < on)
          }
          lastSeen.seg = on
        }
      }
      if (sarcRef.current) {
        const q = Math.round(Math.min(1, cur.s / max) * 300) / 300
        if (q !== lastSeen.sarc) {
          lastSeen.sarc = q
          sarcRef.current.setAttribute('stroke-dasharray', C_SPEED * ARC * q + ' ' + C_SPEED)
        }
      }
      if (rarcRef.current) {
        const q = Math.round(r * 200) / 200
        if (q !== lastSeen.rarc) {
          lastSeen.rarc = q
          rarcRef.current.setAttribute('stroke-dasharray', C_RPM * ARC * q + ' ' + C_RPM)
        }
      }
      if (altRef.current) {
        const a = Math.round(cur.alt / 10) * 10
        if (a !== lastSeen.alt) {
          lastSeen.alt = a
          altRef.current.textContent = num(a) + ' ft'
        }
      }
    })
  }, [full, style, type, max])

  if (!veh) return null

  const road = type === 'car' || type === 'bike'
  const air = type === 'plane' || type === 'heli'
  const motor = type !== 'bicycle'
  const unit = air || type === 'boat' ? 'kn' : unitPref === 'mph' ? 'mph' : 'km/h'
  const mech = road && mechRaw ? mechRaw : null

  const inds = <Indicators veh={veh} motor={motor} />

  // Passengers without "Show as passenger too": only what applies to them -
  // belt and lock.
  if (!full) {
    return (
      <Frame def={def}>
        <div className="hud-panel hud-sp hud-sp--mini">{inds}</div>
      </Frame>
    )
  }

  const gear = road ? <span className="hud-gear" ref={gearRef} /> : null
  const lamps = mech && mWear ? <WearLamps mech={mech} /> : null
  const alt = air ? <span className="hud-num" ref={altRef} /> : null
  const fuel = motor ? <Gauge icon="fuel" value={veh.fuel} /> : null
  const nos = mech && mNos && typeof mech.nos === 'number' ? <Gauge icon="nitro" value={mech.nos} className="hud-fuel--nos" /> : null
  const odo = mech && mOdo && mech.plate ? (
    <span className="hud-odo">
      <span className="hud-num">{mech.plate}</span>
      {typeof mech.km === 'number' && <span className="hud-num hud-muted">{num(mech.km, 1)} km</span>}
    </span>
  ) : null
  const modes = mech && mMode ? <Modes mech={mech} /> : null

  const row1 = (
    <div className="hud-sp__extra">
      {inds}
      {lamps}
      {alt}
    </div>
  )
  const bars = fuel || nos ? (
    <div className="hud-bars">
      {fuel}
      {nos}
    </div>
  ) : null
  const row2 = odo || modes ? (
    <div className="hud-sp__extra">
      {odo || <span />}
      {modes}
    </div>
  ) : null

  if (style === 'round') {
    return (
      <Frame def={def}>
        <div className="hud-sp hud-sp--round">
          <div className="hud-dial">
            <Dial max={max} sharp={shape === 'sharp'} refs={{ sarc: sarcRef, rarc: rarcRef, hasRpm: motor }} />
            <div className="hud-dial__mid">
              <span className="hud-sp__big hud-num" ref={speedRef} />
              <span className="hud-sp__unit">{unit}</span>
              {gear}
            </div>
            {bars}
          </div>
          <div className="hud-panel hud-sp__foot">
            {row1}
            {row2}
          </div>
        </div>
      </Frame>
    )
  }

  if (style === 'bar') {
    return (
      <Frame def={def}>
        <div className="hud-panel hud-sp hud-sp--bar">
          <div className="hud-sp__row">
            <span className="hud-sp__big hud-num" ref={speedRef} />
            <span className="hud-sp__unit">{unit}</span>
            {motor ? (
              <span className="hud-sp__tr">
                <span ref={rpmRef} />
              </span>
            ) : (
              <span className="hud-flex" />
            )}
            {gear}
          </div>
          {row1}
          {bars}
          {row2}
        </div>
      </Frame>
    )
  }

  return (
    <Frame def={def}>
      <div className="hud-panel hud-sp hud-sp--digital">
        <div className="hud-sp__row">
          <span className="hud-sp__big hud-num" ref={speedRef} />
          <span className="hud-sp__unit">{unit}</span>
          <span className="hud-flex" />
          {gear}
        </div>
        {motor && (
          <div className="hud-segs" ref={segsRef}>
            {SEG_LIST}
          </div>
        )}
        {row1}
        {bars}
        {row2}
      </div>
    </Frame>
  )
}

const SEG_LIST = Array.from({ length: SEGS }, (_, i) => <span key={i} className={i >= SEG_RED ? 'is-red' : undefined} />)
