/*
 * Creator for te_housing: create a new house.
 *
 * One large window with everything at a glance, in three columns: basics, location at
 * the house, interior. To set a spot in the world, click it. Lua then takes the focus
 * from the page and sends 'creator:mini': the window shrinks to a bar at the bottom
 * edge until the spot is set with Enter. The keys pressed meanwhile are read by the
 * game, not by this page.
 *
 * Lua -> NUI:  creator:open  { lists: { empty, furnished, flats }, risks, + everything from state }
 *              creator:state { houseId, risk, image, enter, garage, plot, interior,
 *                              needsPoints, points, missing }
 *              creator:mini  { label, list, count }
 *              creator:full
 *              creator:close
 * NUI -> Lua:  POST creator/field { name, value }, creator/interior { kind, id },
 *              creator/capture { field }, creator/remove { field }, creator/plot, creator/walk,
 *              creator/submit, creator/reset, creator/close
 */
(function () {
    'use strict'

    var RESOURCE = (typeof GetParentResourceName === 'function')
        ? GetParentResourceName()
        : 'te_housing'

    function t(key, params) {
        return window.TEI18n ? window.TEI18n.t(key, params) : key
    }

    var root = document.getElementById('te-creator')
    if (!root) {
        root = document.createElement('div')
        root.id = 'te-creator'
        document.body.appendChild(root)
    }
    root.className = 'te'

    // The sales menu shows the picture 400 to 800 pixels wide, depending on the screen.
    var MIN_IMAGE_WIDTH = 800

    var state = null     // the draft as Lua last sent it
    var lists = null
    var risks = []
    var ui = {}

    function post(path, body) {
        fetch('https://' + RESOURCE + '/creator/' + path, {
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
        return node
    }

    function input(parent, placeholder, numeric, onCommit) {
        var box = el('label', 'te-field' + (numeric ? ' te-field--num' : ''), parent)
        var node = el('input', '', box)
        node.type = 'text'
        node.placeholder = placeholder
        node.maxLength = numeric ? 9 : 250
        // Reported while typing, shortly after the last key press: whoever closes the
        // window without leaving the field loses nothing that way. final says the field
        // was left - only then is an error message worth it.
        var timer = null
        node.addEventListener('input', function () {
            clearTimeout(timer)
            timer = setTimeout(function () { onCommit(node.value.trim(), false) }, 250)
        })
        node.addEventListener('change', function () {
            clearTimeout(timer)
            onCommit(node.value.trim(), true)
        })
        node.addEventListener('keydown', function (event) {
            if (event.key === 'Enter') node.blur()
        })
        return node
    }

    // A spot in the world. Returns the nodes that change with the state.
    function spot(parent, field, name, note, opts) {
        opts = opts || {}

        var row = el('div', 'cr-spot', parent)
        var main = el('div', 'cr-spot__main', row)
        el('div', 'cr-spot__name', main, name)

        var actions = el('div', 'cr-spot__actions', row)

        // The note stands below the row and not beside the buttons: there it would be
        // a narrow column of single words.
        if (note) el('div', 'cr-spot__note', row, note)
        var parts = { row: row }

        if (opts.list) {
            parts.count = el('span', 'cr-count te-num', actions, '0')
            parts.remove = button('te-btn--ghost te-btn--sm', t('creator.remove_last'), actions, function () { post('remove', { field: field }) })
            parts.set = button('te-btn--secondary te-btn--sm', t('creator.add'), actions, function () { post('capture', { field: field }) })
        } else {
            parts.status = el('span', 'te-status', actions)
            parts.dot = el('span', 'te-status__dot', parts.status)
            parts.text = document.createTextNode('')
            parts.status.appendChild(parts.text)

            if (opts.removable) {
                parts.remove = button('te-btn--ghost te-btn--sm', t('creator.remove'), actions, function () { post('remove', { field: field }) })
            }

            parts.set = button('te-btn--secondary te-btn--sm', t('creator.set'), actions, opts.onSet || function () { post('capture', { field: field }) })
        }

        parts.optional = opts.optional === true
        return parts
    }

    // State of a single spot: set, missing (required) or none (optional).
    function paint(parts, set, text) {
        parts.status.className = 'te-status' + (set ? ' te-status--ok' : (parts.optional ? '' : ' te-status--warn'))
        parts.row.classList.toggle('is-set', !!set)
        parts.text.nodeValue = text || (set ? t('creator.state_set') : (parts.optional ? t('creator.state_none') : t('creator.state_missing')))
        parts.set.textContent = set ? t('creator.set_again') : t('creator.set')
        if (parts.remove) parts.remove.hidden = !set
    }

    function drawList() {
        var list = ui.list
        var current = state.interior
        list.innerHTML = ''

        function group(title, entries, kind) {
            el('div', 'cr-list__head', list, title)

            entries.forEach(function (entry) {
                var id = entry.id || entry
                var row = el('div', 'te-item', list)
                var main = el('div', 'te-item__main', row)
                el('div', 'te-item__title', main, entry.label || id)

                var chosen = current && current.id === id && !current.custom
                    && (kind === 'shell') === (current.auto === true)

                if (chosen) row.classList.add('is-selected')
                row.addEventListener('click', function () { post('interior', { kind: kind, id: id }) })
            })
        }

        group(t('creator.list_empty'), lists.empty, 'shell')
        group(t('creator.list_furnished'), lists.furnished, 'shell')
        group(t('creator.list_flats'), lists.flats, 'flat')
    }

    function draw() {
        var s = state
        var p = s.points

        // Only touch fields nobody is typing in right now.
        if (document.activeElement !== ui.houseId) ui.houseId.value = s.houseId ? String(s.houseId) : ''
        if (document.activeElement !== ui.image) ui.image.value = s.image || ''

        if (ui.preview.dataset.url !== (s.image || '')) {
            ui.preview.dataset.url = s.image || ''
            ui.preview.hidden = true
            ui.previewNote.textContent = ''
            if (s.image) ui.preview.src = s.image
            else ui.preview.removeAttribute('src')
        }
        if (document.activeElement !== ui.shellRot) ui.shellRot.value = p.shellRot

        ui.risks.forEach(function (node) { node.classList.toggle('is-active', node.dataset.value === s.risk) })

        paint(ui.enter, s.enter)
        paint(ui.garage, s.garage)
        paint(ui.plot, s.plot > 0, s.plot > 0 ? t('creator.corners', { count: s.plot }) : t('creator.state_none'))
        ui.plot.set.textContent = s.plot > 0 ? t('creator.change') : t('creator.walk_border')

        drawList()

        var own = s.interior && s.interior.custom
        ui.ownNote.textContent = own
            ? (s.interior.shell ? t('creator.chosen_own_shell', { name: s.interior.id }) : t('creator.chosen_own_flat', { name: s.interior.id }))
            : (s.interior ? t('creator.chosen', { name: s.interior.label }) : t('creator.none_chosen'))

        ui.pointsBox.hidden = !s.needsPoints
        ui.noPoints.hidden = s.needsPoints || !s.interior
        ui.noPoints.textContent = s.interior && s.interior.auto
            ? t('creator.shell_points')
            : ''
        ui.walk.hidden = !(s.interior && s.interior.auto)

        if (s.needsPoints) {
            paint(ui.door, p.door)
            paint(ui.wardrobe, p.wardrobe)
            paint(ui.menu, p.menu)
            paint(ui.power, p.power)
            ui.shellSpawn.row.hidden = !(s.interior && s.interior.shell)
            ui.shellRotRow.hidden = !(s.interior && s.interior.shell)
            paint(ui.shellSpawn, p.shell_spawn)

            ui.robbery.count.textContent = String(p.robbery)
            ui.robbery.remove.hidden = p.robbery === 0
            ui.damage.count.textContent = String(p.damage)
            ui.damage.remove.hidden = p.damage === 0
        }

        var missing = s.missing || []
        ui.badge.className = 'te-status' + (missing.length ? ' te-status--warn' : ' te-status--ok')
        ui.badgeText.nodeValue = missing.length ? (missing.length === 1 ? t('creator.missing_one') : t('creator.missing_many', { count: missing.length })) : t('creator.ready')
        ui.note.textContent = missing.length ? t('creator.open_items', { list: missing.join(', ') }) : t('creator.all_set')
        ui.submit.disabled = missing.length > 0
    }

    function open(data) {
        lists = data.lists || { empty: [], furnished: [], flats: [] }
        risks = data.risks || []
        state = data
        ui = {}

        root.innerHTML = ''
        root.classList.remove('is-mini')

        var panel = el('div', 'te-panel cr-panel te-enter', root)

        var head = el('header', 'te-masthead', panel)
        el('span', 'te-masthead__scale', head).setAttribute('aria-hidden', 'true')
        var titles = el('div', 'te-masthead__titles', head)
        el('h1', 'te-h3', titles, t('creator.title'))
        el('div', 'te-masthead__sub', titles, t('creator.sub'))

        var right = el('div', 'te-masthead__right', head)
        ui.badge = el('span', 'te-status', right)
        el('span', 'te-status__dot', ui.badge)
        ui.badgeText = document.createTextNode('')
        ui.badge.appendChild(ui.badgeText)

        var close = button('te-btn--ghost te-btn--icon te-btn--sm', '', right, function () { post('close') })
        close.setAttribute('aria-label', t('common.close'))
        close.innerHTML = window.TEIcons.get('close')

        var body = el('div', 'cr-body', panel)

        // ---- Basics
        var base = el('section', 'cr-col', body)
        el('div', 'cr-kicker', base, t('creator.basics'))

        var f1 = el('div', 'cr-field', base)
        el('span', 'te-label', f1, t('creator.house_number'))
        ui.houseId = input(f1, t('creator.house_number_hint'), true, function (value, final) { post('field', { name: 'house_id', value: value, final: final }) })

        var f2 = el('div', 'cr-field', base)
        el('span', 'te-label', f2, t('creator.risk'))
        var segment = el('div', 'te-segment', f2)
        ui.risks = risks.map(function (risk) {
            var node = el('button', '', segment, risk.label)
            node.type = 'button'
            node.dataset.value = risk.value
            node.addEventListener('click', function () { post('field', { name: 'risk', value: risk.value }) })
            return node
        })
        el('span', 'cr-hint', f2, t('creator.risk_hint'))

        var f3 = el('div', 'cr-field', base)
        el('span', 'te-label', f3, t('creator.image'))
        ui.image = input(f3, 'https://...', false, function (value, final) { post('field', { name: 'image', value: value, final: final }) })
        el('span', 'cr-hint', f3, t('creator.image_hint'))

        // Preview with the true size: a small picture looks sharp behind its link and
        // still turns blurry in the sales menu, because it is enlarged there.
        ui.preview = el('img', 'cr-preview', f3)
        ui.preview.alt = ''
        ui.previewNote = el('span', 'cr-hint', f3)
        ui.preview.addEventListener('load', function () {
            var w = ui.preview.naturalWidth
            var h = ui.preview.naturalHeight

            ui.preview.hidden = false
            ui.previewNote.className = 'cr-hint' + (w < MIN_IMAGE_WIDTH ? ' cr-hint--warn' : '')
            ui.previewNote.textContent = w < MIN_IMAGE_WIDTH
                ? t('creator.image_small', { w: w, h: h, min: MIN_IMAGE_WIDTH })
                : t('creator.image_size', { w: w, h: h })
        })
        ui.preview.addEventListener('error', function () {
            ui.preview.hidden = true
            ui.previewNote.className = 'cr-hint cr-hint--warn'
            ui.previewNote.textContent = ui.preview.dataset.url ? t('creator.image_error') : ''
        })

        // ---- Location
        var place = el('section', 'cr-col', body)
        el('div', 'cr-kicker', place, t('creator.location'))
        ui.enter = spot(place, 'enter', t('creator.entrance'), t('creator.entrance_hint'))
        ui.garage = spot(place, 'garage', t('creator.garage'), t('creator.garage_hint'), { optional: true, removable: true })
        ui.plot = spot(place, 'plot', t('creator.plot'), t('creator.plot_hint'),
            { optional: true, removable: true, onSet: function () { post('plot') } })

        // ---- Interior
        var inner = el('section', 'cr-col', body)
        el('div', 'cr-kicker', inner, t('creator.interior'))
        ui.list = el('div', 'cr-list', inner)
        ui.ownNote = el('span', 'cr-hint', inner)

        var own = el('div', 'cr-own', inner)
        var ownName = input(own, t('creator.own_hint'), false, function () {})
        button('te-btn--secondary te-btn--sm', t('creator.as_flat'), own, function () {
            if (ownName.value.trim()) post('interior', { kind: 'customFlat', id: ownName.value.trim() })
        })
        button('te-btn--secondary te-btn--sm', t('creator.as_shell'), own, function () {
            if (ownName.value.trim()) post('interior', { kind: 'customShell', id: ownName.value.trim() })
        })

        ui.noPoints = el('span', 'cr-hint', inner)

        // A shell from the list can be walked right away: Lua puts the agent inside,
        // they set its points there, and afterwards this window is back.
        ui.walk = button('te-btn--secondary te-btn--sm', t('creator.walk_shell'), inner, function () { post('walk') })

        ui.pointsBox = el('div', 'cr-points', inner)
        el('div', 'cr-kicker cr-kicker--gap', ui.pointsBox, t('creator.points'))
        ui.door = spot(ui.pointsBox, 'door', t('creator.exit'))
        ui.wardrobe = spot(ui.pointsBox, 'wardrobe', t('creator.wardrobe'))
        ui.menu = spot(ui.pointsBox, 'menu', t('creator.house_menu'))
        ui.shellSpawn = spot(ui.pointsBox, 'shell_spawn', t('creator.shell_spawn'))

        ui.shellRotRow = el('div', 'cr-field', ui.pointsBox)
        el('span', 'te-label', ui.shellRotRow, t('creator.shell_rot'))
        ui.shellRot = input(ui.shellRotRow, '0, 0, 0', false, function (value, final) { post('field', { name: 'shell_rot', value: value, final: final }) })

        ui.power = spot(ui.pointsBox, 'power', t('creator.power'), '', { optional: true, removable: true })
        ui.robbery = spot(ui.pointsBox, 'robbery', t('creator.robbery'), '', { list: true })
        ui.damage = spot(ui.pointsBox, 'damage', t('creator.damage'), '', { list: true })

        // ---- Footer
        var foot = el('div', 'cr-foot', panel)
        button('te-btn--ghost te-btn--sm', t('creator.reset'), foot, function () { post('reset') })
        ui.note = el('span', 'cr-foot__note', foot)
        ui.submit = button('te-btn--primary', t('creator.submit'), foot, function () { post('submit') })

        // ---- Bar
        var mini = el('div', 'cr-mini', root)
        var bar = el('div', 'te-panel', mini)
        var row = el('div', 'cr-mini__row', bar)
        ui.miniName = el('span', 'cr-mini__name', row)
        ui.miniKeys = el('span', 'cr-mini__keys', row)

        root.classList.add('is-open')
        draw()

        requestAnimationFrame(function () {
            requestAnimationFrame(function () { panel.classList.add('te-enter--in') })
        })
    }

    function mini(data) {
        if (!state) return

        ui.miniName.textContent = data.list
            ? t('creator.mini_set_nth', { label: data.label, n: (data.count || 0) + 1 })
            : t('creator.mini_set', { label: data.label })

        ui.miniKeys.innerHTML = ''

        function hint(key, text) {
            var span = el('span', '', ui.miniKeys)
            el('kbd', 'te-key', span, key)
            span.appendChild(document.createTextNode(text))
        }

        hint('Enter', data.list ? t('creator.add_here') : t('creator.set_here'))
        hint('Backspace', data.list ? t('creator.done') : t('common.cancel'))

        root.classList.add('is-mini')
    }

    function close() {
        state = null
        ui = {}
        root.classList.remove('is-open', 'is-mini')
        root.innerHTML = ''
    }

    window.addEventListener('message', function (event) {
        var msg = event.data
        if (!msg || typeof msg.action !== 'string' || msg.action.indexOf('creator:') !== 0) return

        if (msg.action === 'creator:open') return open(msg.data || {})
        if (!state) return

        switch (msg.action) {
            case 'creator:state':
                msg.data.lists = lists
                state = msg.data
                return draw()
            case 'creator:mini': return mini(msg.data || {})
            case 'creator:full': return root.classList.remove('is-mini')
            case 'creator:close': return close()
        }
    })

    window.addEventListener('keydown', function (event) {
        if (!state || root.classList.contains('is-mini')) return
        if (event.key !== 'Escape') return

        var tag = event.target && event.target.tagName
        if (tag === 'INPUT') return event.target.blur()

        event.preventDefault()
        post('close')
    })
})()
