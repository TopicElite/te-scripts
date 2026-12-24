/*
 * Drilling: the game at the safe.
 *
 * The door consists of several layers, soft to hard. Holding the key drills;
 * the drill bit heats up while doing so, faster in hard layers. Released, it
 * cools down. If it overheats, it breaks, and the swap costs time and one of
 * the spare bits.
 *
 * At every layer boundary the bit breaks through. Whoever does not let go at
 * once jams it, and that drives the heat up in one go.
 *
 * Setup: layers, heat (factor on the heating), bits (spare bits), reflex (ms to
 * let go at a breakthrough), seconds.
 * Score: 100 per intact spare bit, 8 per second left.
 *
 * The score is only a claim: the server of the calling script checks it
 * (minimum duration, place, highest score), see NUI-CONTRACT.md, 6a.
 */
import { make } from './session'
import { t } from '../i18n'


// Hardness -> the advance is divided by it, the heating multiplied with it.
// Labels are getters so they follow the language.
var KINDS = [
    { hard: 1, get label() { return t('games.drill.soft') },   factor: 0.7 },
    { hard: 2, get label() { return t('games.drill.medium') }, factor: 1.0 },
    { hard: 3, get label() { return t('games.drill.hard') },   factor: 1.5 }
]

var ADVANCE = 24      // percent of the door per second in a medium layer
var WARM = 38         // percent heat per second in a medium layer
var COOL = 30         // percent heat per second without pressure
var JAM = 32          // heat a jammed breakthrough adds in one go
var RELIEF = 8        // heat a clean breakthrough takes away
var SWAP_MS = 1100    // swapping the bit
var SETBACK = 4       // percent of the way a broken bit costs
var AFTER_SWAP = 35   // heat of the fresh bit in the warm hole

export default function drill(game) {

    var layerCount = Math.round(game.num('layers', 4, 2, 6))
    var heatFactor = game.num('heat', 1, 0.4, 2.5)
    var spare = Math.round(game.num('bits', 2, 0, 5))
    var reflex = game.num('reflex', 450, 150, 1500)

    var layers = []
    var depth = 0
    var heat = 0
    var held = false
    var mustRelease = false    // the key is still pressed from before
    var state = 'drill'        // 'drill', 'through', 'swap'
    var throughFor = 0
    var current = 0

    game.wide()
    game.lives(spare)
    game.stage.setAttribute('data-te-mesh', '')

    var wall = make('div', 'bg-wall', game.stage)
    var names = make('div', 'bg-layers', game.stage)

    // Widths between 0.7 and 1.3 shares, so the boundaries cannot be counted out.
    var shares = []
    var total = 0

    for (var i = 0; i < layerCount; i++) {
        shares[i] = 0.7 + Math.random() * 0.6
        total += shares[i]
    }

    var from = 0
    var previous = -1

    for (var n = 0; n < layerCount; n++) {
        // Never the same hardness twice in a row: the boundary would not be visible.
        var pick = Math.floor(Math.random() * KINDS.length)
        if (pick === previous) pick = (pick + 1) % KINDS.length
        previous = pick

        var width = shares[n] / total * 100
        var kind = KINDS[pick]

        var block = make('span', 'bg-wall__layer', wall)
        block.style.width = width + '%'
        block.setAttribute('data-hard', kind.hard)

        make('span', null, names, kind.label).style.width = width + '%'

        layers.push({ from: from, to: n === layerCount - 1 ? 100 : from + width, factor: kind.factor })
        from += width
    }

    // Other elements than the layers, so :last-of-type still hits the last layer.
    var hole = make('i', 'bg-wall__hole', wall)
    var bit = make('b', 'bg-wall__bit', wall)

    var meter = make('div', 'bg-meter', game.stage)
    make('span', 'te-label', meter, t('games.drill.heat'))
    var heatFill = make('i', null, make('div', 'bg-bar', meter))
    var heatValue = make('span', 'te-num', meter, '0 %')

    var call = make('div', 'bg-call', game.stage, '')

    function say(text, tone) {
        call.textContent = text
        call.className = 'bg-call' + (tone ? ' is-' + tone : '')
    }

    function report() {
        game.sub(t('games.drill.progress', { n: Math.min(current + 1, layerCount), total: layerCount }))
    }

    function snap() {
        wall.classList.add('is-broken')
        game.shake(wall)

        if (game.left() <= 0) {
            return game.fail('lost', t('games.drill.lost'))
        }

        game.spend()

        state = 'swap'
        held = false
        mustRelease = true
        say(t('games.drill.broken'), 'bad')

        game.after(SWAP_MS, function () {
            state = 'drill'
            heat = AFTER_SWAP
            depth = Math.max(layers[current].from, depth - SETBACK)
            wall.classList.remove('is-broken')
            say('')
        })
    }

    function warm(amount) {
        heat += amount
        if (heat >= 100) {
            heat = 100
            snap()
        }
    }

    function draw() {
        hole.style.transform = 'scaleX(' + (depth / 100).toFixed(4) + ')'
        bit.style.transform = 'translateX(' + depth.toFixed(2) + '%)'

        heatFill.style.transform = 'scaleX(' + (heat / 100).toFixed(3) + ')'
        heatFill.className = heat >= 80 ? 'is-crit' : (heat >= 55 ? 'is-warn' : '')
        heatValue.textContent = Math.round(heat) + ' %'

        wall.classList.toggle('is-hot', heat >= 80 && state !== 'swap')
    }

    report()
    say('')

    game.keys([[[t('games.key_space')], t('games.drill.key_hold')]])

    game.every(function (dt) {
        if (state === 'swap') return draw()

        if (state === 'through') {
            throughFor += dt * 1000

            if (!held) {
                // Let go in time.
                state = 'drill'
                heat = Math.max(0, heat - RELIEF)
                say('')
            } else if (throughFor >= reflex) {
                state = 'drill'
                mustRelease = true
                held = false
                say(t('games.drill.jammed'), 'bad')
                game.after(700, function () { if (state === 'drill') say('') })
                warm(JAM)
            }

            return draw()
        }

        if (held) {
            var layer = layers[current]

            depth += ADVANCE / layer.factor * dt
            warm(WARM * layer.factor * heatFactor * dt)

            if (state === 'drill' && depth >= layer.to) {
                depth = layer.to

                if (current >= layerCount - 1) {
                    draw()
                    return game.win(game.left() * 100 + game.secondsLeft() * 8)
                }

                current++
                report()
                state = 'through'
                throughFor = 0
                say(t('games.drill.through'), 'alert')
            }
        } else {
            heat = Math.max(0, heat - COOL * dt)
        }

        draw()
    })

    function isDrill(event) {
        return event.key === ' ' || event.code === 'Space'
    }

    function press() {
        if (mustRelease || state === 'swap') return
        held = true
    }

    function release() {
        mustRelease = false
        held = false
    }

    wall.addEventListener('mousedown', function (event) {
        event.preventDefault()
        press()
    })
    game.listen(window, 'mouseup', release)

    return {
        keydown: function (event) {
            if (isDrill(event) && !event.repeat) press()
        },
        keyup: function (event) {
            if (isDrill(event)) release()
        },
        blur: release
    }
}
