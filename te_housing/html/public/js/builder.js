/*
 * Build mode for te_housing.
 *
 * Across the bottom of the screen sits the build shelf: the catalogue by category, the
 * house's stock and what is already placed, plus the account balance. Above it floats
 * the bar for the piece in hand. Behind everything lies a canvas over the whole screen
 * carrying the handles for moving and rotating. The canvas only draws the handles: the
 * camera comes from the game in every frame it has moved, and the piece itself stands
 * in the game. Everything is computed in game coordinates, with z pointing up.
 *
 * Lua -> NUI:  builder:open    { title, sub, outside, catalog, music, staff, + everything from stock }
 *              staff: a blueprint employee. They buy nothing (no catalogue) and
 *              delete instead of selling, without proceeds.
 *              builder:stock   { stored: [{ model, label, count, worth }],
 *                                placed: [{ id, label, worth }], max, bank }
 *              builder:target  { id, label, isNew, price, worth, pose: [x, y, z, rx, ry, rz],
 *                                valid } | null
 *              builder:valid   true | false
 *              builder:cam     { p: [x, y, z], f: [x, y, z], fov }
 *              builder:close
 * NUI -> Lua:  POST builder/take { model, buy }, builder/select { id }, builder/pick { x, y },
 *              builder/pose { x, y, z, rx, ry, rz }, builder/fetch, builder/ground,
 *              builder/confirm, builder/store, builder/sell { model? }, builder/cancel,
 *              builder/typing { on }, builder/close
 *
 * WASD, Q, E, Shift and Alt belong to the camera and are not bound here.
 */
(function () {
    'use strict'

    var RESOURCE = (typeof GetParentResourceName === 'function')
        ? GetParentResourceName()
        : 'te_housing'

    function t(key, params) {
        return window.TEI18n ? window.TEI18n.t(key, params) : key
    }

    // While one of these is open, the keys belong to it.
    var ABOVE = ['te-input', 'te-menu']

    var DEG = 180 / Math.PI
    var SNAP_MOVE = 0.25
    var SNAP_TURN = 15 / DEG

    var root = document.getElementById('te-builder')
    if (!root) {
        root = document.createElement('div')
        root.id = 'te-builder'
        document.body.appendChild(root)
    }
    root.className = 'te'

    // Line drawings on the grid of the design system: 24 viewbox, currentColor. One per
    // catalogue category; a category without its own drawing gets the box.
    var ICONS = {
        sofas: '<path d="M4 12V9a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v3"/><path d="M2 13a2 2 0 0 1 4 0v2h12v-2a2 2 0 0 1 4 0v5H2z"/><path d="M5 18v2M19 18v2"/>',
        stuehle: '<path d="M7 3v9h10V3"/><path d="M5 12h14v3H5z"/><path d="M7 15v6M17 15v6"/>',
        tische: '<path d="M3 8h18v3H3z"/><path d="M6 11v9M18 11v9"/>',
        betten: '<path d="M3 18V7"/><path d="M3 12h18v6"/><path d="M21 18v2M3 18v2"/><path d="M7 12V9h5v3"/>',
        schraenke: '<path d="M5 3h14v18H5z"/><path d="M12 3v18"/><path d="M10 11v2M14 11v2"/>',
        kueche: '<path d="M4 10h16v7a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3z"/><path d="M2 10h20"/><path d="M9 6c0-1.5 1.5-1.5 1.5-3M14 6c0-1.5 1.5-1.5 1.5-3"/>',
        bad: '<path d="M3 12h18v2a5 5 0 0 1-5 5H8a5 5 0 0 1-5-5z"/><path d="M6 12V6a2 2 0 0 1 4 0"/><path d="M7 19l-1 2M17 19l1 2"/>',
        elektronik: '<path d="M3 5h18v11H3z"/><path d="M9 20h6M12 16v4"/>',
        lampen: '<path d="M8 3h8l3 9H5z"/><path d="M12 12v8"/><path d="M8 20h8"/>',
        deko: '<path d="M9 3h6"/><path d="M10 3v3c-3 2-4 5-4 8a6 6 0 0 0 12 0c0-3-1-6-4-8V3"/>',
        wand: '<path d="M4 4h16v14H4z"/><path d="M4 15l5-5 4 4 3-3 4 4"/><path d="M12 18v3"/>',
        teppiche: '<path d="M5 5h14v14H5z"/><path d="M8 8h8v8H8z"/><path d="M5 2v3M9 2v3M15 2v3M19 2v3M5 19v3M9 19v3M15 19v3M19 19v3"/>',
        pflanzen: '<path d="M12 14V6"/><path d="M12 10c0-3-2-5-6-5 0 4 2 6 6 5z"/><path d="M12 8c0-2 2-4 5-4 0 3-2 5-5 4z"/><path d="M7 14h10l-1.5 7h-7z"/>',
        garten: '<path d="M3 11a9 9 0 0 1 18 0z"/><path d="M12 11v10"/><path d="M8 21h8"/>',
        gartenpflanzen: '<path d="M12 21v-7"/><path d="M12 3l6 8h-3l4 5H5l4-5H6z"/>',
        zaeune: '<path d="M5 21V7l2-3 2 3v14M15 21V7l2-3 2 3v14"/><path d="M3 10h18M3 16h18"/>',
        buero: '<path d="M3 8h18v11H3z"/><path d="M9 8V5h6v3"/><path d="M3 13h18"/>',
        freizeit: '<path d="M4 9v6M7 6v12M17 6v12M20 9v6"/><path d="M7 12h10"/>',
        kinder: '<path d="M4 13h7v7H4z"/><path d="M13 13h7v7h-7z"/><path d="M8.5 5h7v7h-7z"/>',
        box: '<path d="M4 8l8-4 8 4v9l-8 4-8-4z"/><path d="M4 8l8 4 8-4M12 12v9"/>',
        note: '<path d="M9 18V5l11-2v13"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/>',
        mute: '<path d="M9 18V5l11-2v13"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/><path d="M3 3l18 18"/>'
    }

    var MUTE_KEY = 'te_housing_builder_mute'
    var SHOWN = 160      // at most this many tiles at once, mainly for the search

    var state = null     // { tab, category, search, catalog, stored, placed, max, bank, target }
    var music = null
    var view = null      // { renderer, scene, camera, controls, proxy }
    var ui = {}
    var posePending = false

    function post(path, body) {
        fetch('https://' + RESOURCE + '/builder/' + path, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {})
        }).catch(function () { /* in a browser outside FiveM there is no target */ })
    }

    function el(tag, cls, parent, text) {
        var node = document.createElement(tag)
        if (cls) node.className = cls
        if (parent) parent.appendChild(node)
        if (text !== undefined) node.textContent = text
        return node
    }

    function button(cls, label, parent, onClick) {
        var node = el('button', 'te-btn ' + cls, parent, label)
        node.type = 'button'
        node.addEventListener('click', onClick)
        // Buttons do not keep the focus: Enter and Delete belong to the piece in hand.
        node.addEventListener('mousedown', function (event) { event.preventDefault() })
        return node
    }

    function hint(parent, keys, text) {
        var span = el('span', '', parent)
        for (var i = 0; i < keys.length; i++) el('kbd', 'te-key', span, keys[i])
        span.appendChild(document.createTextNode(text))
    }

    // --------------------------------------------------------------- Handles

    function render() {
        if (view) view.renderer.render(view.scene, view.camera)
    }

    function resize() {
        if (!view) return
        view.renderer.setSize(window.innerWidth, window.innerHeight, false)
        view.camera.aspect = window.innerWidth / window.innerHeight
        view.camera.updateProjectionMatrix()
        render()
    }

    function sendPose() {
        posePending = false
        if (!view || !state || !state.target) return

        var p = view.proxy.position
        var r = view.proxy.rotation

        post('pose', { x: p.x, y: p.y, z: p.z, rx: r.x * DEG, ry: r.y * DEG, rz: r.z * DEG })
    }

    function buildView(canvas) {
        var renderer = new THREE.WebGLRenderer({ canvas: canvas, alpha: true, antialias: true })
        renderer.setClearColor(0x000000, 0)
        renderer.setPixelRatio(1)

        var scene = new THREE.Scene()
        var camera = new THREE.PerspectiveCamera(55, 16 / 9, 0.05, 2000)
        camera.up.set(0, 0, 1)

        // The game rotates in the order z, x, y. With the same order the three angles
        // here are the three angles there.
        var proxy = new THREE.Object3D()
        proxy.rotation.order = 'ZXY'
        scene.add(proxy)

        var controls = new THREE.TransformControls(camera, canvas)
        controls.setSize(0.8)
        controls.addEventListener('change', render)
        controls.addEventListener('objectChange', function () {
            // At most once per frame, however often the mouse reports.
            if (posePending) return
            posePending = true
            requestAnimationFrame(sendPose)
        })
        scene.add(controls)

        view = { renderer: renderer, scene: scene, camera: camera, controls: controls, proxy: proxy }

        // A click beside the handles goes to the world: if a piece stands there, Lua selects it.
        var down = null
        canvas.addEventListener('contextmenu', function (event) { event.preventDefault() })
        canvas.addEventListener('pointerdown', function (event) {
            down = (event.button === 0 && !controls.axis) ? { x: event.clientX, y: event.clientY } : null
        })
        canvas.addEventListener('pointerup', function (event) {
            if (!down || event.button !== 0) return

            var still = Math.abs(event.clientX - down.x) < 4 && Math.abs(event.clientY - down.y) < 4
            down = null
            if (!still) return

            post('pick', {
                x: event.clientX / window.innerWidth * 2 - 1,
                y: 1 - event.clientY / window.innerHeight * 2
            })
        })

        resize()
    }

    function setMode(mode) {
        if (!view) return

        view.controls.setMode(mode)
        // Moving follows the world axes, rotating the axes of the piece.
        view.controls.setSpace(mode === 'rotate' ? 'local' : 'world')

        ui.modeMove.classList.toggle('is-active', mode === 'translate')
        ui.modeTurn.classList.toggle('is-active', mode === 'rotate')
        render()
    }

    function setSnap(on) {
        if (!view) return
        view.controls.setTranslationSnap(on ? SNAP_MOVE : null)
        view.controls.setRotationSnap(on ? SNAP_TURN : null)
    }

    function setCam(data) {
        if (!view || !data) return

        var cam = view.camera
        cam.position.set(data.p[0], data.p[1], data.p[2])
        cam.lookAt(data.p[0] + data.f[0], data.p[1] + data.f[1], data.p[2] + data.f[2])

        if (cam.fov !== data.fov) {
            cam.fov = data.fov
            cam.updateProjectionMatrix()
        }

        cam.updateMatrixWorld()
        render()
    }

    // ----------------------------------------------------------------- Music

    // Without a file a calm pad of its own plays: four alternating chords, softly
    // swelling and fading, with single bright notes and reverb on top.
    function ambient(volume) {
        var Ctx = window.AudioContext || window.webkitAudioContext
        if (!Ctx) return null

        var ctx = new Ctx()
        var out = ctx.createGain()
        out.gain.value = 0
        out.connect(ctx.destination)

        var filter = ctx.createBiquadFilter()
        filter.type = 'lowpass'
        filter.frequency.value = 1500
        filter.connect(out)

        var echo = ctx.createDelay(1.5)
        var back = ctx.createGain()
        echo.delayTime.value = 0.46
        back.gain.value = 0.34
        echo.connect(back)
        back.connect(echo)
        echo.connect(filter)

        // Cmaj9, Am9, Fmaj9, G6/9 as pitches (MIDI)
        var CHORDS = [[48, 55, 59, 62, 64], [45, 52, 55, 59, 60], [41, 48, 52, 55, 57], [43, 50, 52, 57, 59]]
        var BAR = 7.5
        var step = 0
        var next = ctx.currentTime + 0.1

        function hz(note) { return 440 * Math.pow(2, (note - 69) / 12) }

        function voice(note, at, length, level, type, target) {
            var osc = ctx.createOscillator()
            var gain = ctx.createGain()
            osc.type = type
            osc.frequency.value = hz(note)
            osc.detune.value = (Math.random() - 0.5) * 14
            gain.gain.setValueAtTime(0, at)
            gain.gain.linearRampToValueAtTime(level, at + length * 0.35)
            gain.gain.linearRampToValueAtTime(0, at + length)
            osc.connect(gain)
            gain.connect(target)
            osc.start(at)
            osc.stop(at + length + 0.05)
        }

        function pluck(note, at) {
            var osc = ctx.createOscillator()
            var gain = ctx.createGain()
            osc.type = 'sine'
            osc.frequency.value = hz(note)
            gain.gain.setValueAtTime(0, at)
            gain.gain.linearRampToValueAtTime(0.11, at + 0.02)
            gain.gain.exponentialRampToValueAtTime(0.0008, at + 1.6)
            osc.connect(gain)
            gain.connect(filter)
            gain.connect(echo)
            osc.start(at)
            osc.stop(at + 1.7)
        }

        function schedule() {
            while (next < ctx.currentTime + 1.5) {
                var chord = CHORDS[step % CHORDS.length]

                for (var i = 0; i < chord.length; i++) {
                    voice(chord[i], next, BAR * 1.25, i === 0 ? 0.075 : 0.045, i === 0 ? 'sine' : 'triangle', filter)
                }

                // Six slots per bar, not every one is played.
                for (var n = 0; n < 6; n++) {
                    if (Math.random() < 0.62) {
                        pluck(chord[1 + Math.floor(Math.random() * (chord.length - 1))] + 24, next + n * BAR / 6 + Math.random() * 0.08)
                    }
                }

                next += BAR
                step++
            }
        }

        schedule()
        var timer = setInterval(schedule, 400)

        return {
            level: function (on) {
                if (ctx.state === 'suspended') ctx.resume()
                out.gain.cancelScheduledValues(ctx.currentTime)
                out.gain.linearRampToValueAtTime(on ? volume : 0, ctx.currentTime + 1.2)
            },
            stop: function () {
                clearInterval(timer)
                try { ctx.close() } catch (e) { /* already closed */ }
            }
        }
    }

    function fromFile(file, volume) {
        var audio = new Audio(file)
        audio.loop = true
        audio.volume = 0

        return {
            level: function (on) {
                audio.volume = on ? volume : 0
                if (on) audio.play().catch(function () { /* without a file it stays silent */ })
                else audio.pause()
            },
            stop: function () { audio.pause(); audio.src = '' }
        }
    }

    function muted() {
        try { return localStorage.getItem(MUTE_KEY) === '1' } catch (e) { return false }
    }

    function startMusic(cfg) {
        if (!cfg || cfg.enabled === false) return

        var volume = Math.max(0, Math.min(1, Number(cfg.volume) || 0.25))

        music = cfg.file ? fromFile(cfg.file, volume) : ambient(volume)
        if (music) music.level(!muted())
    }

    function toggleMusic() {
        var off = !muted()

        try { localStorage.setItem(MUTE_KEY, off ? '1' : '0') } catch (e) { /* then it only applies for now */ }

        if (music) music.level(!off)
        drawMusic(off)
    }

    function drawMusic(off) {
        if (!ui.music) return
        ui.music.innerHTML = '<svg viewBox="0 0 24 24">' + (off ? ICONS.mute : ICONS.note) + '</svg>'
        ui.music.setAttribute('aria-label', off ? t('builder.music_on') : t('builder.music_off'))
    }

    // ----------------------------------------------------------------- Shelf

    function money(amount) {
        var value = Math.floor(Number(amount) || 0)
        if (window.TEUI) return window.TEUI.fmt.money(value, { decimals: 0 })
        return new Intl.NumberFormat(window.TEI18n ? window.TEI18n.locale() : 'en-US', {
            style: 'currency', currency: 'USD', minimumFractionDigits: 0, maximumFractionDigits: 0
        }).format(value)
    }

    function art(parent, id) {
        var box = el('div', 'te-tile__art', parent)
        box.innerHTML = '<svg viewBox="0 0 24 24">' + (ICONS[id] || ICONS.box) + '</svg>'
        return box
    }

    // The catalogue tiles: the chosen category or, with a search word, matches from
    // all categories.
    function catalogRows() {
        var rows = []
        var word = state.search.trim().toLowerCase()

        state.catalog.forEach(function (category) {
            if (!word && category.id !== state.category) return

            category.items.forEach(function (item) {
                if (word && item.label.toLowerCase().indexOf(word) < 0) return
                rows.push({ category: category.id, item: item })
            })
        })

        return rows
    }

    function tile(parent, id, name, note, price, onClick) {
        var node = el('button', 'te-tile bb-tile', parent)
        node.type = 'button'
        node.addEventListener('click', onClick)
        node.addEventListener('mousedown', function (event) { event.preventDefault() })

        art(node, id)
        if (price !== null) el('span', 'te-tile__price', node, price)

        var body = el('div', 'te-tile__body', node)
        el('div', 'te-tile__name bb-tile__name', body, name)
        if (note) el('div', 'te-tile__note', body, note)

        return node
    }

    function categoryOf(model) {
        if (!state.byModel) {
            state.byModel = {}
            state.catalog.forEach(function (category) {
                category.items.forEach(function (item) { state.byModel[item.model] = category.id })
            })
        }

        return state.byModel[model]
    }

    function drawList() {
        var shelf = ui.shelf
        var tab = state.tab

        ui.tabs.forEach(function (button) { button.classList.toggle('is-active', button.dataset.tab === tab) })
        ui.tabs[1].textContent = t('builder.tab_stored') + ' ' + state.stored.reduce(function (sum, row) { return sum + row.count }, 0)
        ui.tabs[2].textContent = t('builder.tab_placed') + ' ' + state.placed.length + ' / ' + state.max

        ui.cats.hidden = tab !== 'catalog' || state.search.trim() !== ''
        ui.search.hidden = tab !== 'catalog'
        ui.catButtons.forEach(function (button) {
            button.classList.toggle('is-active', button.dataset.id === state.category)
        })

        shelf.innerHTML = ''
        shelf.scrollLeft = 0

        var full = state.placed.length >= state.max
        var count = 0

        if (tab === 'catalog') {
            catalogRows().slice(0, SHOWN).forEach(function (row) {
                var item = row.item
                var short = item.price > state.bank
                var node = tile(shelf, row.category, item.label, item.plant ? t('builder.needs_care') : '', money(item.price),
                    function () { post('take', { model: item.model, buy: true }) })

                if (short || full) {
                    node.classList.add('is-locked')
                    node.disabled = true
                    node.title = short ? t('builder.too_poor') : t('builder.full')
                }

                count++
            })
        } else if (tab === 'stored') {
            state.stored.forEach(function (row) {
                var node = tile(shelf, categoryOf(row.model), row.label, state.staff ? '' : t('builder.sale_brings', { amount: money(row.worth) }),
                    row.count + ' ×', function () { post('take', { model: row.model }) })

                if (full) { node.classList.add('is-locked'); node.disabled = true }

                // Selling without placing the piece first.
                var sell = button('te-btn--ghost te-btn--sm bb-tile__sell', state.staff ? t('builder.delete') : t('builder.sell'), shelf, function () {
                    post('sell', { model: row.model })
                })
                sell.style.gridRow = '2'
                node.style.gridRow = '1'
                count++
            })
        } else {
            state.placed.forEach(function (row) {
                var node = tile(shelf, categoryOf(row.model), row.label, '', null, function () { post('select', { id: row.id }) })
                if (state.target && !state.target.isNew && state.target.id === row.id) node.classList.add('is-selected')
                count++
            })
        }

        shelf.classList.toggle('bb-shelf--pairs', tab === 'stored')

        if (!count) {
            el('div', 'bb-empty', shelf, tab === 'catalog' ? t('builder.empty_catalog')
                : tab === 'stored' ? t('builder.empty_stored')
                : t('builder.empty_placed'))
        }
    }

    function drawBank() {
        ui.bank.textContent = money(state.bank)
    }

    function showValid(ok) {
        ui.state.classList.toggle('is-shown', !ok)
        ui.confirm.disabled = !ok
    }

    function setTarget(target) {
        state.target = target || null

        if (!target) {
            view.controls.detach()
            ui.dock.classList.remove('is-open')
        } else {
            var p = target.pose

            view.proxy.position.set(p[0], p[1], p[2])
            view.proxy.rotation.set(p[3] / DEG, p[4] / DEG, p[5] / DEG, 'ZXY')
            view.proxy.updateMatrixWorld()
            if (view.controls.object !== view.proxy) view.controls.attach(view.proxy)

            ui.name.textContent = target.label
            ui.cost.textContent = target.price ? money(target.price) : ''
            ui.cost.hidden = !target.price
            ui.confirm.textContent = target.price ? t('builder.buy_place') : (target.isNew ? t('builder.place') : t('builder.apply'))
            // What is not placed yet goes back with Cancel alone.
            ui.store.hidden = target.isNew
            ui.sell.hidden = target.isNew
            ui.sell.textContent = state.staff ? t('builder.delete') : t('builder.sell_for', { amount: money(target.worth) })
            ui.dock.classList.add('is-open')
            showValid(target.valid !== false)
        }

        if (state.tab === 'placed') drawList()
        render()
    }

    // ----------------------------------------------------------------- Layout

    function open(data) {
        root.innerHTML = ''
        ui = {}

        var canvas = el('canvas', 'bb-view', root)

        // Outside the plot categories come first, inside the house categories.
        var catalog = (Array.isArray(data.catalog) ? data.catalog : []).map(function (category) {
            // Without a plot only what belongs at the front door is left outside.
            if (!data.doorOnly) return category
            return { id: category.id, label: category.label, outdoor: category.outdoor,
                items: category.items.filter(function (item) { return item.camera === true }) }
        }).filter(function (category) { return category.items.length > 0 }).sort(function (a, b) {
            return (a.outdoor === !!data.outside ? 0 : 1) - (b.outdoor === !!data.outside ? 0 : 1)
        })

        var staff = data.staff === true

        state = {
            staff: staff, tab: staff ? 'placed' : 'catalog', category: catalog.length ? catalog[0].id : '', search: '', catalog: catalog,
            stored: data.stored || [], placed: data.placed || [], max: data.max || 0,
            bank: Number(data.bank) || 0, target: null
        }

        // The bar for the piece in hand.
        ui.dock = el('div', 'bb-dock', root)
        var dock = el('div', 'te-panel', ui.dock)
        var row = el('div', 'bb-dock__row', dock)

        ui.name = el('div', 'bb-dock__name', row)
        ui.cost = el('span', 'te-plate te-num', row)
        ui.state = el('span', 'te-status te-status--alert bb-dock__state', row)
        el('span', 'te-status__dot', ui.state)
        ui.state.appendChild(document.createTextNode(t('builder.outside')))

        var modes = el('div', 'te-segment', row)
        ui.modeMove = el('button', '', modes, t('builder.move'))
        ui.modeTurn = el('button', '', modes, t('builder.rotate'))
        ui.modeMove.type = ui.modeTurn.type = 'button'
        ui.modeMove.addEventListener('click', function () { setMode('translate') })
        ui.modeTurn.addEventListener('click', function () { setMode('rotate') })

        var actions = el('div', 'bb-dock__actions', row)
        ui.sell = button('te-btn--danger te-btn--sm', t('builder.sell'), actions, function () { post('sell') })
        ui.store = button('te-btn--secondary te-btn--sm', t('builder.store'), actions, function () { post('store') })
        button('te-btn--secondary te-btn--sm', t('common.cancel'), actions, function () { post('cancel') })
        ui.confirm = button('te-btn--primary te-btn--sm', t('builder.place'), actions, function () { post('confirm') })

        var keys = el('div', 'bb-dock__keys', dock)
        hint(keys, ['1'], t('builder.move'))
        hint(keys, ['2'], t('builder.rotate'))
        hint(keys, ['G'], t('builder.key_fetch'))
        hint(keys, ['B'], t('builder.key_ground'))
        hint(keys, [t('key.ctrl')], t('builder.key_snap'))
        hint(keys, ['Enter'], t('common.confirm'))
        hint(keys, [t('key.delete')], t('builder.store'))

        // The build shelf.
        var panel = el('div', 'te-panel bb-deck te-enter', root)

        var head = el('header', 'te-masthead', panel)
        el('span', 'te-masthead__scale', head).setAttribute('aria-hidden', 'true')

        var titles = el('div', 'te-masthead__titles', head)
        el('h1', 'te-h3 bb-title', titles, data.title || '')
        el('div', 'te-masthead__sub', titles, data.sub || '')

        var segment = el('div', 'te-segment bb-modes', head)
        ui.tabs = [['catalog', t('builder.tab_catalog')], ['stored', t('builder.tab_stored')], ['placed', t('builder.tab_placed')]].map(function (entry) {
            var node = el('button', '', segment, entry[1])
            node.type = 'button'
            node.dataset.tab = entry[0]
            node.addEventListener('click', function () { state.tab = entry[0]; drawList() })
            node.addEventListener('mousedown', function (event) { event.preventDefault() })
            node.hidden = staff && entry[0] === 'catalog'
            return node
        })

        ui.search = el('label', 'te-field bb-search', head)
        ui.search.innerHTML = window.TEIcons.get('search')
        var input = el('input', '', ui.search)
        input.type = 'text'
        input.placeholder = t('builder.search')
        input.maxLength = 40
        input.addEventListener('input', function () { state.search = input.value; drawList() })
        // While typing the camera stands still: W, A, S and D are letters then.
        input.addEventListener('focus', function () { post('typing', { on: true }) })
        input.addEventListener('blur', function () { post('typing', { on: false }) })
        ui.input = input

        var right = el('div', 'te-masthead__right', head)
        var funds = el('div', 'te-masthead__ctx', right)
        funds.hidden = staff
        el('span', 'te-label', funds, t('builder.account'))
        ui.bank = el('span', 'te-masthead__ctx-val te-num', funds)

        if (data.music && data.music.enabled !== false) {
            ui.music = button('te-btn--ghost te-btn--icon te-btn--sm', '', right, toggleMusic)
            drawMusic(muted())
        }

        var close = button('te-btn--ghost te-btn--icon te-btn--sm', '', right, function () { post('close') })
        close.setAttribute('aria-label', t('common.close'))
        close.innerHTML = window.TEIcons.get('close')

        ui.cats = el('div', 'te-tabs bb-cats', panel)
        ui.catButtons = catalog.map(function (category) {
            var node = el('button', 'te-tab bb-cat', ui.cats)
            node.type = 'button'
            node.dataset.id = category.id
            node.innerHTML = '<svg viewBox="0 0 24 24">' + (ICONS[category.id] || ICONS.box) + '</svg>'
            node.appendChild(document.createTextNode(category.label))
            node.addEventListener('click', function () { state.category = category.id; drawList() })
            node.addEventListener('mousedown', function (event) { event.preventDefault() })
            return node
        })

        ui.shelf = el('div', 'bb-shelf', panel)

        // The mouse wheel scrolls sideways through shelf and categories.
        ;[ui.shelf, ui.cats].forEach(function (strip) {
            strip.addEventListener('wheel', function (event) {
                if (event.deltaY === 0) return
                strip.scrollLeft += event.deltaY
                event.preventDefault()
            }, { passive: false })
        })

        var foot = el('div', 'bb-foot', panel)
        hint(foot, ['W', 'A', 'S', 'D'], t('builder.key_fly'))
        hint(foot, ['Q', 'E'], t('builder.key_updown'))
        hint(foot, [t('key.right_mouse')], t('builder.key_look'))
        hint(foot, ['Shift'], t('builder.key_fast'))
        hint(foot, [t('key.click')], t('builder.key_pick'))
        hint(foot, ['Esc'], t('common.quit'))

        root.classList.add('is-open')
        buildView(canvas)
        setMode('translate')
        drawBank()
        drawList()
        startMusic(data.music)

        requestAnimationFrame(function () {
            requestAnimationFrame(function () { panel.classList.add('te-enter--in') })
        })
    }

    function close() {
        if (view) {
            view.controls.detach()
            view.controls.dispose()
            view.renderer.dispose()
        }

        if (music) music.stop()

        music = null
        view = null
        state = null
        ui = {}
        root.classList.remove('is-open')
        root.innerHTML = ''
    }

    function covered() {
        for (var i = 0; i < ABOVE.length; i++) {
            var other = document.getElementById(ABOVE[i])
            if (other && other.classList.contains('is-open')) return true
        }
        return false
    }

    window.addEventListener('message', function (event) {
        var msg = event.data
        if (!msg || typeof msg.action !== 'string' || msg.action.indexOf('builder:') !== 0) return

        if (msg.action === 'builder:open') return open(msg.data || {})
        if (!state) return

        switch (msg.action) {
            case 'builder:close': return close()
            case 'builder:cam': return setCam(msg.data)
            case 'builder:target': return setTarget(msg.data)
            case 'builder:valid': return showValid(msg.data === true)
            case 'builder:stock':
                state.stored = msg.data.stored || []
                state.placed = msg.data.placed || []
                state.max = msg.data.max || state.max
                state.bank = Number(msg.data.bank) || 0
                drawBank()
                return drawList()
        }
    })

    window.addEventListener('keydown', function (event) {
        if (!state || covered()) return

        // In the search field keys are letters; Esc only leaves the field.
        if (document.activeElement === ui.input) {
            if (event.key === 'Escape') { event.preventDefault(); ui.input.blur() }
            return
        }

        if (event.key === 'Control') return setSnap(true)
        if (event.repeat) return

        var key = event.key.length === 1 ? event.key.toLowerCase() : event.key

        if (key === 'Escape') {
            event.preventDefault()
            return post(state.target ? 'cancel' : 'close')
        }

        if (!state.target) return

        switch (key) {
            case '1': return setMode('translate')
            case '2': return setMode('rotate')
            case 'g': return post('fetch')
            case 'b': return post('ground')
            case 'Enter': if (!ui.confirm.disabled) post('confirm'); return
            case 'Delete': return post('store')
        }
    })

    window.addEventListener('keyup', function (event) {
        if (state && event.key === 'Control') setSnap(false)
    })

    window.addEventListener('resize', resize)
})()
