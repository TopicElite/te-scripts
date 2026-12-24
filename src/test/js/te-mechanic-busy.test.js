// How long te_mechanic's page waits for an answer (web/src/features/orders/orderState.js, withBusy).
// Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// The package of the page is not installed here; the one import is only for labels.
const source = fs.readFileSync(path.join(__dirname, '../../../te_mechanic/web/src/features/orders/orderState.js'), 'utf8')
    .replace(/^import .*$/m, 'const t = (key) => key');
const load = () => import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
const settle = () => new Promise((resolve) => setImmediate(resolve));

async function started(t, run) {
    const { withBusy } = await load();
    t.mock.timers.enable({ apis: ['setInterval'] });
    t.after(() => { delete globalThis.teHostAsking; });
    const seen = { busy: [], result: undefined };
    withBusy((value) => seen.busy.push(value), run).then((result) => { seen.result = result; });
    return seen;
}

test('no answer: the buttons are free again after the limit', async (t) => {
    const seen = await started(t, () => new Promise(() => {}));
    t.mock.timers.tick(19000);
    await settle();
    assert.equal(seen.result, undefined);
    t.mock.timers.tick(1000);
    await settle();
    assert.equal(seen.result.reason, 'app.no_answer');
    assert.deepEqual(seen.busy, [true, false]);
});

test('time the player takes for a question of the tablet does not count', async (t) => {
    let answer;
    const seen = await started(t, () => new Promise((resolve) => { answer = resolve; }));
    globalThis.teHostAsking = true;
    t.mock.timers.tick(60000);
    globalThis.teHostAsking = false;
    t.mock.timers.tick(19000);
    await settle();
    assert.equal(seen.result, undefined);
    answer({ ok: true });
    await settle();
    assert.deepEqual(seen.result, { ok: true });
});
