// Corners of the te_apps pages: the host (te_phone, te_tablet) passes its radii, they win over the operator theme.
// Run: node --test src/test/js/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const ROOT = path.join(__dirname, '../../..');
const read = (p) => fs.readFileSync(path.join(ROOT, p), 'utf8');

function files(dir, ext) {
    return fs.readdirSync(path.join(ROOT, dir), { withFileTypes: true }).flatMap((e) => {
        const p = `${dir}/${e.name}`;
        return e.isDirectory() ? files(p, ext) : p.endsWith(ext) ? [p] : [];
    });
}

// The device values as te_phone declares them on .screen.
function phoneRadii() {
    const css = read('te_phone/web/css/phone.css');
    const screen = css.slice(css.indexOf('\n.screen{'), css.indexOf('\n.screen[data-theme="light"]'));
    return Object.fromEntries([...screen.matchAll(/--te-r-([a-z-]+):([^;]+);/g)].map((m) => [m[1], m[2].trim()]));
}

// kit/app.js with the real TEUI and just enough DOM: inline properties of <html> and the message listener.
function appPage(search) {
    const style = new Map();
    const attrs = {};
    const listeners = {};
    const root = {
        style: { setProperty: (k, v) => style.set(k, v), removeProperty: (k) => style.delete(k) },
        setAttribute: (k, v) => { attrs[k] = v; }, dataset: {}, lang: 'en',
    };
    const document = { documentElement: root, styleSheets: [], querySelectorAll: () => [], addEventListener() {} };
    const window = {
        document, innerWidth: 374, addEventListener: (type, fn) => { (listeners[type] = listeners[type] || []).push(fn); },
        postMessage() {},
    };
    window.parent = window;
    window.window = window;
    const context = vm.createContext(Object.assign(window, {
        location: { search, hostname: 'localhost' }, URLSearchParams, Promise, console, setTimeout,
        fetch: () => Promise.reject(new Error('no server')),
    }));
    vm.runInContext(read('te_apps/web/te-ui/te-ui.js'), context);
    vm.runInContext(read('te_apps/web/kit/app.js'), context);
    return { style, attrs, send: (data) => listeners.message.forEach((fn) => fn({ data })) };
}

const list = (radii) => Object.entries(radii).map(([k, v]) => `${k}:${v}`).join(',');
const query = (radii) => `?phone=1&theme=dark&radii=${encodeURIComponent(list(radii))}`;

test('te_phone declares every radius of the tokens for its device, none of them square', () => {
    const tokens = [...new Set([...read('te_apps/web/te-ui/te-tokens.css').matchAll(/--te-r-([a-z-]+):/g)].map((m) => m[1]))];
    const radii = phoneRadii();
    assert.ok(tokens.length >= 7);
    for (const k of tokens) assert.match(radii[k] || '', /^[1-9]\d*px$/, k);
    const passed = /RADII = \[([^\]]+)\]/.exec(read('te_phone/web/js/apps.js'))[1].match(/[a-z-]+/g);
    assert.deepEqual(passed.sort(), Object.keys(radii).sort());
});

test('the phone corners stay with square and rounded operator corners and after a live theme change', () => {
    const radii = phoneRadii();
    const page = appPage(query(radii));
    const same = () => { for (const [k, v] of Object.entries(radii)) assert.equal(page.style.get(`--te-r-${k}`), v, k); };
    same();
    page.send({ action: 'te:theme', theme: { corners: 'sharp', accent: '#d7262e' }, radii: list(radii) });
    assert.equal(page.attrs['data-corners'], 'sharp');
    assert.equal(page.style.get('--te-accent-base'), '#d7262e');
    same();
    // a host that sends the theme alone keeps the corners the page started with
    page.send({ action: 'te:theme', theme: { corners: 'rounded' } });
    assert.equal(page.attrs['data-corners'], 'rounded');
    same();
});

test('new corners from the host replace the old ones (te_tablet follows the theme)', () => {
    const page = appPage('?tablet=1&radii=panel%3A0%2Cctrl%3A0');
    assert.equal(page.style.get('--te-r-panel'), '0');
    page.send({ action: 'te:theme', theme: { corners: 'rounded' }, radii: 'panel:10px,ctrl:6px' });
    assert.equal(page.style.get('--te-r-panel'), '10px');
    assert.equal(page.style.get('--te-r-ctrl'), '6px');
});

test('only plain lengths are taken over; without a list the tokens decide', () => {
    assert.equal([...appPage('?phone=1').style.keys()].filter((k) => k.startsWith('--te-r-')).length, 0);
    const page = appPage(`?radii=${encodeURIComponent('panel:url(x),ctrl:12,chip:4px;color:red,Btn:5px,btn-sm:9px')}`);
    assert.deepEqual([...page.style.keys()].filter((k) => k.startsWith('--te-r-')), ['--te-r-btn-sm']);
});

test('no app page has a corner of its own: tokens, circles or 0 only', () => {
    const own = [];
    for (const f of files('te_apps/web/apps', '.css').concat(files('te_apps/web/kit', '.css'))) {
        for (const m of read(f).matchAll(/border(?:-[a-z]+){0,2}-radius:([^;}]+)/g)) {
            const rest = m[1].replace(/var\(--te-r-[a-z-]+(?:,\s*var\(--te-r-[a-z-]+\))?\)/g, '').replace(/50%|\b0\b/g, '').trim();
            if (rest) own.push(`${f}: ${m[0]}`);
        }
    }
    assert.deepEqual(own, []);
});
