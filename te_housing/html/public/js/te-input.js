/*
 * Input dialog for te_housing.
 *
 * Lies as an overlay over the existing interface and only shows when Lua asks for
 * input. The Vue app underneath stays untouched - it does not know the action
 * "teInput" and ignores it.
 *
 * Lua -> NUI:  { action: 'teInput',   data: { id, title, fields: [{ label, placeholder, value, type, max }] } }
 *              { action: 'teConfirm', data: { id, title, text, confirmLabel, danger } }
 * NUI -> Lua:  POST housing/inputResult  { id, values: [string, ...] | null }
 *
 * Both dialogs answer the same way: values is a list on confirm and null on cancel.
 * A confirmation is therefore an input without fields.
 */
(function () {
    'use strict'

    var RESOURCE = (typeof GetParentResourceName === 'function')
        ? GetParentResourceName()
        : 'te_housing'

    function t(key, params) {
        return window.TEI18n ? window.TEI18n.t(key, params) : key
    }

    var root = document.getElementById('te-input')
    if (!root) {
        root = document.createElement('div')
        root.id = 'te-input'
        document.body.appendChild(root)
    }
    root.className = 'te'

    // Modal, fields and buttons come from te-ui.css. Only what the dialog needs on
    // top lives here: its position on screen and the multi-line field the design
    // system does not have.
    var style = document.createElement('style')
    style.textContent = [
        '#te-input{position:fixed;top:0;right:0;bottom:0;left:0;z-index:99999;display:none;',
        'font-family:var(--te-font);font-size:var(--te-t-body);line-height:var(--te-lh-body);',
        'color:var(--te-fg);user-select:none}',
        '#te-input.is-open{display:block}',
        '#te-input .te-modal{width:24.5rem;max-width:calc(100% - 2 * var(--te-s6))}',
        '#te-input .tei-fields{display:flex;flex-direction:column;gap:var(--te-s3)}',
        '#te-input .tei-field{display:flex;flex-direction:column;gap:6px}',
        '#te-input .tei-field .te-field{width:100%}',
        '#te-input .tei-area{height:auto;padding:var(--te-s2) var(--te-s3);align-items:stretch}',
        '#te-input .tei-area textarea{flex:1;min-width:0;height:6.5rem;margin:0;padding:0;resize:none;',
        'background:none;border:none;outline:none;color:var(--te-fg);font-family:var(--te-font);',
        'font-size:var(--te-t-body);font-weight:var(--te-w-ui);line-height:1.5;',
        'caret-color:var(--te-accent-hi);user-select:text}',
        '#te-input .tei-area textarea::placeholder{color:var(--te-fg-3)}'
    ].join('')
    document.head.appendChild(style)

    var current = null
    var cancelButton = null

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

    function close() {
        root.classList.remove('is-open')
        root.innerHTML = ''
        current = null
        cancelButton = null
    }

    function cancel() {
        if (!current) return

        var id = current.id
        close()
        post('housing/inputResult', { id: id, values: null })
    }

    function submit() {
        if (!current) return

        var values = []
        var inputs = root.querySelectorAll('[data-index]')
        for (var i = 0; i < inputs.length; i++) {
            values[Number(inputs[i].getAttribute('data-index'))] = inputs[i].value
        }

        var id = current.id
        close()
        post('housing/inputResult', { id: id, values: values })
    }

    function button(cls, label, parent, handler) {
        var node = el('button', 'te-btn ' + cls, parent)
        node.type = 'button'
        el('span', null, node).textContent = label
        node.addEventListener('click', handler)
        return node
    }

    // text is the line below the title, body the block with the fields. Both may be
    // missing.
    function buildModal(data, text, body, confirmLabel, danger) {
        current = data
        root.innerHTML = ''

        var scrim = el('div', 'te-scrim te-enter', root)
        var modal = el('div', 'te-modal te-enter', scrim)
        modal.setAttribute('role', 'dialog')
        modal.setAttribute('aria-modal', 'true')

        var head = el('div', 'te-modal__head', modal)
        el('h2', 'te-h3', head).textContent = data.title || t('input.title')
        if (text) el('p', 'te-modal__desc', head).textContent = text

        if (body) el('div', 'te-modal__body', modal).appendChild(body)

        var foot = el('div', 'te-modal__foot', modal)
        cancelButton = button('te-btn--ghost', t('common.cancel'), foot, cancel)

        // The one primary button of the dialog. A confirmation before something final
        // carries the red one instead, and then there is no primary one.
        var submitButton = button(danger ? 'te-btn--danger' : 'te-btn--primary', confirmLabel, foot, submit)

        root.classList.add('is-open')
        requestAnimationFrame(function () {
            requestAnimationFrame(function () {
                scrim.classList.add('te-enter--in')
                modal.classList.add('te-enter--in')
            })
        })

        return submitButton
    }

    function openInput(data) {
        var body = document.createElement('div')
        body.className = 'tei-fields'

        var fields = data.fields || []

        for (var i = 0; i < fields.length; i++) {
            var field = fields[i] || {}
            var area = field.type === 'textarea'

            var wrap = el('label', 'tei-field', body)

            // If the label already stands as the title above the dialog, below it would
            // only repeat the same line.
            var name = field.label || ''
            var repeated = fields.length === 1 && name === (data.title || '')
            if (name && !repeated) el('span', 'te-label', wrap).textContent = name

            var box = el('span', 'te-field' + (area ? ' tei-area' : '')
                + (field.type === 'number' ? ' te-field--num' : ''), wrap)

            var input = el(area ? 'textarea' : 'input', null, box)
            if (field.type && !area) input.type = field.type
            if (field.max) input.maxLength = field.max
            if (repeated) input.setAttribute('aria-label', name)
            input.placeholder = field.placeholder || ''
            input.value = field.value !== undefined && field.value !== null ? String(field.value) : ''
            input.setAttribute('data-index', String(i))
            input.setAttribute('autocomplete', 'off')
            input.setAttribute('spellcheck', 'false')
        }

        buildModal(data, null, fields.length ? body : null, t('builder.apply'), false)

        var first = root.querySelector('[data-index="0"]')
        if (first) first.focus()
    }

    function openConfirm(data) {
        // The button gets the focus, not a field: a confirmation has none, and
        // without focus Enter would go nowhere.
        buildModal(data, data.text || '', null, data.confirmLabel || t('common.confirm'), data.danger).focus()
    }

    window.addEventListener('message', function (event) {
        var data = event.data
        if (!data || !data.data) return

        if (data.action === 'teInput') openInput(data.data)
        else if (data.action === 'teConfirm') openConfirm(data.data)
    })

    // Enter submits unless a multi-line field has the focus.
    window.addEventListener('keydown', function (event) {
        if (!current) return

        if (event.key === 'Escape') {
            event.preventDefault()
            cancel()
            return
        }

        if (event.key === 'Enter' && event.target.tagName !== 'TEXTAREA') {
            event.preventDefault()

            // Whoever tabbed to "Cancel" means that with Enter as well.
            if (event.target === cancelButton) cancel()
            else submit()
        }
    })
}())
