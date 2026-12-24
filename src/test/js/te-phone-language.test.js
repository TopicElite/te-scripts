// Language of te_phone's window (web/js/locales.js): it asks the client, loads again when the language is another one, and
// reports ready only as the page that stays. Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const PHONE = path.join(__dirname, '../../../te_phone/web/js/locales.js');

test('only the page that stays reports ready', async () => {
    async function load(language, stored, forgets = false) {
        const store = stored ? { te_phone_lang: stored } : {};
        const seen = { ready: 0, reloads: 0 };
        const window = {
            GetParentResourceName: () => 'te_phone',
            localStorage: { getItem: k => store[k] ?? null, setItem: (k, v) => { if (!forgets) store[k] = v; } },
            location: { reload: () => { seen.reloads++; } },
        };
        vm.runInNewContext(fs.readFileSync(PHONE, 'utf8'), {
            window, document: { documentElement: {} }, setTimeout: () => {}, TEUI: { ready: () => { seen.ready++; } },
            fetch: () => Promise.resolve({ json: () => Promise.resolve({ locale: language }) }),
        });
        window.T.start();
        await new Promise(resolve => setImmediate(resolve));
        return seen;
    }
    assert.deepEqual(await load('en', null), { ready: 1, reloads: 0 }, 'same language');
    assert.deepEqual(await load('de', null), { ready: 0, reloads: 1 }, 'another language: load again first');
    assert.deepEqual(await load('de', 'de'), { ready: 1, reloads: 0 }, 'the page after that');
    assert.deepEqual(await load('de', null, true), { ready: 1, reloads: 0 }, 'a storage that forgets: no endless loading');
});
