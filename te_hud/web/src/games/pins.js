/*
 * Pin lock: the game at the front door.
 *
 * Several pins sit side by side in the lock. The chosen pin is pushed up while
 * the key is held and judged on release:
 *
 *   released in the window   the pin is set
 *   released below           it falls back, nothing else happens
 *   released above           jammed: one lockpick is gone
 *   up to the stop           jammed as well, and a set pin drops again
 *
 * Once all pins are set, the lock is open. With every set pin the tension
 * rises, the remaining ones move a little faster.
 *
 * Setup: pins, window (height of the window in percent of the travel), speed
 * (percent of the travel per second), picks, seconds.
 * Score: 100 per pin, 50 per intact lockpick, 5 per second left.
 *
 * The score is only a claim: the server of the calling script checks it
 * (minimum duration, place, highest score), see NUI-CONTRACT.md, 6a.
 */
import { make } from './session'
import { t } from '../i18n'


var FALL = 420        // percent per second at which a pin falls back
var TENSION = 0.07    // speed surcharge per set pin

export default function pins(game) {

    var count = Math.round(game.num('pins', 4, 2, 7))
    var windowSize = game.num('window', 16, 5, 40)
    var speed = game.num('speed', 85, 30, 200)
    var picks = Math.round(game.num('picks', 3, 1, 6))

    var pins = []
    var picked = 0
    var held = false
    var blocked = false   // after a jam, only again after releasing
    var setCount = 0

    game.lives(picks)
    game.stage.setAttribute('data-te-mesh', '')

    var lock = make('div', 'bg-lock', game.stage)

    function build(index) {
        var node = make('div', 'bg-pin', lock)
        var slot = make('span', 'bg-pin__slot', node)
        var gate = make('span', 'bg-pin__gate', slot)
        var bolt = make('span', 'bg-pin__bolt', slot)

        make('span', 'bg-pin__foot', node)

        // The window is never at the very bottom and never at the stop: both
        // could be hit without looking.
        var centre = 30 + Math.random() * (88 - windowSize / 2 - 30)

        gate.style.bottom = (centre - windowSize / 2) + '%'
        gate.style.height = windowSize + '%'

        var pin = {
            node: node,
            bolt: bolt,
            low: centre - windowSize / 2,
            high: centre + windowSize / 2,
            rate: speed * (0.8 + Math.random() * 0.45),
            lift: 0,
            set: false,
            falling: false
        }

        node.addEventListener('mousedown', function (event) {
            event.preventDefault()
            if (pin.set) return

            choose(index)
            press()
        })

        return pin
    }

    function draw(pin) {
        pin.bolt.style.transform = 'translateY(' + (100 - pin.lift).toFixed(2) + '%)'
        pin.node.classList.toggle('is-inside', !pin.set && pin.lift >= pin.low && pin.lift <= pin.high)
    }

    function choose(index) {
        if (pins[index].set || index === picked) return

        // The previous pin falls back, and the new one is only held after a new
        // press: otherwise switching with the key held would lift right away.
        if (!pins[picked].set) pins[picked].falling = true
        held = false

        pins[picked].node.classList.remove('is-picked')
        picked = index
        pins[picked].node.classList.add('is-picked')
    }

    /** The next loose pin in direction dir, wrapping around the ends. */
    function step(dir) {
        for (var n = 1; n <= count; n++) {
            var index = ((picked + dir * n) % count + count) % count
            if (!pins[index].set) return choose(index)
        }
    }

    function report() {
        game.sub(t('games.pins.progress', { n: Math.min(setCount + 1, count), total: count }))
    }

    function jam(pin, full) {
        // At the stop the key is still pressed: it only goes on after
        // releasing. Whoever released too late has already released.
        blocked = full
        held = false
        pin.falling = true

        pin.node.classList.add('is-jammed')
        game.shake(lock)
        game.after(380, function () { pin.node.classList.remove('is-jammed') })

        // At the stop, one set pin also slips out again.
        if (full && setCount > 0) {
            var seated = []
            for (var i = 0; i < count; i++) if (pins[i].set) seated.push(pins[i])

            var loose = seated[Math.floor(Math.random() * seated.length)]
            loose.set = false
            loose.falling = true
            loose.node.classList.remove('is-set')
            setCount--
            report()
        }

        if (game.spend() <= 0) game.fail('lost', t('games.pins.lost'))
    }

    function seat(pin) {
        pin.set = true
        pin.lift = (pin.low + pin.high) / 2
        pin.node.classList.remove('is-picked')
        pin.node.classList.add('is-set')
        draw(pin)

        setCount++

        if (setCount >= count) {
            return game.win(count * 100 + game.left() * 50 + game.secondsLeft() * 5)
        }

        report()
        step(1)
    }

    function press() {
        if (blocked || pins[picked].set) return

        held = true
        pins[picked].falling = false
    }

    function release() {
        blocked = false
        if (!held) return

        held = false

        var pin = pins[picked]
        if (pin.set) return

        if (pin.lift > pin.high) return jam(pin, false)
        if (pin.lift >= pin.low) return seat(pin)

        pin.falling = true
    }

    for (var i = 0; i < count; i++) pins.push(build(i))

    pins[0].node.classList.add('is-picked')
    report()

    game.keys([
        [['A', 'D'], t('games.pins.key_pin')],
        [[t('games.key_space')], t('games.pins.key_hold')]
    ])

    // Releasing counts anywhere, not only over the pin.
    game.listen(window, 'mouseup', release)

    game.every(function (dt) {
        for (var i = 0; i < count; i++) {
            var pin = pins[i]

            if (pin.set) continue

            if (i === picked && held) {
                pin.lift += pin.rate * (1 + setCount * TENSION) * dt

                if (pin.lift >= 100) {
                    pin.lift = 100
                    draw(pin)
                    jam(pin, true)
                    continue
                }
            } else if (pin.falling || pin.lift > 0) {
                pin.lift = Math.max(0, pin.lift - FALL * dt)
                if (pin.lift === 0) pin.falling = false
            }

            draw(pin)
        }
    })

    function isLift(event) {
        return event.key === ' ' || event.code === 'Space' || event.key === 'w' || event.key === 'W'
            || event.key === 'ArrowUp'
    }

    return {
        keydown: function (event) {
            if (event.repeat) return

            if (event.key === 'a' || event.key === 'A' || event.key === 'ArrowLeft') return step(-1)
            if (event.key === 'd' || event.key === 'D' || event.key === 'ArrowRight') return step(1)
            if (isLift(event)) press()
        },
        keyup: function (event) {
            if (isLift(event)) release()
        },
        blur: function () {
            // Without keyup the pin would stay pressed up to the stop.
            if (!held) return

            held = false
            pins[picked].falling = true
        }
    }
}
