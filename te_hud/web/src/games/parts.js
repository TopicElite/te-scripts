/*
 * Spare part: the game at a defect in the house.
 *
 * At the top lies the broken part as a pattern of cells. Below lie several
 * spare parts, each turned somehow. Exactly one is the same part; in the
 * others one cell sits somewhere else. The matching one is wanted.
 *
 * A wrong pick costs an attempt and takes the wrong part off the table.
 *
 * Setup: rounds, size (edge length of the pattern), choices, misses (wrong
 * picks the game forgives), seconds.
 * Score: 80 per attempt left, 6 per second left.
 *
 * The score is only a claim: the server of the calling script checks it
 * (minimum duration, place, highest score), see NUI-CONTRACT.md, 6a.
 */
import { make, calm } from './session'
import { t } from '../i18n'


export default function parts(game) {

    var rounds = Math.round(game.num('rounds', 3, 1, 6))
    var size = Math.round(game.num('size', 3, 3, 5))
    var choices = Math.round(game.num('choices', 4, 2, 6))
    var misses = Math.round(game.num('misses', 2, 0, 5))

    var done = 0
    var busy = false
    var buttons = []
    var correct = -1

    // The last attempt is the one you lose with: there is one dash more than
    // wrong picks are forgiven.
    game.lives(misses + 1)
    game.stage.setAttribute('data-te-mesh', '')

    var board = make('div', 'bg-parts', game.stage)
    var wantBox = make('div', 'bg-parts__want', board)
    make('span', 'te-label', wantBox, t('games.parts.broken'))
    var wantSlot = make('div', null, wantBox)
    var offer = make('div', 'bg-parts__offer', board)

    // A pattern is a list of size * size booleans, row by row.

    function turn(pattern) {
        var out = []

        for (var y = 0; y < size; y++) {
            for (var x = 0; x < size; x++) {
                out[y * size + x] = pattern[(size - 1 - x) * size + y]
            }
        }

        return out
    }

    function text(pattern) {
        var out = ''
        for (var i = 0; i < pattern.length; i++) out += pattern[i] ? '1' : '0'
        return out
    }

    /** The same part in every rotation gets the same name. */
    function name(pattern) {
        var best = text(pattern)
        var turned = pattern

        for (var i = 0; i < 3; i++) {
            turned = turn(turned)
            var candidate = text(turned)
            if (candidate < best) best = candidate
        }

        return best
    }

    function turnedBy(pattern, quarters) {
        var out = pattern
        for (var i = 0; i < quarters; i++) out = turn(out)
        return out
    }

    /** A pattern that looks like itself in no rotation. */
    function fresh() {
        var cells = size * size
        var lit = Math.round(cells * 0.45)

        for (var attempt = 0; attempt < 200; attempt++) {
            var pattern = []
            for (var i = 0; i < cells; i++) pattern[i] = false

            var placed = 0
            while (placed < lit) {
                var spot = Math.floor(Math.random() * cells)
                if (!pattern[spot]) {
                    pattern[spot] = true
                    placed++
                }
            }

            var same = text(pattern)
            if (text(turn(pattern)) !== same && text(turn(turn(pattern))) !== same) return pattern
        }

        // Practically unreachable; an L is the same in no rotation.
        var fallback = []
        for (var f = 0; f < cells; f++) fallback[f] = f % size === 0 || f >= cells - size

        fallback[0] = false
        return fallback
    }

    /** Almost the same part: one cell has slid onto a free neighbouring spot. */
    function fake(pattern, taken) {
        var cells = size * size

        for (var attempt = 0; attempt < 300; attempt++) {
            var fromCell = Math.floor(Math.random() * cells)
            if (!pattern[fromCell]) continue

            var x = fromCell % size
            var y = Math.floor(fromCell / size)
            var step = [[1, 0], [-1, 0], [0, 1], [0, -1]][Math.floor(Math.random() * 4)]
            var tx = x + step[0]
            var ty = y + step[1]

            if (tx < 0 || ty < 0 || tx >= size || ty >= size) continue

            var toCell = ty * size + tx
            if (pattern[toCell]) continue

            var copy = pattern.slice()
            copy[fromCell] = false
            copy[toCell] = true

            var label = name(copy)
            if (!taken[label]) {
                taken[label] = true
                return copy
            }
        }

        return null
    }

    function render(pattern, parent, cls) {
        var part = make('div', 'bg-part' + (cls ? ' ' + cls : ''), parent)
        part.style.gridTemplateColumns = 'repeat(' + size + ', auto)'

        for (var i = 0; i < pattern.length; i++) make('i', pattern[i] ? 'is-on' : null, part)

        return part
    }

    function report() {
        game.sub(t('games.parts.progress', { n: Math.min(done + 1, rounds), total: rounds }))
    }

    function choose(index) {
        if (busy) return

        var button = buttons[index]
        if (!button || button.classList.contains('is-wrong')) return

        if (index === correct) {
            busy = true
            button.classList.add('is-right')
            done++

            if (done >= rounds) {
                return game.win(game.left() * 80 + game.secondsLeft() * 6)
            }

            return game.after(calm ? 200 : 420, deal)
        }

        button.classList.add('is-wrong')
        button.disabled = true
        game.shake(offer)

        if (game.spend() <= 0) game.fail('lost', t('games.parts.lost'))
    }

    function deal() {
        busy = false
        buttons = []
        wantSlot.innerHTML = ''
        offer.innerHTML = ''

        var wanted = fresh()
        var taken = {}
        taken[name(wanted)] = true

        var options = []
        for (var i = 0; i < choices - 1; i++) {
            var decoy = fake(wanted, taken)
            if (decoy) options.push(decoy)
        }

        // The right part never lies the way it does above, otherwise one glance would do.
        correct = Math.floor(Math.random() * (options.length + 1))
        options.splice(correct, 0, turnedBy(wanted, 1 + Math.floor(Math.random() * 3)))

        render(wanted, wantSlot, 'bg-part--want')

        for (var n = 0; n < options.length; n++) {
            var shown = n === correct ? options[n] : turnedBy(options[n], Math.floor(Math.random() * 4))
            buttons.push(build(n, shown))
        }

        report()
    }

    function build(index, pattern) {
        var button = make('button', 'te-btn te-btn--secondary bg-choice', offer)
        button.type = 'button'

        render(pattern, button)
        make('kbd', 'te-key', button, String(index + 1))

        button.addEventListener('mousedown', function (event) { event.preventDefault() })
        button.addEventListener('click', function () { choose(index) })

        return button
    }

    deal()

    var range = []
    for (var k = 1; k <= choices; k++) range.push(String(k))

    game.keys([[[range[0] + '–' + range[range.length - 1]], t('games.parts.key_pick')]])

    return {
        keydown: function (event) {
            if (event.repeat) return

            var digit = /^[1-9]$/.test(event.key) ? Number(event.key) : 0
            if (digit >= 1 && digit <= buttons.length) choose(digit - 1)
        }
    }
}
