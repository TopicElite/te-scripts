// te_tablet asks before single-click actions of te_mechanic's page it shows (web/js/embed-frame.js).
// Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const ROOT = path.join(__dirname, '../../..');
const read = (p) => fs.readFileSync(path.join(ROOT, p), 'utf8');

// The workshop frame with a tablet around it; answer = what the player clicks in the question.
function frame(answer) {
    const asked = [];
    const sent = [];
    const during = [];
    const Tablet = {
        RES: 'te_tablet', t: (key) => key,
        post: () => new Promise(() => {}),
        confirm: async (question) => { asked.push(question.title); during.push(window.teHostAsking); return answer; },
    };
    const document = { getElementById: () => null, addEventListener() {}, documentElement: { style: {} } };
    const window = { parent: { Tablet }, fetch: async (url) => { sent.push(url); during.push(window.teHostAsking); return new Response('{"ok":true}'); } };
    vm.runInNewContext(read('te_tablet/web/js/embed-frame.js'), {
        window, document, location: { search: '?app=workshop', href: 'https://x/' }, URLSearchParams, URL, Response, setTimeout,
    });
    const call = async (name, data) => (await window.fetch(`https://te_mechanic/${name}`, { body: JSON.stringify(data) })).json();
    return { asked, sent, during, call };
}

test('cancelling and declining are not asked a second time', async () => {
    const f = frame(true);
    await f.call('cancelOrder', { orderId: 7 });
    assert.deepEqual(f.asked, []);
    assert.equal(f.sent.length, 1);
});

test('billing again has its own question, independent of the language', async () => {
    const f = frame(true);
    await f.call('completeOrder', { orderId: 7 });
    await f.call('completeOrder', { orderId: 7, again: true });
    assert.deepEqual(f.asked, ['ui_embed_complete_title', 'ui_embed_rebill_title']);
    assert.equal(f.sent.length, 2);
});

test('a "no" sends nothing and comes back without a reason', async () => {
    const f = frame(false);
    assert.deepEqual(await f.call('completeOrder', { orderId: 7 }), { ok: false, reason: '' });
    assert.equal(f.sent.length, 0);
});

test('the page is told while the question is open, and no longer once the call is on its way', async () => {
    const f = frame(true);
    await f.call('completeOrder', { orderId: 7 });
    assert.deepEqual(f.during, [true, false]);
});

test('the page of te_mechanic says when it bills again', () => {
    for (const file of ['OrderCard.jsx', 'VehicleOrderPanel.jsx']) {
        assert.match(read(`te_mechanic/web/src/features/orders/${file}`), /again: /, file);
    }
});
