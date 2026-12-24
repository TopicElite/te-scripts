(function () {
  'use strict';

  var query = new URLSearchParams(location.search);
  var inGame = typeof window.invokeNative === 'function' || /^cfx-nui-/.test(location.hostname);
  var device = query.get('phone') === '1' ? 'phone' : (query.get('tablet') === '1' ? 'tablet' : (window.innerWidth < 600 ? 'phone' : 'tablet'));
  var theme = query.get('theme') === 'light' ? 'light' : 'dark';
  var listeners = [];
  var scale = Number(query.get('scale'));
  function applyScale(value) {
    value = Number(value);
    if (!(value >= 0.3 && value <= 2.5)) return;
    document.documentElement.style.zoom = Math.abs(value - 1) < 0.005 ? '' : String(value);
  }
  applyScale(scale);
  // Corners of the device around the page ("panel:16px,ctrl:11px,…" from the host). Inline on <html> on purpose: that wins
  // over :root[data-corners] of the shared tokens, so the operator's corners for the other windows never reach a phone app.
  function applyRadii(list) {
    if (typeof list !== 'string') return;
    list.split(',').forEach(function (part) {
      var m = /^([a-z]{1,10}(?:-[a-z]{1,4})?):(\d{1,3}(?:\.\d{1,2})?px|0)$/.exec(part.trim());
      if (m) document.documentElement.style.setProperty('--te-r-' + m[1], m[2]);
    });
  }
  applyRadii(query.get('radii'));
  (function () {
    for (var i = 0; i < document.styleSheets.length; i++) {
      var rules;
      try { rules = document.styleSheets[i].cssRules; } catch (e) { rules = null; }
      for (var k = 0; rules && k < rules.length; k++) {
        var rule = rules[k], text = rule.media ? rule.media.mediaText.replace(/\s+/g, '') : '';
        if (text.indexOf('max-width:699px') >= 0) rule.media.mediaText = device === 'phone' ? 'all' : 'not all';
        else if (text.indexOf('min-width:700px') >= 0) rule.media.mediaText = device === 'phone' ? 'not all' : 'all';
      }
    }
  })();
  var photos = {}, photoId = 0;
  var embedded = window.parent !== window;

  function tell(what, more) {
    if (!embedded) return;
    var message = Object.assign({}, more || {});
    if (device === 'tablet') message.tabletApp = what; else message.phoneKit = what;
    window.parent.postMessage(message, '*');
  }
  function typing(el) {
    if (!el || !el.tagName) return false;
    if (el.tagName === 'TEXTAREA') return true;
    return el.tagName === 'INPUT' && ['checkbox', 'radio', 'range', 'button'].indexOf(el.type) < 0;
  }
  ['keydown', 'keyup'].forEach(function (type) {
    document.addEventListener(type, function (e) {
      if (e.repeat) return;
      if (device === 'tablet') tell('key', { down: type === 'keydown', code: e.code, key: e.key, typing: typing(e.target), mod: e.ctrlKey || e.altKey || e.metaKey });
      else if (type === 'keydown' && e.key === 'Escape') tell('close');
    }, true);
  });
  document.addEventListener('focusin', function (e) { if (device === 'phone' && typing(e.target)) tell('typing', { state: true }); });
  document.addEventListener('focusout', function (e) { if (device === 'phone' && typing(e.target)) tell('typing', { state: false }); });

  window.addEventListener('message', function (e) {
    var m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.kitScale) { applyScale(m.kitScale); return; }
    if (m.action === 'te:theme') { if (window.TEUI) window.TEUI.theme(m.theme); applyRadii(m.radii); return; }
    if ((m.tablet === 'photo' || m.phoneKit === 'photo') && photos[m.id]) { var done = photos[m.id]; delete photos[m.id]; if (typeof m.link === 'string') done(m.link); return; }
    if (m.phoneApp) m = m.payload;
    if (m && m.app) listeners.forEach(function (fn) { fn(m.data, m.app); });
  });

  function post(name, data) {
    if (!inGame) return Promise.resolve(window.AppMock ? window.AppMock(name, data || {}) : null);
    return fetch('https://te_apps/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data || {}) })
      .then(function (r) { return r.json(); }).catch(function () { return null; });
  }

  // Texts (ui_* keys of locales/<lang>.json) and theme come from the te_apps client once per page, whichever device
  // hosts it; in the browser preview the English file. A missing key shows itself.
  var texts = {};
  function t(key, vars) {
    var text = Object.prototype.hasOwnProperty.call(texts, key) ? String(texts[key]) : key;
    return vars ? text.replace(/\{(\w+)\}/g, function (m, k) { return vars[k] == null ? m : String(vars[k]); }) : text;
  }
  var ready = (inGame ? post('locale') : fetch('../../../locales/en.json').then(function (r) { return r.json(); }).then(function (all) { return { lang: 'en', texts: all }; }).catch(function () { return null; }))
    .then(function (r) {
      if (r && r.texts && typeof r.texts === 'object') texts = r.texts;
      if (r && typeof r.lang === 'string' && /^[a-z]{2,3}$/.test(r.lang)) document.documentElement.lang = r.lang;
      if (r && r.theme && window.TEUI) window.TEUI.theme(r.theme);
      document.querySelectorAll('[data-t]').forEach(function (n) { n.textContent = t(n.dataset.t); });
    });
  function fmt() { return window.TEUI ? window.TEUI.fmt : null; }

  window.App = {
    ready: ready,
    t: t,
    money: function (n) { var v = Math.round(Number(n) || 0); return fmt() ? fmt().money(v, { decimals: 0 }) : String(v); },
    num: function (n, decimals) { return fmt() ? fmt().number(Number(n) || 0, decimals == null ? undefined : { decimals: decimals }) : String(n); },
    date: function (d, opts) { return fmt() && d ? fmt().date(d, opts) : ''; },
    device: device, theme: theme, inGame: inGame,
    post: post,
    rpc: function (app, op, args) { return post('rpc', { app: app, op: op, args: args || {} }).then(function (r) { return r == null ? { ok: false, why: 'error' } : r; }); },
    on: function (fn) { listeners.push(fn); },
    close: function () { tell('close'); },
    home: function () { tell('home'); },
    open: function (id, arg) { if (device === 'tablet') tell('open', { id: String(id), arg: arg }); },
    badge: function (count) { tell('badge', { count: Number(count) || 0 }); },
    photo: function (done) { if (!embedded) return false; photoId += 1; photos[photoId] = done; tell('photo', { id: photoId }); return true; },
    tone: function (dark, bar) { if (device === 'tablet') tell('tone', { dark: !!dark, bar: bar }); },
    toast: function (title, text) { tell('toast', { title: String(title || ''), text: String(text || '') }); },
    live: function (what) { if (device === 'phone') tell('live', what || {}); },
    share: function (item) { if (device === 'phone') tell('share', { item: item || {} }); },
    message: function (number) { if (device === 'phone') tell('message', { number: String(number || '') }); },
    waypoint: function (x, y) { return post('waypoint', { x: x, y: y }); },
    call: function (number) {
      if (device === 'tablet') { tell('close'); setTimeout(function () { post('call', { number: number }); }, 350); }
      else post('call', { number: number });
    },
    esc: function (t) { return String(t == null ? '' : t).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); },
    number: function (n) { n = String(n || ''); return n.length === 10 ? '(' + n.slice(0, 3) + ') ' + n.slice(3, 6) + '-' + n.slice(6) : n; }
  };

  document.addEventListener('wheel', function (e) {
    if (e.deltaX || e.shiftKey || !e.deltaY) return;
    for (var el = e.target; el && el.nodeType === 1 && el !== document.body; el = el.parentElement) {
      var cs = getComputedStyle(el);
      if (el.scrollHeight > el.clientHeight + 1 && /auto|scroll/.test(cs.overflowY)) return;
      if (el.scrollWidth > el.clientWidth + 1 && /auto|scroll/.test(cs.overflowX)) {
        var before = el.scrollLeft;
        el.scrollLeft += e.deltaY;
        if (el.scrollLeft !== before) { e.preventDefault(); return; }
      }
    }
  }, { passive: false });

  document.documentElement.dataset.theme = theme;
  document.documentElement.dataset.device = device;
  tell('ready');
  // Apps that are always dark: on a light phone the home bar would be dark on dark.
  if (device === 'phone' && document.documentElement.dataset.dark === '1') tell('tone', { dark: true });
})();
