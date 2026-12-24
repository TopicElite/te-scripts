/*
 * Overlay on top of the picture of a surveillance camera.
 *
 * Display only: panning, zooming and leaving happen in the game (client/furniture/camera.lua),
 * the page has no focus meanwhile.
 *
 * Lua -> NUI:  { action: 'camera:show', data: { title, house, many } }
 *              { action: 'camera:hide' }
 */
(function () {
    'use strict'

    var root = document.getElementById('te-camera')
    if (!root) {
        root = document.createElement('div')
        root.id = 'te-camera'
        document.body.appendChild(root)
    }
    root.className = 'te'

    var style = document.createElement('style')
    style.textContent = [
        '#te-camera{position:fixed;top:0;right:0;bottom:0;left:0;z-index:99970;display:none;pointer-events:none;',
        'font-family:var(--te-font);font-size:var(--te-t-body);color:var(--te-fg);user-select:none}',
        '#te-camera.is-open{display:block}',
        '#te-camera .bc-plate{position:absolute;top:var(--te-s6);left:var(--te-s6);display:flex;align-items:center;',
        'gap:var(--te-s3);padding:var(--te-s3) var(--te-s4)}',
        '#te-camera .bc-title{font-size:var(--te-t-ui);font-weight:var(--te-w-ui)}',
        '#te-camera .bc-time{color:var(--te-fg-3);font-size:var(--te-t-meta)}',
        '#te-camera .bc-keys{position:absolute;left:50%;bottom:var(--te-s6);transform:translateX(-50%);display:flex;',
        'align-items:center;gap:var(--te-s2) var(--te-s4);padding:10px var(--te-pad-panel);font-size:var(--te-t-meta);',
        'color:var(--te-fg-3);white-space:nowrap}',
        '#te-camera .bc-keys span{display:inline-flex;align-items:center;gap:6px}'
    ].join('')
    document.head.appendChild(style)

    var clock = null
    function t(key, params) {
        return window.TEI18n ? window.TEI18n.t(key, params) : key
    }

    var timer = null

    function el(tag, cls, parent, text) {
        var node = document.createElement(tag)
        if (cls) node.className = cls
        if (parent) parent.appendChild(node)
        if (text !== undefined) node.textContent = text
        return node
    }

    function hint(parent, keys, text) {
        var span = el('span', '', parent)
        for (var i = 0; i < keys.length; i++) el('kbd', 'te-key', span, keys[i])
        span.appendChild(document.createTextNode(text))
    }

    function two(n) { return n < 10 ? '0' + n : String(n) }

    function tick() {
        if (!clock) return
        var now = new Date()
        clock.textContent = two(now.getHours()) + ':' + two(now.getMinutes()) + ':' + two(now.getSeconds())
    }

    function show(data) {
        root.innerHTML = ''

        var plate = el('div', 'te-panel bc-plate', root)
        var status = el('span', 'te-status te-status--alert', plate)
        el('span', 'te-status__dot', status)
        status.appendChild(document.createTextNode(t('camera.live')))
        el('span', 'bc-title', plate, data.title || '')
        el('span', 'te-plate', plate, data.house || '')
        clock = el('span', 'bc-time te-num', plate)

        var keys = el('div', 'te-panel bc-keys', root)
        hint(keys, [t('key.mouse')], t('camera.pan'))
        hint(keys, [t('key.wheel')], t('camera.zoom'))
        if (data.many) hint(keys, ['A', 'D'], t('camera.switch'))
        hint(keys, ['Esc'], t('common.quit'))

        tick()
        if (!timer) timer = setInterval(tick, 1000)
        root.classList.add('is-open')
    }

    function hide() {
        if (timer) clearInterval(timer)
        timer = null
        clock = null
        root.classList.remove('is-open')
        root.innerHTML = ''
    }

    window.addEventListener('message', function (event) {
        var msg = event.data
        if (!msg) return
        if (msg.action === 'camera:show') show(msg.data || {})
        else if (msg.action === 'camera:hide') hide()
    })
})()
