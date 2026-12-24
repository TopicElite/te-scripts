/*
 * Cutting the grille: the game at the ventilation shaft (te_humanelabs).
 *
 * Several grille bars sit in front of the shaft. The blade moves back and forth
 * on a rail; on every bar a weak spot is marked. Whoever presses the key while
 * the blade is over it cuts the bar. Missing it makes the metal screech: that
 * costs an attempt, and the weak spot moves somewhere else afterwards. With
 * every bar cut the blade runs faster.
 *
 * Setup: bars, spot (width of the weak spot in percent of the rail), speed
 * (percent of the rail per second), misses (missed cuts that are forgiven),
 * seconds.
 * Score: 100 per bar, 60 per attempt left, 5 per second left.
 *
 * Minimum duration for the server (te_humanelabs/server/core/games.lua): the
 * blade starts on the left, the weak spot lies at 22 percent at the earliest;
 * at top speed it needs part of that distance per bar to get there, plus the
 * result display.
 */
import { make } from './session'
import { t } from '../i18n'
import './cutter.css'

var SPEEDUP = 0.12   // speed surcharge per bar cut
var LOW = 22         // leftmost position of the weak spot, in percent
var HIGH = 92        // rightmost position (right edge of the spot)

export default function cutter(game) {
    var bars = Math.round(game.num('bars', 4, 2, 8))
    var spotSize = game.num('spot', 12, 5, 30)
    var speed = game.num('speed', 70, 25, 180)
    var misses = Math.round(game.num('misses', 2, 0, 5))

    var cut = 0
    var pos = 0          // position of the blade, 0 to 100
    var dir = 1
    var spotAt = 0       // left edge of the weak spot
    var locked = false   // shortly after a cut the key accepts nothing

    game.lives(misses + 1)
    game.stage.setAttribute('data-te-mesh', '')

    var grille = make('div', 'bg-cutter', game.stage)
    var rods = []
    for (var i = 0; i < bars; i++) rods.push(make('span', 'bg-cutter__rod', grille))

    var rail = make('div', 'bg-cutter__rail', game.stage)
    var spot = make('span', 'bg-cutter__spot', rail)
    var blade = make('span', 'bg-cutter__blade', rail)
    var call = make('div', 'bg-call', game.stage, ' ')

    function place() {
        spotAt = LOW + Math.random() * (HIGH - spotSize - LOW)
        spot.style.left = spotAt + '%'
        spot.style.width = spotSize + '%'
    }

    function mark() {
        rods.forEach(function (rod, index) {
            rod.classList.toggle('is-cut', index < cut)
            rod.classList.toggle('is-next', index === cut)
        })
        game.sub(t('games.cutter.progress', { n: Math.min(cut + 1, bars), total: bars }))
    }

    function strike() {
        if (locked) return

        var inside = pos >= spotAt && pos <= spotAt + spotSize

        if (!inside) {
            game.shake(rail)
            call.className = 'bg-call is-bad'
            call.textContent = t('games.cutter.miss')

            if (game.spend() <= 0) return game.fail('lost', t('games.cutter.lost'))

            place()
            return
        }

        cut++
        mark()
        call.className = 'bg-call'
        call.textContent = t('games.cutter.cut')

        if (cut >= bars) {
            return game.win(bars * 100 + game.left() * 60 + game.secondsLeft() * 5)
        }

        // After the cut the blade starts again on the left, otherwise it would already stand in the spot.
        locked = true
        pos = 0
        dir = 1
        place()
        game.after(250, function () { locked = false })
    }

    place()
    mark()

    game.every(function (dt) {
        if (locked) return

        var pace = speed * (1 + cut * SPEEDUP)
        pos += dir * pace * dt
        if (pos >= 100) { pos = 100; dir = -1 }
        if (pos <= 0) { pos = 0; dir = 1 }

        blade.style.transform = 'translateX(' + pos + '%)'
    })

    game.keys([
        [[t('games.key_space')], t('games.cutter.key_cut')],
        [[t('games.key_mouse')], t('games.cutter.key_click')]
    ])

    rail.addEventListener('mousedown', function (event) {
        event.preventDefault()
        strike()
    })

    return {
        keydown: function (event) {
            if (event.repeat) return
            if (event.key === ' ' || event.code === 'Space' || event.key === 'Enter') strike()
        }
    }
}
