/*
 * Signal matching: the game at the alarm system and the wall safe.
 *
 * Two waves run on the screen: the signal of the system and your own. With the
 * knobs your own wave is adjusted until it covers the other one. If the
 * coverage holds long enough, the signal is taken over. The game can only be
 * lost on the clock.
 *
 * Setup: rounds (signals one after another), knobs (2 or 3 knobs), need
 * (required coverage in percent), hold (ms it has to hold), drift (how fast the
 * signal of the system wanders, 0 = not at all), seconds.
 * Score: 100 per signal, 10 per second left.
 *
 * The score is only a claim: the server of the calling script checks it
 * (minimum duration, place, highest score), see NUI-CONTRACT.md, 6a.
 */
import { make, calm } from './session'
import { t } from '../i18n'


var TWO_PI = Math.PI * 2
var SAMPLES = 64

// Knobs in the order in which they are added. With two knobs the phase is
// right on its own. Labels are getters so they follow the language.
var KNOBS = [
    { key: 'freq',  get label() { return t('games.signal.freq') },  low: 1.2, high: 4.2, wraps: false },
    { key: 'amp',   get label() { return t('games.signal.amp') },   low: 0.3, high: 1.0, wraps: false },
    { key: 'phase', get label() { return t('games.signal.phase') }, low: 0,   high: TWO_PI, wraps: true }
]

var NUDGE = 0.004     // one key press
var CREEP = 0.07      // share of the knob travel per second while the key has just been held
var SWEEP = 0.5       // ... and after one second

export default function signal(game) {

    var rounds = Math.round(game.num('rounds', 1, 1, 5))
    var knobCount = Math.round(game.num('knobs', 2, 2, 3))
    var need = game.num('need', 86, 60, 97) / 100
    var holdMs = game.num('hold', 700, 200, 3000)
    var drift = knobCount >= 3 ? game.num('drift', 0, 0, 1) : 0

    var done = 0
    var active = 0
    var push = 0          // -1, 0, 1: direction of the held key
    var pushedFor = 0
    var held = 0
    var locked = false
    var dragging = -1

    var target = {}
    var mine = []         // position per knob, 0 to 1

    game.wide()

    var scope = make('div', 'bg-scope', game.stage)
    var canvas = make('canvas', null, scope)
    var pen = canvas.getContext('2d')

    function meter(label) {
        var row = make('div', 'bg-meter', game.stage)
        make('span', 'te-label', row, label)

        var bar = make('div', 'bg-bar', row)
        var entry = { fill: make('i', null, bar), bar: bar, value: make('span', 'te-num', row, '') }

        return entry
    }

    var cover = meter(t('games.signal.coverage'))
    make('b', null, cover.bar).style.left = (need * 100) + '%'

    var hold = meter(t('games.signal.hold'))

    var knobBox = make('div', 'bg-knobs', game.stage)
    var knobs = []

    function buildKnob(index) {
        var row = make('div', 'bg-knob', knobBox)
        make('span', 'te-label', row, KNOBS[index].label)

        var slide = make('div', 'bg-slide', row)
        var grip = make('i', null, slide)

        function fromPointer(event) {
            var box = slide.getBoundingClientRect()
            mine[index] = Math.max(0, Math.min(1, (event.clientX - box.left) / box.width))
        }

        row.addEventListener('mousedown', function (event) {
            event.preventDefault()
            pick(index)
        })

        slide.addEventListener('mousedown', function (event) {
            event.preventDefault()
            if (locked) return

            pick(index)
            dragging = index
            fromPointer(event)
        })

        return { row: row, grip: grip, fromPointer: fromPointer }
    }

    function pick(index) {
        active = index
        for (var i = 0; i < knobs.length; i++) knobs[i].row.classList.toggle('is-active', i === index)
    }

    for (var k = 0; k < knobCount; k++) knobs.push(buildKnob(k))

    game.listen(window, 'mousemove', function (event) {
        if (dragging >= 0 && !locked) knobs[dragging].fromPointer(event)
    })
    game.listen(window, 'mouseup', function () { dragging = -1 })

    function valueOf(index, position) {
        return KNOBS[index].low + position * (KNOBS[index].high - KNOBS[index].low)
    }

    /** A new signal of the system and an own wave that is visibly off. */
    function deal() {
        target = {}

        for (var i = 0; i < KNOBS.length; i++) {
            var at = 0.12 + Math.random() * 0.76

            target[KNOBS[i].key] = valueOf(i, at)

            if (i < knobCount) {
                var off = (0.25 + Math.random() * 0.2) * (Math.random() < 0.5 ? -1 : 1)
                var start = at + off

                if (KNOBS[i].wraps) start = (start % 1 + 1) % 1
                else if (start < 0.03 || start > 0.97) start = at - off

                mine[i] = Math.max(0, Math.min(1, start))
            }
        }

        held = 0
        locked = false
        scope.classList.remove('is-locked')
        game.sub(t('games.signal.progress', { n: done + 1, total: rounds }))
    }

    function own(key) {
        for (var i = 0; i < knobCount; i++) {
            if (KNOBS[i].key === key) return valueOf(i, mine[i])
        }

        return target[key]
    }

    function wave(amp, freq, phase, x) {
        return amp * Math.sin(TWO_PI * freq * x + phase)
    }

    /** How well the own wave covers the other one, 0 to 1. */
    function coverage(amp, freq, phase) {
        var gap = 0
        var size = 0

        for (var i = 0; i < SAMPLES; i++) {
            var x = i / SAMPLES
            var want = wave(target.amp, target.freq, target.phase, x)

            gap += Math.abs(want - wave(amp, freq, phase, x))
            size += Math.abs(want)
        }

        return Math.max(0, 1 - gap / Math.max(size, 0.0001))
    }

    var ink = { grid: '', want: '', own: '' }

    function fit() {
        var box = scope.getBoundingClientRect()
        var ratio = window.devicePixelRatio || 1

        canvas.width = Math.max(1, Math.round(box.width * ratio))
        canvas.height = Math.max(1, Math.round(box.height * ratio))

        var style = getComputedStyle(scope)
        ink.grid = style.getPropertyValue('--te-mesh-hard').trim() || 'rgba(240,241,239,.13)'
        ink.want = style.getPropertyValue('--te-fg-4').trim() || '#676a62'
        ink.own = style.getPropertyValue('--te-fg').trim() || '#f0f1ef'
    }

    function stroke(amp, freq, phase, colour, width) {
        var w = canvas.width
        var h = canvas.height
        var reach = h / 2 - 8 * (window.devicePixelRatio || 1)
        var steps = 160

        pen.beginPath()

        for (var i = 0; i <= steps; i++) {
            var x = i / steps
            var y = h / 2 - wave(amp, freq, phase, x) * reach

            if (i === 0) pen.moveTo(0, y)
            else pen.lineTo(x * w, y)
        }

        pen.strokeStyle = colour
        pen.lineWidth = width
        pen.stroke()
    }

    function paint(amp, freq, phase) {
        var w = canvas.width
        var h = canvas.height
        var ratio = window.devicePixelRatio || 1

        pen.clearRect(0, 0, w, h)

        pen.beginPath()
        for (var column = 1; column < 8; column++) {
            pen.moveTo(Math.round(w * column / 8) + 0.5, 0)
            pen.lineTo(Math.round(w * column / 8) + 0.5, h)
        }
        pen.moveTo(0, Math.round(h / 2) + 0.5)
        pen.lineTo(w, Math.round(h / 2) + 0.5)
        pen.strokeStyle = ink.grid
        pen.lineWidth = 1
        pen.stroke()

        stroke(target.amp, target.freq, target.phase, ink.want, 2 * ratio)
        stroke(amp, freq, phase, ink.own, 2 * ratio)
    }

    function next() {
        done++

        if (done >= rounds) return game.win(rounds * 100 + game.secondsLeft() * 10)

        deal()
    }

    fit()
    deal()
    pick(0)

    game.keys([
        [['↑', '↓'], t('games.signal.key_pick')],
        [['←', '→'], t('games.signal.key_adjust')]
    ])

    game.every(function (dt) {
        if (!locked) {
            if (drift > 0) target.phase = (target.phase + drift * dt) % TWO_PI

            if (push !== 0) {
                pushedFor += dt

                var rate = CREEP + (SWEEP - CREEP) * Math.min(1, pushedFor)
                var moved = mine[active] + push * rate * dt

                if (KNOBS[active].wraps) moved = (moved % 1 + 1) % 1
                mine[active] = Math.max(0, Math.min(1, moved))
            }
        }

        var amp = own('amp')
        var freq = own('freq')
        var phase = own('phase')
        var match = coverage(amp, freq, phase)

        if (!locked) {
            held = match >= need ? held + dt * 1000 : 0

            if (held >= holdMs) {
                locked = true
                push = 0
                scope.classList.add('is-locked')
                game.after(calm ? 200 : 420, next)
            }
        }

        paint(amp, freq, phase)

        cover.fill.style.transform = 'scaleX(' + match.toFixed(3) + ')'
        cover.value.textContent = Math.round(match * 100) + ' %'
        hold.fill.style.transform = 'scaleX(' + Math.min(1, held / holdMs).toFixed(3) + ')'

        for (var i = 0; i < knobs.length; i++) {
            knobs[i].grip.style.transform = 'translateX(' + (mine[i] * 100).toFixed(2) + '%)'
        }
    })

    function direction(event) {
        if (event.key === 'ArrowLeft' || event.key === 'a' || event.key === 'A') return -1
        if (event.key === 'ArrowRight' || event.key === 'd' || event.key === 'D') return 1

        return 0
    }

    return {
        keydown: function (event) {
            if (event.repeat || locked) return

            if (event.key === 'ArrowUp' || event.key === 'w' || event.key === 'W') {
                return pick((active - 1 + knobCount) % knobCount)
            }
            if (event.key === 'ArrowDown' || event.key === 's' || event.key === 'S') {
                return pick((active + 1) % knobCount)
            }

            var dir = direction(event)
            if (dir === 0) return

            // A single press is the fine step, holding the coarse one.
            var moved = mine[active] + dir * NUDGE
            if (KNOBS[active].wraps) moved = (moved % 1 + 1) % 1
            mine[active] = Math.max(0, Math.min(1, moved))

            push = dir
            pushedFor = 0
        },
        keyup: function (event) {
            if (direction(event) === push) push = 0
        },
        blur: function () {
            push = 0
            dragging = -1
        }
    }
}
