/*
 * Texts of the te_housing interface in English and German.
 *
 * The dictionaries live in js/i18n/<language>.js and register themselves in
 * window.TE_I18N_TEXTS; both are loaded before this file. English is the fallback for
 * every key a language lacks, the key itself the last resort. Placeholders are written
 * as {name} and filled from the second argument of t().
 *
 * The language is the setting Config.Locale of the resource. The page asks Lua for it
 * once it is loaded (POST housing/getLanguage); Lua may also push it at any time:
 *   Lua -> NUI:  { action: 'te:setLanguage', data: 'de' }
 * An unknown code falls back to English, a regional code such as 'de-DE' counts as 'de'.
 *
 * The plain scripts call TEI18n.t() whenever they draw. The Vue app subscribes with
 * TEI18n.onChange() and redraws (see src/main.js).
 */
(function () {
    'use strict'

    var RESOURCE = (typeof GetParentResourceName === 'function')
        ? GetParentResourceName()
        : 'te_housing'

    var TEXTS = window.TE_I18N_TEXTS || {}
    var FALLBACK = 'en'
    var LOCALES = { en: 'en-US', de: 'de-DE' }

    var language = FALLBACK
    var listeners = []

    function normalize(code) {
        if (typeof code !== 'string') return FALLBACK
        var short = code.trim().toLowerCase().split(/[-_]/)[0]
        return TEXTS[short] ? short : FALLBACK
    }

    function t(key, params) {
        var own = TEXTS[language] || {}
        var text = Object.prototype.hasOwnProperty.call(own, key) ? own[key]
            : Object.prototype.hasOwnProperty.call(TEXTS[FALLBACK] || {}, key) ? TEXTS[FALLBACK][key]
            : key

        if (!params) return text

        return text.replace(/\{(\w+)\}/g, function (match, name) {
            return Object.prototype.hasOwnProperty.call(params, name) ? String(params[name]) : match
        })
    }

    function locale() {
        return LOCALES[language] || LOCALES[FALLBACK]
    }

    // Whole numbers with the separators of the language, e.g. 12,500 or 12.500.
    function number(value) {
        return Math.floor(Number(value) || 0).toLocaleString(locale())
    }

    function setLanguage(code) {
        var next = normalize(code)
        document.documentElement.lang = next
        if (next === language) return

        language = next
        for (var i = 0; i < listeners.length; i++) {
            try { listeners[i](language) } catch (e) { /* one broken listener must not stop the others */ }
        }
    }

    function onChange(listener) {
        if (typeof listener === 'function') listeners.push(listener)
    }

    window.addEventListener('message', function (event) {
        var msg = event.data
        if (msg && msg.action === 'te:setLanguage') setLanguage(msg.data)
    })

    // The client script registers the callback on resource start; should the page be
    // faster, it tries again a few times.
    function ask(tries) {
        fetch('https://' + RESOURCE + '/housing/getLanguage', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: '{}'
        }).then(function (response) {
            return response.ok ? response.json() : null
        }).then(function (code) {
            if (typeof code === 'string' && code !== '') return setLanguage(code)
            if (tries > 0) setTimeout(function () { ask(tries - 1) }, 2000)
        }).catch(function () {
            // in a browser outside FiveM there is no target
            if (tries > 0 && typeof GetParentResourceName === 'function') {
                setTimeout(function () { ask(tries - 1) }, 2000)
            }
        })
    }

    document.documentElement.lang = language

    window.TEI18n = {
        t: t,
        setLanguage: setLanguage,
        onChange: onChange,
        locale: locale,
        number: number,
        language: function () { return language }
    }

    ask(5)
})()
