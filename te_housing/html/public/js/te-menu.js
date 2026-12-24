/*
 * List menu for te_housing.
 *
 * A narrow panel at the right edge of the screen, not full screen: the player should
 * still see the world behind it. It draws what Lua sends; what a click means only
 * client/core/menu.lua knows. The menu therefore never closes by itself - after a
 * choice Lua redraws or closes it.
 *
 * Lua -> NUI:  { action: 'teMenu:open',  data: { id, title, depth, options: [
 *                  { label, description, icon, arrow, disabled, static, value, section } ] } }
 *              value stands at the right of the row; a row with section is a
 *              subheading and carries only that text.
 *              { action: 'teMenu:close' }
 * NUI -> Lua:  POST housing/menuSelect  { id, index }   index counts from 1
 *              POST housing/menuBack    { id }
 *
 * An open with the same id is a redraw: selection and scroll position stay.
 * Another id starts at the top.
 */
(function () {
    'use strict'

    var RESOURCE = (typeof GetParentResourceName === 'function')
        ? GetParentResourceName()
        : 'te_housing'

    function t(key, params) {
        return window.TEI18n ? window.TEI18n.t(key, params) : key
    }

    // While one of these is open, the keys belong to it and not to the menu below.
    var ABOVE = ['te-input']

    // Line drawings on the grid of the design system: 24 viewbox, currentColor. The
    // names are Lucide's because Lua sends them that way. Unknown names draw nothing.
    // Icon names the Lua side sends, on the shared set (te-ui/te-icons.js). Any other
    // name of that set (or a Font Awesome name it knows) works as well.
    var ALIASES = {
        Check: 'check',
        X: 'close',
        ArrowLeft: 'left',
        ChevronRight: 'right',
        Circle: 'dot',
        Plus: 'plus',
        Minus: 'minus'
    }
    // Not in the shared set.
    var OWN = {
        RotateCcw: '<svg viewBox="0 0 24 24"><path d="M4 12a8 8 0 1 0 2.6-5.9L4 8.5"/><path d="M4 4v4.5h4.5"/></svg>'
    }

    function iconSvg(name) {
        if (typeof name !== 'string' || name === '') return ''
        if (OWN[name]) return OWN[name]
        var icons = window.TEIcons
        if (!icons) return ''
        var id = ALIASES[name] || (icons.has(name) ? name : icons.resolve(name))
        return id ? icons.get(id) : ''
    }

    var root = document.getElementById('te-menu')
    if (!root) {
        root = document.createElement('div')
        root.id = 'te-menu'
        document.body.appendChild(root)
    }
    root.className = 'te'

    var style = document.createElement('style')
    style.textContent = [
        // The wrapper takes no clicks, only the panel does: left of it the interface
        // underneath stays usable.
        '#te-menu{position:fixed;top:0;right:0;bottom:0;left:0;z-index:99990;display:none;',
        'align-items:center;justify-content:flex-end;padding:var(--te-s6);pointer-events:none;',
        'font-family:var(--te-font);font-size:var(--te-t-body);line-height:var(--te-lh-body);',
        'color:var(--te-fg);user-select:none}',
        '#te-menu.is-open{display:flex}',
        '#te-menu .tem-panel{width:22.5rem;max-height:72vh;pointer-events:auto}',
        '#te-menu .tem-title{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
        '#te-menu .te-masthead__titles{flex:1 1 auto}',
        '#te-menu .tem-list{flex:1 1 auto;min-height:0;overflow-x:hidden;overflow-y:auto}',
        '#te-menu .tem-row{flex-shrink:0;width:100%}',
        '#te-menu .tem-row .te-item__title{white-space:normal}',
        // Display only: not clickable, but not greyed out either.
        '#te-menu .tem-row--static{cursor:default}',
        '#te-menu .tem-row--static:hover{background:none}',
        '#te-menu .tem-desc{margin-top:3px;font-size:var(--te-t-meta);line-height:1.4;',
        'color:var(--te-fg-3);overflow-wrap:break-word}',
        '#te-menu .tem-icon,#te-menu .tem-arrow{display:flex;flex-shrink:0;width:1rem;height:1rem}',
        '#te-menu .tem-icon{color:var(--te-fg-3)}',
        '#te-menu .tem-arrow{color:var(--te-fg-4)}',
        '#te-menu .is-selected .tem-icon{color:var(--te-fg)}',
        '#te-menu .is-selected .tem-arrow{color:var(--te-fg-2)}',
        '#te-menu svg{display:block;width:100%;height:100%;fill:none;stroke:currentColor;',
        'stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}',
        '#te-menu .te-btn svg{width:14px;height:14px}',
        // Subheading: structures long lists, is not a row to choose itself.
        '#te-menu .tem-section{flex-shrink:0;padding:var(--te-s3) 13px 5px;font-size:var(--te-t-caps);',
        'font-weight:var(--te-w-label);letter-spacing:.08em;text-transform:uppercase;color:var(--te-fg-4)}',
        '#te-menu .tem-section:first-child{padding-top:5px}',
        '#te-menu .tem-value{flex-shrink:0;max-width:11rem;font-size:var(--te-t-meta);color:var(--te-fg-3);',
        'white-space:nowrap;overflow:hidden;text-overflow:ellipsis;text-align:right}',
        '#te-menu .is-selected .tem-value{color:var(--te-fg-2)}',
        '#te-menu .tem-empty{padding:var(--te-s4) 13px;font-size:var(--te-t-meta);color:var(--te-fg-3)}',
        '#te-menu .tem-foot{display:flex;flex-shrink:0;flex-wrap:wrap;align-items:center;',
        'gap:var(--te-s2) var(--te-s3);padding:10px var(--te-pad-panel);',
        'border-top:1px solid var(--te-line-soft);background:var(--te-rail);',
        'font-size:var(--te-t-meta);color:var(--te-fg-3)}',
        '#te-menu .tem-foot span{display:inline-flex;align-items:center;gap:6px}'
    ].join('')
    document.head.appendChild(style)

    // Open menu: { id, options, selected, icons }. selected is the highlighted row,
    // counted from 0, or -1 when no row can be chosen.
    var current = null
    var list = null
    var rows = []
    var mouseX = -1
    var mouseY = -1

    function post(path, body) {
        fetch('https://' + RESOURCE + '/' + path, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body)
        }).catch(function () { /* in a browser outside FiveM there is no target */ })
    }

    function el(tag, cls, parent) {
        var node = document.createElement(tag)
        if (cls) node.className = cls
        if (parent) parent.appendChild(node)
        return node
    }

    // Texts go into innerHTML here, so they are escaped first.
    function escape(text) {
        return String(text).replace(/[&<>"']/g, function (c) {
            return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
        })
    }

    function icon(name, cls, parent) {
        var svg = iconSvg(name)
        if (!svg) return null

        var box = el('span', cls, parent)
        box.setAttribute('aria-hidden', 'true')
        box.innerHTML = svg
        return box
    }

    function selectable(index) {
        var option = current && current.options[index]
        return !!option && !option.disabled && !option.static && !option.section
    }

    // Next selectable row from start in direction step, or -1.
    function seek(start, step) {
        for (var i = start; i >= 0 && i < current.options.length; i += step) {
            if (selectable(i)) return i
        }
        return -1
    }

    function mark(index, reveal) {
        if (!current || index === current.selected) return

        var old = rows[current.selected]
        if (old) {
            old.classList.remove('is-selected')
            old.setAttribute('aria-selected', 'false')
        }

        current.selected = index

        var row = rows[index]
        if (!row) return

        row.classList.add('is-selected')
        row.setAttribute('aria-selected', 'true')

        // Only follow for keyboard use. Under the mouse the list would otherwise slide
        // away beneath the pointer.
        if (reveal) {
            var top = row.getBoundingClientRect().top - list.getBoundingClientRect().top + list.scrollTop
            if (top < list.scrollTop) list.scrollTop = top - 7
            else if (top + row.offsetHeight > list.scrollTop + list.clientHeight) {
                list.scrollTop = top + row.offsetHeight - list.clientHeight + 7
            }
        }
    }

    function choose(index) {
        if (!current || !selectable(index)) return
        post('housing/menuSelect', { id: current.id, index: index + 1 })
    }

    function back() {
        if (!current) return
        post('housing/menuBack', { id: current.id })
    }

    function buildRow(option, index) {
        if (option.section) {
            var head = el('div', 'tem-section', list)
            head.textContent = option.section
            return head
        }

        var cls = 'te-item tem-row'
        if (option.static) cls += ' tem-row--static'
        else if (option.disabled) cls += ' is-disabled'

        var row = el('div', cls, list)
        row.setAttribute('role', 'option')
        row.setAttribute('aria-selected', 'false')
        if (option.disabled && !option.static) row.setAttribute('aria-disabled', 'true')

        // If any row carries an icon, all get the column for it: otherwise the text
        // edge jumps from row to row.
        if (!icon(option.icon, 'tem-icon', row) && current.icons) el('span', 'tem-icon', row)

        var main = el('div', 'te-item__main', row)
        el('div', 'te-item__title', main).textContent = option.label || ''
        if (option.description) el('div', 'tem-desc', main).textContent = option.description

        if (option.value) el('span', 'tem-value', row).textContent = option.value

        if (option.arrow) icon('ChevronRight', 'tem-arrow', row)

        if (selectable(index)) {
            row.addEventListener('click', function () { choose(index) })
            row.addEventListener('mousemove', function (event) {
                // When the list scrolls under a resting pointer, the browser still
                // reports a move. That one does not count.
                if (event.clientX === mouseX && event.clientY === mouseY) return
                mouseX = event.clientX
                mouseY = event.clientY
                mark(index, false)
            })
        }

        return row
    }

    function open(data) {
        var redraw = !!current && current.id === data.id
        var selected = redraw ? current.selected : -1
        var scroll = (redraw && list) ? list.scrollTop : 0
        var depth = Number(data.depth) || 1

        current = {
            id: data.id,
            options: Array.isArray(data.options) ? data.options : [],
            selected: -1,
            icons: false
        }

        for (var o = 0; o < current.options.length; o++) {
            if (current.options[o] && iconSvg(current.options[o].icon)) current.icons = true
        }

        root.innerHTML = ''
        rows = []

        var panel = el('div', 'te-panel tem-panel', root)

        var head = el('header', 'te-masthead', panel)
        el('span', 'te-masthead__scale', head).setAttribute('aria-hidden', 'true')

        // Deeper in the stack the button leads one level back and therefore stands
        // before the title; on the top level the same path closes the menu.
        var button = el('button', 'te-btn te-btn--ghost te-btn--icon te-btn--sm')
        button.type = 'button'
        button.setAttribute('aria-label', depth > 1 ? t('common.back') : t('common.close'))
        button.innerHTML = iconSvg(depth > 1 ? 'ArrowLeft' : 'X')
        button.addEventListener('click', back)
        // The button must not keep the keyboard focus, or Enter would trigger it
        // instead of the highlighted row.
        button.addEventListener('mousedown', function (event) { event.preventDefault() })

        if (depth > 1) head.appendChild(button)

        var titles = el('div', 'te-masthead__titles', head)
        el('h1', 'te-h3 tem-title', titles).textContent = data.title || ''

        if (depth <= 1) el('div', 'te-masthead__right', head).appendChild(button)

        list = el('div', 'te-list tem-list', panel)
        list.setAttribute('role', 'listbox')

        for (var i = 0; i < current.options.length; i++) {
            rows.push(buildRow(current.options[i] || {}, i))
        }

        if (!rows.length) el('div', 'tem-empty', list).textContent = t('menu.empty')

        var foot = el('div', 'tem-foot', panel)
        foot.innerHTML = '<span><kbd class="te-key">↑</kbd><kbd class="te-key">↓</kbd>' + escape(t('menu.choose')) + '</span>'
            + '<span><kbd class="te-key">Enter</kbd>' + escape(t('menu.open')) + '</span>'
            + '<span><kbd class="te-key">Esc</kbd>' + escape(depth > 1 ? t('common.back') : t('common.close')) + '</span>'

        if (redraw) {
            root.classList.add('is-open')
        } else {
            // Only a short fade, no movement: the menu opens often.
            panel.classList.add('te-enter')
            root.classList.add('is-open')
            requestAnimationFrame(function () {
                requestAnimationFrame(function () { panel.classList.add('te-enter--in') })
            })
        }

        // After a redraw the old row may be disabled or gone: then the next selectable
        // one below, otherwise the one above.
        var target = -1
        if (redraw && selected >= 0) {
            var from = Math.min(selected, current.options.length - 1)
            target = seek(from, 1)
            if (target < 0) target = seek(from, -1)
        } else {
            target = seek(0, 1)
        }

        list.scrollTop = scroll
        if (target >= 0) mark(target, !redraw)
    }

    function close() {
        current = null
        list = null
        rows = []
        root.classList.remove('is-open')
        root.innerHTML = ''
    }

    function covered() {
        for (var i = 0; i < ABOVE.length; i++) {
            var node = document.getElementById(ABOVE[i])
            if (node && node.classList.contains('is-open')) return true
        }
        return false
    }

    window.addEventListener('message', function (event) {
        var data = event.data
        if (!data) return

        if (data.action === 'teMenu:open' && data.data) open(data.data)
        else if (data.action === 'teMenu:close') close()
    })

    window.addEventListener('keydown', function (event) {
        if (!current || covered()) return

        var tag = event.target && event.target.tagName
        if (tag === 'INPUT' || tag === 'TEXTAREA') return

        var key = event.key

        if (key === 'Escape' || key === 'Backspace') {
            event.preventDefault()
            if (!event.repeat) back()
            return
        }

        if (key === 'Enter') {
            event.preventDefault()
            if (!event.repeat) choose(current.selected)
            return
        }

        if (key === 'ArrowDown' || key === 'ArrowUp') {
            event.preventDefault()

            var step = key === 'ArrowDown' ? 1 : -1
            var next = current.selected < 0
                ? seek(step > 0 ? 0 : current.options.length - 1, step)
                : seek(current.selected + step, step)

            if (next >= 0) mark(next, true)
        }
    // In the capture phase: this way the check for an overlay above runs before its
    // own key handler closes it - otherwise the same key would reach both.
    }, true)
}())
