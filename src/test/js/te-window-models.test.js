// Pure window logic of te_economy, te_crafting and te_coinshop (te_<name>/web/*-model.js, item-picture.js). These
// resources are not part of every export, so a missing one is skipped.
// Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '../../..');
const file = (name) => path.join(ROOT, name);
const model = (name, title, run) => test(title, { skip: !fs.existsSync(file(name)) && `${name} is not here` }, () => run(require(file(name))));

const CATALOGUE = {
    entries: [
        { key: 'shop.water', label: 'Water', category: 'shop', resource: 'te_shop', own: true },
        { key: 'fee.impound', label: 'Impound', category: 'fee', resource: 'te_garage', own: false },
    ],
    categories: [{ key: 'shop', label: 'Shops' }, { key: 'fee', label: 'Fees' }],
    revisions: [{ revision: 1 }],
};
const ECONOMY = 'te_economy/web/menu-model.js';

model(ECONOMY, 'te_economy: the search text of one tab does not filter another', (m) => {
    const filters = { search: { prices: 'water', categories: '' } };
    assert.deepEqual(m.rows(CATALOGUE, 'prices', filters).map((e) => e.key), ['shop.water']);
    assert.equal(m.rows(CATALOGUE, 'categories', filters).length, 2);
    assert.equal(m.rows(CATALOGUE, 'revisions', filters).length, 1);
    filters.search.categories = 'FEE';
    assert.deepEqual(m.rows(CATALOGUE, 'categories', filters).map((c) => c.key), ['fee']);
});

model(ECONOMY, 'te_economy: category, resource and origin narrow the prices only', (m) => {
    assert.deepEqual(m.rows(CATALOGUE, 'prices', { category: 'fee' }).map((e) => e.key), ['fee.impound']);
    assert.deepEqual(m.rows(CATALOGUE, 'prices', { resource: 'te_shop' }).map((e) => e.key), ['shop.water']);
    assert.deepEqual(m.rows(CATALOGUE, 'prices', { origin: 'own' }).map((e) => e.key), ['shop.water']);
    assert.deepEqual(m.rows(CATALOGUE, 'prices', { origin: 'seed' }).map((e) => e.key), ['fee.impound']);
    assert.equal(m.rows(CATALOGUE, 'categories', { category: 'fee', origin: 'own' }).length, 2);
});

model(ECONOMY, 'te_economy: the comment is asked for before the confirmation, with the limit of the server', (m) => {
    assert.equal(m.commentMissing('  ab '), true);
    assert.equal(m.commentMissing('äöü'), false);
    assert.equal(m.commentMissing(undefined), true);
    const rules = fs.readFileSync(file('te_economy/server/rules.lua'), 'utf8');
    assert.match(rules, /COMMENT_MIN = 3\b/);
});

model('te_crafting/web/item-picture.js', 'te_crafting: a missing and a broken picture show the same placeholder', (m) => {
    assert.equal(m.html(undefined), m.placeholder());
    assert.equal(m.html(''), m.placeholder());
    assert.match(m.html('nui://inv/a.png'), /^<img src="nui:\/\/inv\/a\.png"/);
    assert.match(m.html('x"onerror="1'), /src="x&quot;onerror=&quot;1"/);
    m.failed('nui://inv/a.png');
    assert.equal(m.html('nui://inv/a.png'), m.placeholder());
    m.reset();
    assert.match(m.html('nui://inv/a.png'), /^<img/);
});

const SHOP = 'te_coinshop/web/shop-model.js';
const SHOWROOM = {
    categories: [{ id: 3, label: 'Sports' }, { id: 9, label: 'Empty' }, { id: 1, label: 'Offroad' }],
    items: [{ category: 1 }, { category: 3 }],
};

model(SHOP, 'te_coinshop: All first, then the catalogue order, no empty category', (m) => {
    assert.deepEqual(m.tabs(SHOWROOM, 'All').map((t) => t.label), ['All', 'Sports', 'Offroad']);
    assert.equal(m.openTab(null, SHOWROOM), 'all');
    assert.equal(m.openTab(1, SHOWROOM), 1);
    assert.equal(m.openTab(9, SHOWROOM), 'all');
});

model(SHOP, 'te_coinshop: a tile without a value is left out', (m) => {
    const keys = (data, item, seats) => m.facts(data, item, seats).map((f) => f.key);
    assert.deepEqual(keys({ garages: { car: 'Legion' } }, { model: 't20', storage: 40 }, 2), ['seats', 'trunk', 'model', 'delivery']);
    assert.deepEqual(keys({}, { model: 't20', storage: 0 }, 0), ['model']);
    assert.equal(m.garageOf({ garages: { car: 'Legion' } }, { vtype: 'boat' }), '');
});

model(SHOP, 'te_coinshop: every text with a value has one without it, in both languages', (m) => {
    const window = {};
    new Function('window', fs.readFileSync(file('te_coinshop/web/locales.js'), 'utf8'))(window);
    for (const lang of ['en', 'de']) {
        const texts = window.TE_COINSHOP_TEXTS[lang];
        assert.doesNotMatch(texts[m.textKey('redeemHelp', '')], /\{\d\}/, lang);
        assert.match(texts[m.textKey('redeemHelp', 'tbx-')], /\{0\}/, lang);
        assert.doesNotMatch(texts[m.textKey('confirmDesc', '')], /\{\d\}/, lang);
        assert.doesNotMatch(texts[m.textKey('boughtText', '')], /\{1\}/, lang);
    }
});
