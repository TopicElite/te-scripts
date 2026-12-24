// The open tablet of te_mechanic takes over what Lua sends later (web/src/boardUpdate.js).
// Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// The package of the page is not installed here; the file has no imports of its own.
const source = fs.readFileSync(path.join(__dirname, '../../../te_mechanic/web/src/boardUpdate.js'), 'utf8');
const load = () => import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));

const open = { identifier: 'a', carrying: 'TE 1', tows: [{ plate: 'TE 1' }], workshop: { id: 'x', areas: ['shelf'], atStorage: false } };

test('nothing towed any more: the message has no "carrying", the plate goes', async () => {
    const { mergeUpdate } = await load();
    const next = mergeUpdate(open, { action: 'update', tows: [], workshop: { id: 'x', atStorage: true } });
    assert.equal(next.carrying, null);
    assert.deepEqual(next.tows, []);
});

test('still towing: the plate stays, the shelf list as well', async () => {
    const { mergeUpdate } = await load();
    const next = mergeUpdate(open, { action: 'update', carrying: 'TE 2', tows: [], workshop: { id: 'x', atStorage: true } });
    assert.equal(next.carrying, 'TE 2');
    assert.deepEqual(next.workshop, { id: 'x', areas: ['shelf'], atStorage: true });
    assert.equal(next.identifier, 'a');
});

test('a closed tablet stays closed', async () => {
    const { mergeUpdate } = await load();
    assert.equal(mergeUpdate(null, { action: 'update', tows: [] }), null);
});
