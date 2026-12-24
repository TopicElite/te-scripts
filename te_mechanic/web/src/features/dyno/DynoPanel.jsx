import { useEffect, useRef, useState } from 'react'
import { isEnvBrowser, useNuiEvent } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'

// The dyno.
//
// The display has NO focus: it lies above the picture while the mechanic is
// on the throttle. So there is no close button here either - it comes and
// goes with the measurement, see client/stations/dyno.lua.
//
// Three states, all driven from Lua:
//   dynoStart  { duration }  - measurement running, time axis fills
//   dynoResult { result }     - measurement done, curve stands
//   dynoClose  {}             - cancelled, nothing to show

// How long the result stays before it clears itself. Long enough to read the
// curve and take a screenshot, short enough that it does not hang on screen
// for the rest of the shift.
const RESULT_HOLD_MS = 20000

const VIEW_W = 600
const VIEW_H = 200

/** The curve as a polyline. Maps the samples onto the drawing area.
 *
 *  The axis is fixed from 0 to 1 and NOT normalised to the highest sample:
 *  GTA already delivers the RPM as a share of the limiter. Normalised to the
 *  peak, a run that only reached half the RPM would look exactly like one up
 *  to the limiter - and that is the difference the dyno is about. */
function curvePath(curve) {
    if (!curve || curve.length < 2) return null

    const step = VIEW_W / (curve.length - 1)

    return curve
        .map((point, index) => {
            const share = Math.min(1, Math.max(0, point.rpm ?? 0))
            const x = index * step
            const y = VIEW_H - share * VIEW_H
            return `${index === 0 ? 'M' : 'L'}${x.toFixed(1)},${y.toFixed(1)}`
        })
        .join(' ')
}

function Sweep({ duration }) {
    const [run, setRun] = useState(false)

    // Two frames, not one: a bar mounted at full width has nothing to
    // animate. Same pattern as in the work HUD.
    useEffect(() => {
        setRun(false)
        const frame = requestAnimationFrame(() => requestAnimationFrame(() => setRun(true)))
        return () => cancelAnimationFrame(frame)
    }, [duration])

    return (
        <div className="te-progress">
            <div className="te-progress__track">
                <div
                    className="te-progress__fill mech-fill--timed"
                    style={{
                        transform: `scaleX(${run ? 1 : 0})`,
                        transitionDuration: `${run ? duration : 0}ms`,
                    }}
                />
            </div>
        </div>
    )
}

export default function DynoPanel() {
    const [state, setState] = useState(null)
    const timer = useRef(null)

    function clearTimer() {
        if (timer.current) {
            clearTimeout(timer.current)
            timer.current = null
        }
    }

    useNuiEvent('dynoStart', (data) => {
        clearTimer()
        setState({ phase: 'running', duration: data.duration ?? 30000 })
    })

    useNuiEvent('dynoResult', (data) => {
        clearTimer()

        if (!data.result) return setState(null)

        setState({ phase: 'result', result: data.result })

        // Without focus nobody can click, so it clears itself.
        timer.current = setTimeout(() => {
            timer.current = null
            setState(null)
        }, RESULT_HOLD_MS)
    })

    useNuiEvent('dynoClose', () => {
        clearTimer()
        setState(null)
    })

    useEffect(() => clearTimer, [])

    useEffect(() => {
        if (!isEnvBrowser() || !window.location.search.includes('dyno')) return

        // Like the real run: ramp over three quarters, then at the limiter.
        const curve = []
        for (let i = 0; i < 60; i += 1) {
            const share = Math.min(1, i / 59 / 0.75)
            curve.push({ rpm: 0.2 + 0.8 * share + (Math.random() - 0.5) * 0.02 })
        }

        setState({ phase: 'result', result: { power: 642, torque: 500, rpm: 7840, curve } })
    }, [])

    if (!state) return null

    if (state.phase === 'running') {
        return (
            <div className="mech-dyno">
                <div className="mech-dyno__head">
                    <span className="te-label">{t('dyno.title')}</span>
                    <span className="te-row" style={{ gap: 'var(--te-s2)' }}>
                        <span className="te-dot te-dot--alert" />
                        <span className="te-meta">{t('dyno.running')}</span>
                    </span>
                </div>

                <p className="te-text">{t('dyno.hint')}</p>

                <Sweep duration={state.duration} />
            </div>
        )
    }

    const { power, torque, rpm, curve } = state.result
    const rpmPath = curvePath(curve)

    return (
        <div className="mech-dyno">
            <div className="mech-dyno__head">
                <span className="te-label">{t('dyno.title')}</span>
                <span className="te-status"><span className="te-status__dot" />{t('dyno.done')}</span>
            </div>

            {/* Three values side by side without each getting its own frame
                (ch. 10). The power leads, it is the reason to go on the
                dyno. */}
            <div className="mech-dyno__stats">
                <div className="te-stat">
                    <div className="te-stat__key"><span className="te-label">{t('dyno.power')}</span></div>
                    <div className="te-stat__value">{power}</div>
                </div>
                <div className="te-stat">
                    <div className="te-stat__key"><span className="te-label">{t('dyno.torque')}</span></div>
                    <div className="te-stat__value">{torque}</div>
                </div>
                <div className="te-stat">
                    <div className="te-stat__key"><span className="te-label">{t('dyno.rpm_unit')}</span></div>
                    <div className="te-stat__value">{rpm ?? 0}</div>
                </div>
            </div>

            {rpmPath ? (
                <div className="te-chart mech-dyno__chart">
                    <div className="te-chart__head">
                        <span className="te-label">{t('dyno.rpm')} %</span>
                        <span className="te-chart__badge">
                            <Icon name="trend" />
                            {Math.round((curve[curve.length - 1]?.rpm ?? 0) * 100)} %
                        </span>
                    </div>

                    <div className="te-chart__plot">
                        {/* Axes and values are required: a curve without
                            readable values is decoration (ch. 05). The
                            vertical axis is the share of the limiter. */}
                        <svg viewBox={`-34 -6 ${VIEW_W + 44} ${VIEW_H + 12}`} preserveAspectRatio="none">
                            <defs>
                                <linearGradient id="te-chart-gradient" x1="0" y1="0" x2="0" y2="1">
                                    {/* Neutral, not green: green is
                                        explicitly not allowed for charts in
                                        the system. The curve carries itself
                                        by its shape, not by colour. */}
                                    <stop offset="0%" stopColor="var(--te-chalk-100)" stopOpacity="0.22" />
                                    <stop offset="100%" stopColor="var(--te-chalk-100)" stopOpacity="0" />
                                </linearGradient>
                            </defs>

                            {[0, 0.25, 0.5, 0.75, 1].map((at) => (
                                <g key={at}>
                                    <line
                                        className="te-chart-grid"
                                        x1="0" x2={VIEW_W}
                                        y1={VIEW_H * at} y2={VIEW_H * at}
                                    />
                                    <text className="te-chart-axis" x="-8" y={VIEW_H * at + 4} textAnchor="end">
                                        {Math.round((1 - at) * 100)}
                                    </text>
                                </g>
                            ))}

                            <path className="te-chart-area" d={`${rpmPath} L${VIEW_W},${VIEW_H} L0,${VIEW_H} Z`} />
                            <path className="te-chart-line" d={rpmPath} />
                        </svg>
                    </div>
                </div>
            ) : (
                <p className="te-meta">{t('dyno.no_curve')}</p>
            )}
        </div>
    )
}
