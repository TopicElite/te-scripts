/*
 * Tracker: the game under the bonnet (te_carsteal).
 *
 * Numbered solder points sit on the circuit board of the tracker. The tracker
 * tests itself and flashes a sequence of points while doing so. Whoever taps
 * the same sequence in the same order cuts the traces. Every sequence is one
 * point longer than the one before.
 *
 * A wrong point costs an attempt; after that the same sequence flashes once
 * more. Once the attempts are gone, the game is lost.
 *
 * Setup: rounds (sequences one after another), start (length of the first
 * sequence), pads (solder points, 4 to 8), misses (mistakes that are
 * forgiven), seconds.
 * Score: 100 per sequence, 50 per attempt left, 6 per second left.
 *
 * Minimum duration for the server (te_carsteal/server/core/games.lua): per
 * sequence LEAD plus length times (SHOW + GAP), plus 120 ms per tap and the
 * result display.
 */
import { make } from './session'
import { t } from '../i18n'
import './tracker.css'

var LEAD = 450   // ms pause before a sequence plays
var SHOW = 480   // ms a point stays lit
var GAP = 200    // ms between two points
var HIT = 160    // ms a tapped point lights up

export default function tracker(game) {
    var rounds = Math.round(game.num('rounds', 3, 1, 6))
    var start = Math.round(game.num('start', 3, 2, 6))
    var count = Math.round(game.num('pads', 6, 4, 8))
    var misses = Math.round(game.num('misses', 1, 0, 4))

    var round = 0
    var sequence = []
    var typed = 0
    var watching = true

    game.lives(misses + 1)
    game.stage.setAttribute('data-te-mesh', '')

    var board = make('div', 'bg-tracker', game.stage)
    var led = make('span', 'bg-tracker__led', board)
    var pads = []

    var grid = make('div', 'bg-tracker__pads', board)
    grid.style.gridTemplateColumns = 'repeat(' + Math.ceil(count / 2) + ', auto)'

    var call = make('div', 'bg-call', game.stage, ' ')

    function light(index, ms, cls) {
        var pad = pads[index]
        pad.classList.add(cls)
        game.after(ms, function () { pad.classList.remove(cls) })
    }

    function play() {
        watching = true
        typed = 0
        board.classList.add('is-watching')
        led.classList.add('is-on')
        call.className = 'bg-call'
        call.textContent = t('games.tracker.testing')

        sequence.forEach(function (index, step) {
            game.after(LEAD + step * (SHOW + GAP), function () { light(index, SHOW, 'is-lit') })
        })

        game.after(LEAD + sequence.length * (SHOW + GAP), function () {
            watching = false
            board.classList.remove('is-watching')
            led.classList.remove('is-on')
            call.textContent = t('games.tracker.cut_now', { count: sequence.length })
        })
    }

    function next() {
        round++
        game.sub(t('games.tracker.progress', { n: round, total: rounds }))

        var length = start + round - 1
        sequence = []
        for (var i = 0; i < length; i++) {
            var pick = Math.floor(Math.random() * count)
            // Never the same point twice in a row: lighting up twice would hardly be visible.
            if (i > 0 && pick === sequence[i - 1]) pick = (pick + 1 + Math.floor(Math.random() * (count - 1))) % count
            sequence.push(pick)
        }

        play()
    }

    function press(index) {
        if (watching) return

        if (index !== sequence[typed]) {
            light(index, HIT * 2, 'is-wrong')
            game.shake(board)

            if (game.spend() <= 0) return game.fail('lost', t('games.tracker.lost'))

            watching = true
            call.className = 'bg-call is-bad'
            call.textContent = t('games.tracker.wrong')
            return game.after(700, play)
        }

        light(index, HIT, 'is-hit')
        typed++

        if (typed < sequence.length) return

        watching = true
        if (round >= rounds) {
            return game.win(rounds * 100 + game.left() * 50 + game.secondsLeft() * 6)
        }

        call.className = 'bg-call'
        call.textContent = t('games.tracker.cut')
        game.after(500, next)
    }

    for (var i = 0; i < count; i++) {
        (function (index) {
            var pad = make('button', 'bg-tracker__pad', grid)
            pad.type = 'button'
            make('span', 'bg-tracker__num te-num', pad, String(index + 1))

            pad.addEventListener('mousedown', function (event) { event.preventDefault() })
            pad.addEventListener('click', function () { press(index) })
            pads.push(pad)
        })(i)
    }

    game.keys([
        [['1', '…', String(count)], t('games.tracker.key_cut')],
        [[t('games.key_mouse')], t('games.tracker.key_tap')]
    ])

    next()

    return {
        keydown: function (event) {
            if (event.repeat) return

            var n = parseInt(event.key, 10)
            if (n >= 1 && n <= count) press(n - 1)
        }
    }
}
