/*
 * Searching: the game at drawers and cupboards.
 *
 * One or more valuables lie under the tiles. Every grab uncovers a tile:
 * either it is a find, or it shows how many tiles away the next find is -
 * counted like a king's move, so diagonally too. Grabs are limited; whoever
 * finds all valuables before they run out wins.
 *
 * Setup: cols, rows, items, moves (grabs in total), seconds.
 * Score: 60 per grab left, 5 per second left.
 *
 * The score is only a claim: the server of the calling script checks it
 * (minimum duration, place, highest score), see NUI-CONTRACT.md, 6a.
 */
import { make } from './session'
import { t } from '../i18n'


var GEM = '<svg viewBox="0 0 24 24"><path d="M6 4h12l4 6-10 11L2 10z"/><path d="M2 10h20M9 4l-2 6 5 11 5-11-2-6"/></svg>'

export default function search(game) {

    var cols = Math.round(game.num('cols', 5, 2, 8))
    var rows = Math.round(game.num('rows', 4, 2, 6))
    var items = Math.round(game.num('items', 2, 1, Math.max(1, Math.floor(cols * rows / 4))))
    var moves = Math.round(game.num('moves', 7, items, cols * rows))

    var size = cols * rows
    var hidden = []       // tile -> true while something still lies there
    var opened = []
    var tiles = []
    var found = 0
    var used = 0
    var cursor = 0

    game.lives(moves)
    game.stage.setAttribute('data-te-mesh', '')

    // The valuables: random tiles, never two on the same one.
    var placed = 0
    while (placed < items) {
        var spot = Math.floor(Math.random() * size)
        if (!hidden[spot]) {
            hidden[spot] = true
            placed++
        }
    }

    var grid = make('div', 'bg-grid', game.stage)
    grid.style.gridTemplateColumns = 'repeat(' + cols + ', auto)'

    make('div', 'bg-note', game.stage, t('games.search.note'))

    /** Distance to the nearest find still lying there. */
    function nearest(index) {
        var x = index % cols
        var y = Math.floor(index / cols)
        var best = Infinity

        for (var i = 0; i < size; i++) {
            if (!hidden[i]) continue

            var reach = Math.max(Math.abs(i % cols - x), Math.abs(Math.floor(i / cols) - y))
            if (reach < best) best = reach
        }

        return best
    }

    function report() {
        game.sub(t('games.search.progress', { n: found, total: items }))
    }

    function moveCursor(to) {
        tiles[cursor].classList.remove('is-cursor')
        cursor = to
        tiles[cursor].classList.add('is-cursor')
    }

    /** After a find the numbers on the open tiles are no longer right. */
    function recount() {
        for (var i = 0; i < size; i++) {
            if (opened[i] !== 'empty') continue

            var reach = nearest(i)

            tiles[i].textContent = reach
            tiles[i].classList.toggle('is-near', reach === 1)
            tiles[i].classList.toggle('is-close', reach === 2)
        }
    }

    function reveal(index) {
        if (opened[index]) return

        used++
        game.spend()

        var tile = tiles[index]
        tile.classList.add('is-open')

        if (hidden[index]) {
            hidden[index] = false
            opened[index] = 'find'
            found++

            tile.classList.add('is-find')
            tile.innerHTML = GEM
            report()

            if (found >= items) {
                return game.win((moves - used) * 60 + game.secondsLeft() * 5)
            }

            recount()
        } else {
            opened[index] = 'empty'

            var reach = nearest(index)
            tile.textContent = reach
            if (reach === 1) tile.classList.add('is-near')
            else if (reach === 2) tile.classList.add('is-close')
        }

        // If the grabs no longer suffice for what is still hidden, it is decided.
        if (moves - used < items - found) {
            game.fail('lost', t('games.search.lost'))
        }
    }

    function build(index) {
        var tile = make('button', 'te-btn te-btn--secondary bg-tile', grid)
        tile.type = 'button'

        // No focus on the tile, otherwise the Enter key triggers it a second time.
        tile.addEventListener('mousedown', function (event) { event.preventDefault() })
        tile.addEventListener('click', function () {
            moveCursor(index)
            reveal(index)
        })

        return tile
    }

    for (var i = 0; i < size; i++) tiles.push(build(i))

    tiles[0].classList.add('is-cursor')
    report()

    game.keys([
        [['←', '↑', '↓', '→'], t('games.search.key_pick')],
        [['Enter'], t('games.search.key_open')]
    ])

    return {
        keydown: function (event) {
            var x = cursor % cols
            var y = Math.floor(cursor / cols)

            if (event.key === 'ArrowLeft' || event.key === 'a' || event.key === 'A') x = (x - 1 + cols) % cols
            else if (event.key === 'ArrowRight' || event.key === 'd' || event.key === 'D') x = (x + 1) % cols
            else if (event.key === 'ArrowUp' || event.key === 'w' || event.key === 'W') y = (y - 1 + rows) % rows
            else if (event.key === 'ArrowDown' || event.key === 's' || event.key === 'S') y = (y + 1) % rows
            else if ((event.key === 'Enter' || event.key === ' ' || event.code === 'Space') && !event.repeat) {
                event.preventDefault()
                return reveal(cursor)
            } else {
                return
            }

            moveCursor(y * cols + x)
        }
    }
}
