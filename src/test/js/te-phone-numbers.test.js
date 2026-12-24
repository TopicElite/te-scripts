// Decimal separator of te_phone: the calculator and the zoom of the camera show the one of the number locale, sums stay
// right in every language. Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const WEB = path.join(__dirname, '../../../te_phone/web');

function phone(lang, numberLocale = '') {
    const window = {
        localStorage: { getItem: () => lang, setItem: () => {} }, location: {}, addEventListener: () => {},
        Phone: { S: { set: {} }, VIEWS: {}, ACT: {}, FORMS: {}, APPS: {}, esc: String, ic: () => '', on: () => {}, render: () => {} },
    };
    const document = { documentElement: { style: { setProperty() {} }, dataset: {}, setAttribute() {}, removeAttribute() {} }, addEventListener: () => {}, querySelector: () => null, querySelectorAll: () => [] };
    const context = vm.createContext({ window, document, setTimeout: () => {}, setInterval: () => {}, console });
    for (const file of ['te-ui/te-ui.js', 'js/locales.js', 'js/apps.js']) {
        vm.runInContext(fs.readFileSync(path.join(WEB, file), 'utf8'), context);
        for (const name of ['TEUI', 'T']) if (window[name]) context[name] = window[name];
        if (window.TEUI && numberLocale) window.TEUI.theme({ numberLocale });
    }
    const P = window.Phone;
    return {
        T: window.T,
        type: (keys) => { for (const k of keys) P.ACT.calc({ k }); return /calc__out">([^<]*)</.exec(P.VIEWS.calc())[1]; },
        key: () => /data-k="\.">([^<]*)</.exec(P.VIEWS.calc())[1],
    };
}

test('the calculator uses the separator of the number locale and still sums right', () => {
    for (const [lang, locale, sign] of [['en', '', '.'], ['de', '', ','], ['en', 'de-DE', ',']]) {
        const p = phone(lang, locale);
        assert.equal(p.key(), sign, `key in ${lang} ${locale}`);
        assert.equal(p.type(['1', '.', '5']), `1${sign}5`);
        assert.equal(p.type(['+', '2', '.', '2', '5', '=']), `3${sign}75`);
        assert.equal(p.type(['C', '.', '5', '×', '3', '=']), `1${sign}5`);
        assert.equal(p.T.decimal(), sign);
    }
});
