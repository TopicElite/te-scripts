/*
 * Laying the circuit: the game at the cold room (te_humanelabs).
 *
 * The board consists of tiles with wire pieces: straight, corner, junction. On
 * the left the source feeds in, on the right the lock waits. Every tile can be
 * turned; whoever turns the pieces so that one continuous line runs from left
 * to right opens the lock. Whatever already carries current lights up.
 *
 * The game can only be lost on the clock. Every turn costs points, though.
 *
 * Setup: cols, rows, seconds.
 * Score: 300, minus 4 per turn (not below 0), plus 6 per second left.
 *
 * Minimum duration for the server (te_humanelabs/server/core/games.lua): at
 * least one turn, plus the result display.
 */
import { make } from './session'
import { t } from '../i18n'
import './circuit.css'

// Directions as bits: up, right, down, left.
var N = 1, E = 2, S = 4, W = 8
var STEP = [[0, -1], [1, 0], [0, 1], [-1, 0]]   // in the order N E S W
var BITS = [N, E, S, W]

function opposite(bit) { return bit === N ? S : bit === S ? N : bit === E ? W : E }

/** Turns a mask by `quarter` quarters clockwise. */
function turn(mask, quarter) {
    var out = mask
    for (var i = 0; i < quarter; i++) out = ((out << 1) | (out >> 3)) & 15
    return out
}

function count(mask) {
    var n = 0
    for (var i = 0; i < 4; i++) if (mask & BITS[i]) n++
    return n
}

export default function circuit(game) {
    var cols = Math.round(game.num('cols', 6, 4, 8))
    var rows = Math.round(game.num('rows', 4, 3, 6))

    var size = cols * rows
    var shape = []    // base mask per tile
    var spin = []     // rotation per tile, 0 to 3
    var tiles = []
    var turns = 0
    var cursor = 0

    var source = Math.floor(Math.random() * rows)   // row of the source (left)
    var sink = 0                                    // row of the lock (right)

    /* The path: from left to right, a few steps up or down in every column.
       That way there is always a solution, and it is never a straight line. */
    function carve() {
        var path = []
        var y = source

        for (var x = 0; x < cols; x++) {
            path.push([x, y])

            if (x < cols - 1 && Math.random() < 0.65) {
                var target = Math.floor(Math.random() * rows)
                while (y !== target) {
                    y += target > y ? 1 : -1
                    path.push([x, y])
                }
            }
        }

        sink = y
        return path
    }

    function at(x, y) { return y * cols + x }

    var path = carve()
    var need = []
    for (var i = 0; i < size; i++) need[i] = 0

    for (var p = 0; p < path.length; p++) {
        var here = at(path[p][0], path[p][1])
        var prev = path[p - 1]
        var next = path[p + 1]

        if (!prev) need[here] |= W
        if (!next) need[here] |= E

        for (var d = 0; d < 4; d++) {
            var nx = path[p][0] + STEP[d][0]
            var ny = path[p][1] + STEP[d][1]
            if ((prev && prev[0] === nx && prev[1] === ny) || (next && next[0] === nx && next[1] === ny)) need[here] |= BITS[d]
        }
    }

    // Tiles off the path: random pieces, so the path does not catch the eye.
    var spare = [N | S, N | E, N | E | S]
    for (var k = 0; k < size; k++) {
        shape[k] = need[k] || spare[Math.floor(Math.random() * spare.length)]
        spin[k] = Math.floor(Math.random() * 4)
    }

    // A tile on the path that already lies right may exist; all of them may not.
    var solvedAtStart = true
    for (var q = 0; q < path.length; q++) {
        var idx = at(path[q][0], path[q][1])
        if (turn(shape[idx], spin[idx]) !== need[idx]) solvedAtStart = false
    }
    if (solvedAtStart) {
        var first = at(path[0][0], path[0][1])
        spin[first] = (spin[first] + 1) % 4
    }

    function mask(index) { return turn(shape[index], spin[index]) }

    /** Which tiles carry current, and whether it arrives on the right. */
    function flow() {
        var lit = []
        var start = at(0, source)
        if (!(mask(start) & W)) return { lit: lit, done: false }

        var queue = [start]
        lit[start] = true

        while (queue.length) {
            var cur = queue.shift()
            var cx = cur % cols
            var cy = Math.floor(cur / cols)
            var m = mask(cur)

            for (var d = 0; d < 4; d++) {
                if (!(m & BITS[d])) continue
                var x = cx + STEP[d][0]
                var y = cy + STEP[d][1]
                if (x < 0 || y < 0 || x >= cols || y >= rows) continue

                var nb = at(x, y)
                if (lit[nb] || !(mask(nb) & opposite(BITS[d]))) continue

                lit[nb] = true
                queue.push(nb)
            }
        }

        var end = at(cols - 1, sink)
        return { lit: lit, done: !!lit[end] && !!(mask(end) & E) }
    }

    function svg(m) {
        var lines = ''
        if (m & N) lines += '<path d="M12 12V0"/>'
        if (m & E) lines += '<path d="M12 12H24"/>'
        if (m & S) lines += '<path d="M12 12V24"/>'
        if (m & W) lines += '<path d="M12 12H0"/>'
        if (count(m) !== 2 || (m !== (N | S) && m !== (E | W))) lines += '<circle cx="12" cy="12" r="2.6"/>'
        return '<svg viewBox="0 0 24 24">' + lines + '</svg>'
    }

    function paint() {
        var state = flow()
        for (var ti = 0; ti < size; ti++) {
            tiles[ti].innerHTML = svg(mask(ti))
            tiles[ti].classList.toggle('is-live', !!state.lit[ti])
        }
        inlet.classList.toggle('is-live', !!state.lit[at(0, source)])
        outlet.classList.toggle('is-live', state.done)
        return state.done
    }

    function rotate(index) {
        spin[index] = (spin[index] + 1) % 4
        turns++
        game.sub(turns === 1 ? t('games.circuit.turn_one') : t('games.circuit.turns', { count: turns }))

        if (paint()) game.win(Math.max(0, 300 - turns * 4) + game.secondsLeft() * 6)
    }

    function moveCursor(to) {
        tiles[cursor].classList.remove('is-cursor')
        cursor = to
        tiles[cursor].classList.add('is-cursor')
    }

    game.stage.setAttribute('data-te-mesh', '')
    game.wide()

    var board = make('div', 'bg-circuit', game.stage)
    var inlet = make('span', 'bg-circuit__port bg-circuit__port--in', board)
    var grid = make('div', 'bg-circuit__grid', board)
    var outlet = make('span', 'bg-circuit__port bg-circuit__port--out', board)
    grid.style.gridTemplateColumns = 'repeat(' + cols + ', auto)'

    // The ports sit at the height of their row: tile 2.6rem, gap 4px.
    inlet.style.top = 'calc(' + source + ' * (2.6rem + 4px) + 1.3rem)'
    outlet.style.top = 'calc(' + sink + ' * (2.6rem + 4px) + 1.3rem)'

    for (var n = 0; n < size; n++) {
        (function (index) {
            var tile = make('button', 'bg-circuit__tile', grid)
            tile.type = 'button'
            tile.addEventListener('mousedown', function (event) { event.preventDefault() })
            tile.addEventListener('click', function () {
                moveCursor(index)
                rotate(index)
            })
            tiles.push(tile)
        })(n)
    }

    tiles[0].classList.add('is-cursor')
    game.sub(t('games.circuit.sub'))
    make('div', 'bg-note', game.stage, t('games.circuit.note'))
    paint()

    game.keys([
        [['←', '↑', '↓', '→'], t('games.circuit.key_pick')],
        [[t('games.key_space')], t('games.circuit.key_turn')]
    ])

    return {
        keydown: function (event) {
            var x = cursor % cols
            var y = Math.floor(cursor / cols)

            if (event.key === 'ArrowLeft' || event.key === 'a' || event.key === 'A') x = (x - 1 + cols) % cols
            else if (event.key === 'ArrowRight' || event.key === 'd' || event.key === 'D') x = (x + 1) % cols
            else if (event.key === 'ArrowUp' || event.key === 'w' || event.key === 'W') y = (y - 1 + rows) % rows
            else if (event.key === 'ArrowDown' || event.key === 's' || event.key === 'S') y = (y + 1) % rows
            else if ((event.key === ' ' || event.code === 'Space' || event.key === 'Enter') && !event.repeat) {
                event.preventDefault()
                return rotate(cursor)
            } else {
                return
            }

            moveCursor(y * cols + x)
        }
    }
}
