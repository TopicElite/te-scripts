(function () {
  'use strict';

  var $ = function (s, r) { return (r || document).querySelector(s); };
  var esc = function (t) { return String(t == null ? '' : t).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); };
  var ic = function (n) { return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">' + (window.PhoneIcons[n] || '') + '</svg>'; };
  var inGame = typeof window.GetParentResourceName === 'function';
  var resource = inGame ? window.GetParentResourceName() : 'te_phone';

  var APPS = {
    phone: { n: T("Phone"), i: 'phone', a: '#57d268', b: '#1f9d3a' },
    messages: { n: T("Messages"), i: 'msg', a: '#5aa9ff', b: '#1f6fe0' },
    camera: { n: T("Camera"), i: 'cam', a: '#4a4c49', b: '#1c1d1b' },
    photos: { n: T("Photos"), i: 'photos', a: '#ffffff', b: '#e7e7e2', f: '#e0733a' },
    services: { n: T("Services"), i: 'svc', a: '#e8b95a', b: '#b97f1f' },
    bank: { n: 'Bank', i: 'bank', a: '#27b266', b: '#0d6b3a' },
    lifeinvader: { n: 'Life Invader', i: 'li', a: '#e0343c', b: '#9c1820' },
    mail: { n: 'Mail', i: 'mail', a: '#6cc4ff', b: '#2a78d6' },
    instapic: { n: 'InstaPic', i: 'ip', a: '#f9a03f', b: '#c9258c' },
    spark: { n: 'Spark', i: 'spark', a: '#ff7a6b', b: '#e02a5f' },
    darkchat: { n: 'DarkChat', i: 'dark', a: '#3b2f5c', b: '#15101f', f: '#b79cff' },
    calendar: { n: T("Calendar"), i: 'cal', a: '#ffffff', b: '#ecece7', f: '#e0412f' },
    notes: { n: T("Notes"), i: 'notes', a: '#ffe27a', b: '#f0b93a', f: '#3a2c05' },
    clock: { n: T("Clock"), i: 'clock', a: '#2a2c29', b: '#0c0d0c' },
    weather: { n: T("Weather"), i: 'weather', a: '#6fc3ff', b: '#2a7fd0' },
    maps: { n: T("Map"), i: 'map', a: '#7fd88a', b: '#2f8f6d' },
    calc: { n: T("Calculator"), i: 'calc', a: '#4a4c49', b: '#1c1d1b', f: '#ffb13d' },
    market: { n: 'Marketplace', i: 'market', a: '#41c7c0', b: '#147a86' },
    pages: { n: 'Pages', i: 'pages', a: '#ffd23f', b: '#e09a12', f: '#2b1f02' },
    store: { n: 'App Store', i: 'store', a: '#58b6ff', b: '#1c64e0' },
    settings: { n: T("Settings"), i: 'gear', a: '#8a8d84', b: '#484a45' }
  };
  var GRID = ['services', 'bank', 'lifeinvader', 'mail', 'instapic', 'spark', 'darkchat', 'calendar', 'notes', 'clock', 'weather', 'maps', 'calc', 'market', 'pages', 'store', 'settings'];
  var DOCK = ['phone', 'messages', 'camera', 'photos'];
  var CASES = [['graphite', '#2a2c29', T("Graphite")], ['sand', '#b9ad98', T("Sand")], ['moss', '#3f5a34', T("Moss")], ['wine', '#6b2a35', T("Wine red")], ['ice', '#c9d3d9', T("Ice")]];

  var S = { open: false, locked: true, app: null, sub: null, data: {}, notes: [], pin: { code: '', msg: '', step: 0, first: '', current: '' }, set: { theme: 'dark', case: 'graphite', peek: true, dnd: false, flight: false, size: 62 } };
  var VIEWS = {};
  var stage = $('#stage'), phone = $('#phone'), screen = $('#screen'), view = $('#view'), peek = $('#peek'), peekCard = $('#peekCard'), banner = $('#banner'), sheet = $('#sheet'), callbar = $('#callbar');
  var FORMS = {}, INPUTS = {};

  function post(name, data) {
    if (!inGame) return Promise.resolve(window.PhoneMock ? window.PhoneMock(name, data) : null);
    return fetch('https://' + resource + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) }).then(function (r) { return r.json(); }).catch(function () { return null; });
  }

  function rpc(op, args) { return post('rpc', { op: op, args: args || {} }); }

  function clockText() { var d = new Date(); return ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2); }
  function tick() { var t = clockText(); document.querySelectorAll('[data-clock]').forEach(function (e) { if (e.textContent !== t) e.textContent = t; }); }
  function dateLong() { return new Date().toLocaleDateString(T.dateLocale(), { weekday: 'long', day: 'numeric', month: 'long' }); }
  function number() {
    var n = String(S.data.number || '');
    if (S.streamer && n) return '••• ••• ••••';
    return n.length === 10 ? '(' + n.slice(0, 3) + ') ' + n.slice(3, 6) + '-' + n.slice(6) : (n || T("No number"));
  }

  function appBtn(id) {
    var a = APPS[id];
    return '<button class="app" data-act="open" data-id="' + id + '"><span class="app__icon" style="--a:' + a.a + ';--b:' + a.b + ';--f:' + (a.f || '#fff') + '">' + (a.img ? '<img class="ic-img" src="' + esc(a.img) + '" alt="">' : ic(a.i)) + (a.badge ? '<span class="badge">' + (a.badge > 99 ? '99+' : a.badge) + '</span>' : '') + '</span><span class="app__name">' + a.n + '</span></button>';
  }
  function bar(title) { return '<header class="appbar"><h2>' + esc(title) + '</h2></header>'; }
  function noteHtml(o) {
    var a = APPS[o.app] || { i: 'bell', a: '#8a8d84', b: '#484a45' };
    return '<span class="avatar avatar--sq" style="--av:' + esc(o.color || a.b) + '">' + ic(a.i).replace('<svg', '<svg width="20" height="20"') + '</span><span><span class="note__t">' + esc(o.title) + '</span><br><span class="note__s">' + esc(o.text) + '</span></span>';
  }

  VIEWS.lock = function () {
    var list = S.notes.slice(0, 3).map(function (n) { return '<div class="note">' + noteHtml(n) + '<span class="note__when">' + esc(T.clock(n.at)) + '</span></div>'; }).join('');
    return '<section class="lock" data-act="unlock"><div class="lock__date">' + dateLong() + '</div><div class="lock__time" data-clock>' + clockText() + '</div><div class="lock__list">' + list + '</div><div class="lock__hint">' + (S.data.pin ? T("Tap and enter the code") : T("Tap to unlock")) + '</div></section>';
  };

  function pad(title, hint, extra) {
    var dots = '';
    for (var i = 0; i < 6; i++) dots += '<i class="' + (i < S.pin.code.length ? 'is-on' : '') + '"></i>';
    return '<section class="pin"><div class="pin__t">' + esc(title) + '</div><div class="pin__dots">' + dots + '</div><div class="pin__msg">' + esc(S.pin.msg || hint || '') + '</div><div class="pad__keys">' +
      ['1', '2', '3', '4', '5', '6', '7', '8', '9'].map(function (k) { return '<button data-act="pin-key" data-k="' + k + '">' + k + '</button>'; }).join('') +
      ('<button class="pin__alt" data-act="pin-back">' + T("Back") + '</button><button data-act="pin-key" data-k="0">0</button><button class="pin__alt" data-act="pin-ok">OK</button></div>') +
      (extra || '') + ('<button class="pin__cancel" data-act="pin-cancel">' + T("Cancel") + '</button></section>');
  }
  VIEWS.pin = function () { return pad(T("Enter code"), T("4 to 6 digits")); };
  VIEWS.pinset = function () {
    var t = S.pin.step === 0 ? T("Enter current code") : S.pin.step === 1 ? T("Enter new code") : T("Repeat new code");
    var off = S.pin.step === 1 && S.data.pin ? ('<button class="pin__off" data-act="pin-off">' + T("Turn code off") + '</button>') : '';
    return pad(t, S.pin.step === 1 ? T("4 to 6 digits") : '', off);
  };

  function homeWidget() { return '<div class="widget"><div><div class="widget__big" data-clock>' + clockText() + '</div><div class="widget__sub">' + dateLong() + '</div></div><div class="widget__side"><b>' + esc(number()) + ('</b>' + T("This phone") + '</div></div>'); }
  var PER = 20;
  function turn(step) {
    if (!S.open || S.locked || S.app || S.sub || S.folder || (S.pages || 1) < 2) return false;
    var next = Math.max(0, Math.min(S.pages - 1, (S.page || 0) + step));
    if (next === S.page) return false;
    if (window.Phone.showPage) window.Phone.showPage(next); else { S.page = next; render(); } return true;
  }
  (function () {
    var view = document.getElementById('view'), start = null, last = 0;
    view.addEventListener('wheel', function (e) { if (!e.target.closest('.home') || Date.now() - last < 350) return; if (turn(e.deltaY > 0 || e.deltaX > 0 ? 1 : -1)) last = Date.now(); }, { passive: true });
    view.addEventListener('pointerdown', function (e) { start = e.target.closest('.home') && !S.edit && !e.target.closest('[data-zone], .fold-ov') ? { x: e.clientX, y: e.clientY } : null; });
    view.addEventListener('pointerup', function (e) {
      if (!start) return;
      var dx = e.clientX - start.x, dy = e.clientY - start.y; start = null;
      if (Math.abs(dx) > 45 && Math.abs(dx) > Math.abs(dy) * 1.5 && turn(dx < 0 ? 1 : -1)) view.dataset.swiped = String(Date.now());
    });
    view.addEventListener('click', function (e) { if (Date.now() - Number(view.dataset.swiped || 0) < 250) { e.stopPropagation(); e.preventDefault(); } }, true);
  })();

  VIEWS.home = function () {
    var api = window.Phone || {};
    var grid = api.grid ? api.grid() : GRID.slice(), dock = api.dock ? api.dock() : DOCK;
    if (api.entries) grid = api.entries(grid);
    var pages = Math.max(1, Math.ceil(grid.length / PER));
    S.page = Math.max(0, Math.min(pages - 1, S.page || 0)); S.pages = pages;
    var dots = ''; for (var i = 0; i < pages; i++) dots += '<i class="' + (i === S.page ? 'is-on' : '') + '" data-act="page" data-p="' + i + '"></i>';
    grid = grid.slice(S.page * PER, S.page * PER + PER);
    return '<section class="home">' + homeWidget() +
      '<div class="grid" id="homeGrid">' + grid.map(function (e) { return typeof e === 'string' ? appBtn(e) : api.folderBtn(e); }).join('') + '</div><div class="dots' + (pages > 1 ? ' is-many' : '') + '">' + dots + '</div><div class="dock">' + dock.map(appBtn).join('') + '</div>' + (api.folderOverlay ? api.folderOverlay() : '') + '</section>';
  };

  VIEWS.stub = function () {
    var a = APPS[S.app];
    return '<section class="appwin">' + bar(a.n) + '<div class="body empty"><span class="app__icon" style="--a:' + a.a + ';--b:' + a.b + ';--f:' + (a.f || '#fff') + '">' + ic(a.i) + '</span><b>' + a.n + ('</b>' + T("This app is not set up yet.") + '</div></section>');
  };

  var acting = false;
  function openPage(html, parent, build) {
    var m = /^<h3[^>]*>([\s\S]*?)<\/h3>/.exec(html), title = m ? m[1] : T("Settings");
    if (S.app !== 'settings' || (!acting && !(S.setPage && S.setPage.title === title))) return;
    S.setPage = { title: title, html: m ? html.slice(m[0].length) : html, parent: parent || null, build: build || null };
    render();
  }
  function closePage() { if (!S.setPage) return; S.setPage = null; if (S.open) render(); }

  VIEWS.settings = function () {
    if (S.setPage) return '<section class="appwin set"><header class="appbar appbar--sub"><button class="back" data-act="set-back">' + ic('back') + (S.setPage.parent ? T("Back") : T("Settings")) + '</button><h2>' + S.setPage.title + '</h2><span class="appbar__r"></span></header><div class="body setp">' + (S.setPage.build ? S.setPage.build() : S.setPage.html) + '<div style="height:40px"></div></div></section>';
    var sw = function (k) { return '<button class="sw ' + (S.set[k] ? 'is-on' : '') + '" data-act="sw" data-k="' + k + '" role="switch" aria-checked="' + !!S.set[k] + '"></button>'; };
    var row = function (c, i, t, r) { return '<div class="row"><span class="sicon" style="--c:' + c + '">' + ic(i) + '</span><span class="row__t">' + t + '</span>' + r + '</div>'; };
    return '<section class="appwin set">' + bar(T("Settings")) + '<div class="body"><div class="set__me"><span class="avatar avatar--lg" style="--av:var(--te-accent-solid)">' + ic('phone').replace('<svg', '<svg width="34" height="34"') + '</span><span><b>' + esc(number()) + ('</b><span>' + T("This phone") + '</span></span></div>') +
      '<div class="card">' + row('#e08a1c', 'plane', T("Airplane mode"), sw('flight')) + row('#6b4fd0', 'moon', T("Do not disturb"), sw('dnd')) + '</div>' +
      (window.Phone && window.Phone.settingsExtra ? window.Phone.settingsExtra() : '') +
      '<div style="height:30px"></div></div></section>';
  };

  function soundName(kind, id) {
    var list = window.PhoneSound ? window.PhoneSound[kind]() : [], hit = list.filter(function (x) { return x[0] === (id || 'default'); })[0];
    return hit ? hit[1] : T("Default");
  }
  function streamHint() { return S.streamer ? '<p class="setp__warn">' + ic('eye') + ('<span>' + T("Streamer mode is on: songs as ringtone or notification sound play as the default sound for you. People around you still hear your song.") + '</span></p>') : ''; };
  function soundSheet(kind, key, title) {
    var list = window.PhoneSound[kind](), cur = S.set[key] || 'default';
    openPage('<h3>' + title + '</h3>' + streamHint() + '<div class="card">' + list.map(function (x) { return '<button class="row" data-act="set-sound" data-k="' + key + '" data-v="' + x[0] + '"><span></span><span class="row__t">' + esc(x[1]) + '</span><span class="row__m">' + (cur === x[0] ? '✓' : '') + '</span></button>'; }).join('') + '</div>', 'set-sounds');
  }
  function applyBars(n) {
    if (typeof n === 'number') S.bars = n;
    var b = S.set.flight ? 0 : (S.bars == null ? 4 : S.bars);
    screen.dataset.bars = b; peek.dataset.bars = b; screen.classList.toggle('is-flight', !!S.set.flight);
  }
  function theme() { if (S.set.theme === 'auto') { var hour = new Date().getHours(); return hour >= 19 || hour < 7 ? 'dark' : 'light'; } return S.set.theme === 'light' ? 'light' : 'dark'; }
  function applySettings() {
    applyBars();
    screen.classList.toggle('is-calm', S.set.calm === true);
    var text = Number(S.set.textScale); document.documentElement.style.fontSize = text >= 80 && text <= 130 ? (16 * text / 100) + 'px' : '';
    var look = theme(); screen.dataset.theme = look; peek.dataset.theme = look; phone.dataset.case = S.set.case;
    var cs = getComputedStyle(phone);
    peek.style.setProperty('--case', cs.getPropertyValue('--case')); peek.style.setProperty('--case-2', cs.getPropertyValue('--case-2'));
    fit();
    if (window.Phone && window.Phone.applyExtra) window.Phone.applyExtra();
  }
  function fit() {
    var ui = window.TEUI ? TEUI.current().scale : 1;
    var s = Math.min(2.4, (S.set.size || 62) / 100 * window.innerHeight / 824 * ui, (window.innerWidth - 40) / 396);
    document.documentElement.style.setProperty('--scale', s.toFixed(3));
    S.scale = Number(s.toFixed(3));
    if (window.Phone && window.Phone.frameScale) window.Phone.frameScale();
  }
  function save() { rpc('save', S.set); }

  var lastKey = null, lastHtml = null, previewTimer = null, volTimer = null;
  function reuseImages(from, to) {
    var pool = {}, any = false;
    [].forEach.call(from.querySelectorAll('img[src]'), function (n) {
      if (!n.complete || !n.naturalWidth) return;
      var src = n.getAttribute('src');
      (pool[src] = pool[src] || []).push(n); any = true;
    });
    if (!any) return;
    [].forEach.call(to.querySelectorAll('img[src]'), function (n) {
      var list = pool[n.getAttribute('src')], old = list && list.shift();
      if (!old) return;
      [].slice.call(old.attributes).forEach(function (a) { if (!n.hasAttribute(a.name)) old.removeAttribute(a.name); });
      [].slice.call(n.attributes).forEach(function (a) { if (old.getAttribute(a.name) !== a.value) old.setAttribute(a.name, a.value); });
      n.parentNode.replaceChild(old, n);
    });
  }
  function redraw(html) {
    var keep = [], fields = {}, focusKey = null, active = document.activeElement;
    [].forEach.call(view.querySelectorAll('*'), function (n) {
      if (n.scrollTop > 0 && n.classList.length) { var cls = n.classList[0]; keep.push({ cls: cls, at: [].indexOf.call(view.getElementsByClassName(cls), n), top: n.scrollTop }); }
    });
    [].forEach.call(view.querySelectorAll('input, textarea'), function (el) {
      var k = el.id || el.name; if (!k || el.type === 'hidden') return;
      fields[k] = { value: el.value, def: el.defaultValue, a: el.selectionStart, b: el.selectionEnd };
      if (el === active) focusKey = k;
    });
    var box = document.createElement('div');
    box.innerHTML = html;
    reuseImages(view, box);
    view.innerHTML = '';
    while (box.firstChild) view.appendChild(box.firstChild);
    if (view.firstElementChild) view.firstElementChild.classList.add('is-still');
    keep.forEach(function (k) { var n = view.getElementsByClassName(k.cls)[k.at]; if (n) n.scrollTop = k.top; });
    [].forEach.call(view.querySelectorAll('input, textarea'), function (el) {
      var k = el.id || el.name, o = k && fields[k]; if (!o) return;
      if (el.defaultValue === o.def) el.value = o.value;
      if (k === focusKey) { el.focus(); try { el.setSelectionRange(o.a, o.b); } catch (e) { /* field without selection */ } }
    });
  }
  var shownApp = null;
  function reportApp(id) {
    if (id === shownApp) return;
    shownApp = id;
    post('appChanged', { id: id });
  }

  function render() {
    if (!S.open) return;
    var inCall = (S.call && !S.callMin) || (VIEWS.call && window.Phone.Tel && window.Phone.Tel.state.fail);
    var fn = S.sub ? VIEWS[S.sub] : inCall ? VIEWS.call : S.locked ? VIEWS.lock : !S.app ? VIEWS.home : (VIEWS[S.app] || VIEWS.stub);
    var key = S.sub ? 'sub:' + S.sub : inCall ? 'call' : S.locked ? 'lock' : !S.app ? 'home' : 'app:' + S.app;
    var html = fn(), same = key === lastKey && !!view.firstElementChild;
    if (same && html === lastHtml) return;
    lastKey = key; lastHtml = html;
    reportApp(key.indexOf('app:') === 0 ? S.app : null);
    if (!same) view.innerHTML = html; else redraw(html);
    var first = view.firstElementChild;
    $('#status').style.color = first ? getComputedStyle(first).color : '';
    // the home bar is no child of the page, so its colour has to be handed over
    screen.style.setProperty('--bar', (first && getComputedStyle(first).getPropertyValue('--bar').trim()) || 'var(--p-fg)');
    tick();
    if (window.Phone.afterRender) window.Phone.afterRender();
  }

  function openSheet(html) { sheet.innerHTML = '<div class="sheet__box">' + html + '</div>'; sheet.classList.add('is-on'); }
  function closeSheet() { if (!sheet.classList.contains('is-on')) return; sheet.classList.remove('is-on'); sheet.innerHTML = ''; post('typing', { state: false }); }
  function setCallbar(on) { callbar.classList.toggle('is-on', !!on); }
  function sheetFilter(value) {
    var q = String(value || '').toLowerCase().trim(), digits = q.replace(/[^\d]/g, '');
    sheet.querySelectorAll('.row, .pick').forEach(function (row) {
      var text = row.textContent.toLowerCase();
      var hit = !q || text.indexOf(q) >= 0 || (digits.length > 1 && text.replace(/[^\d]/g, '').indexOf(digits) >= 0);
      row.style.display = hit ? '' : 'none';
    });
  }
  function sheetPick(value) {
    var digits = String(value || '').replace(/[^\d]/g, '');
    if (digits && digits.length === String(value || '').replace(/[\s()\-+]/g, '').length) return digits;
    var rows = [].filter.call(sheet.querySelectorAll('.row[data-n]'), function (row) { return row.style.display !== 'none'; });
    return rows.length ? rows[0].dataset.n : '';
  }
  var SEARCH = '<label class="search">' + ic('search').replace('<svg', '<svg width="17" height="17"') + ('<input data-in="sheet-q" placeholder="' + T("Search") + '" autocomplete="off"></label>');
  INPUTS['sheet-q'] = sheetFilter;
  INPUTS['set-text'] = function (value) { var el = document.getElementById('textVal'); if (el) el.textContent = Math.round(+value) + ' %'; };
  INPUTS['set-size'] = function (value) { var el = document.getElementById('sizeVal'); if (el) el.textContent = Math.round(+value) + ' %'; };
  screen.addEventListener('change', function (e) {
    if (e.target.dataset.in === 'set-text') { S.set.textScale = Math.max(80, Math.min(130, Math.round(+e.target.value / 5) * 5 || 100)); applySettings(); save(); return; }
    if (e.target.dataset.in !== 'set-size') return; S.set.size = Math.max(50, Math.min(80, Math.round(+e.target.value) || 62)); fit(); save();
  });
  INPUTS['set-vol'] = function (value) { S.set.vol = Math.max(0, Math.min(100, +value || 0)); var out = document.getElementById('volVal'); if (out) out.textContent = S.set.vol + ' %'; clearTimeout(volTimer); volTimer = setTimeout(function () { save(); if (window.PhoneSound) window.PhoneSound.note(S.set.tone || 'default', S.set.vol / 100); }, 350); };

  var hideTimer = null;
  function setOpen(state) {
    S.open = state;
    clearTimeout(hideTimer);
    if (state) {
      hidePeek();
      stage.classList.add('is-live');
      render();
      requestAnimationFrame(function () { requestAnimationFrame(function () { phone.classList.add('is-open'); }); });
    } else {
      reportApp(null);
      phone.classList.remove('is-open'); banner.classList.remove('is-on'); closeSheet();
      hideTimer = setTimeout(function () { stage.classList.remove('is-live'); view.innerHTML = ''; lastKey = null; lastHtml = null; }, 460);
    }
  }

  var peekTimer = null, liveTimer = null, bannerTimer = null, burst = 0, burstTimer = null;
  function hidePeek() {
    clearTimeout(peekTimer); peek.classList.remove('is-on');
    clearTimeout(liveTimer); liveTimer = setTimeout(function () { if (!peek.classList.contains('is-on')) peek.classList.remove('is-live'); }, 400);
  }
  function showPeek(o, sticky) {
    clearTimeout(liveTimer);
    peekCard.innerHTML = noteHtml(o);
    peek.style.setProperty('--rise', sticky ? '156px' : '138px');
    peek.classList.add('is-live');
    requestAnimationFrame(function () { requestAnimationFrame(function () { peek.classList.add('is-on'); }); });
    clearTimeout(peekTimer); if (!sticky) peekTimer = setTimeout(hidePeek, 3400);
  }
  function notify(o) {
    o.at = Date.now() / 1000;
    if (S.locked || !S.open) { S.notes.unshift(o); if (S.notes.length > 20) S.notes.length = 20; }
    if (S.set.dnd || (S.set.muted || []).indexOf(o.app) >= 0) return;
    burst++; clearTimeout(burstTimer); burstTimer = setTimeout(function () { burst = 0; }, 2500);
    var shown = burst > 1 ? { app: o.app, color: o.color, title: o.title, text: burst + (' ' + T("new notifications")) } : o;
    if (window.PhoneSound && !(S.call && S.call.state !== 'ringing')) {
      var tel = window.Phone.Tel, known = o.from && tel ? tel.contact(o.from) : null;
      var toneName = (known && known.tone) || (S.set.appTones || {})[o.app] || S.set.tone || 'default';
      window.PhoneSound.note(toneName, (S.set.vol == null ? 80 : S.set.vol) / 100 * 0.8);
      if ((S.set.vol == null ? 80 : S.set.vol) > 0) post('noteNear', { name: toneName });
    }
    if (S.open) {
      banner.innerHTML = '<div class="note">' + noteHtml(shown) + '<span class="note__when">' + T("now") + '</span></div>';
      banner.classList.add('is-on'); clearTimeout(bannerTimer);
      bannerTimer = setTimeout(function () { banner.classList.remove('is-on'); }, 3200);
      if (S.locked) render();
      return;
    }
    if (S.set.peek && !(S.call && S.call.state === 'ringing')) showPeek(shown);
  }

  function unlocked() {
    S.locked = false;
    if (S.resume) { var back = S.resume; S.resume = null; if (APPS[back]) ACT.open({ id: back }); }
    if (S.notes.length) { S.notes = []; rpc('seen'); }
  }
  function pinError(r) {
    if (r && r.why === 'lock') return (T("Too many tries. Locked for") + ' ') + (r.rest || 60) + (' ' + T("seconds."));
    if (r && r.why === 'wrong') return (T("Wrong code.") + ' ') + r.rest + (' ' + T("tries left."));
    return T("That did not work.");
  }
  function setPin(current, code) {
    rpc('pin', { current: current, new: code }).then(function (r) {
      if (r && r.ok) { S.data.pin = r.pin; S.sub = null; }
      else { S.pin.msg = pinError(r); S.pin.step = S.data.pin ? 0 : 1; }
      render();
    });
    return true;
  }
  var ACT = {
    unlock: function () { if (S.data.pin) { S.sub = 'pin'; S.pin = { code: '', msg: '' }; } else unlocked(); },
    home: function () { closeSheet(); S.folder = null; if (S.setPage) { clearTimeout(previewTimer); if (window.PhoneSound && !(S.call && S.call.state === 'ringing')) window.PhoneSound.ringStop(); S.setPage = null; } if (S.call && !S.callMin) { S.callMin = true; setCallbar(true); if (S.locked && !S.data.pin) S.locked = false; return; } if (S.sub === 'pinset') { S.sub = null; return; } if (S.locked) return ACT.unlock(); S.app = null; },
    page: function (d) { S.page = Number(d.p) || 0; },
    'pin-key': function (d) { if (S.pin.code.length < 6) S.pin.code += d.k; S.pin.msg = ''; },
    'pin-back': function () { S.pin.code = S.pin.code.slice(0, -1); },
    'pin-cancel': function () { S.sub = null; },
    'pin-off': function () { if (S.sub !== 'pinset' || S.pin.step !== 1) return; return setPin(S.pin.current, ''); },
    'pin-setup': function () { S.sub = 'pinset'; S.pin = { code: '', msg: '', step: S.data.pin ? 0 : 1, first: '', current: '' }; },
    'pin-ok': function () {
      var p = S.pin, code = p.code; p.code = '';
      if (S.sub === 'pin') {
        rpc('unlock', { pin: code }).then(function (r) {
          if (r && r.ok) { S.sub = null; unlocked(); }
          else p.msg = pinError(r);
          render();
        });
        return true;
      }
      if (p.step === 0) {
        if (!code) { p.msg = T("Enter your current code first."); return; }
        rpc('unlock', { pin: code }).then(function (r) {
          if (r && r.ok) { p.current = code; p.step = 1; p.msg = ''; }
          else p.msg = pinError(r);
          render();
        });
        return true;
      }
      if (p.step === 1) {
        if (code === '') { p.msg = T("The code needs 4 to 6 digits."); return; }
        if (!/^\d{4,6}$/.test(code)) { p.msg = T("The code needs 4 to 6 digits."); return; }
        p.first = code; p.step = 2; return;
      }
      if (code !== p.first) { p.msg = T("The codes do not match."); p.step = 1; return; }
      return setPin(p.current, code);
    },
    power: function () { post('close'); setOpen(false); return true; },
    open: function (d) { S.app = d.id; S.setPage = null; S.folder = null; },
    'set-ring': function () { soundSheet('rings', 'ring', T("Ringtone")); return true; },
    'set-tone': function () { soundSheet('tones', 'tone', T("Notification sound")); return true; },
    'set-sound': function (d) {
      S.set[d.k] = d.v; save();
      var vol = (S.set.vol == null ? 80 : S.set.vol) / 100, snd = window.PhoneSound;
      if (d.k === 'ring') { snd.ring(d.v, vol); clearTimeout(previewTimer); previewTimer = setTimeout(function () { if (!(S.call && S.call.state === 'ringing')) snd.ringStop(); }, 6000); soundSheet('rings', 'ring', T("Ringtone")); }
      else { snd.note(d.v, vol); soundSheet('tones', 'tone', T("Notification sound")); }
      return true;
    },
    'set-back': function () { clearTimeout(previewTimer); if (window.PhoneSound && !(S.call && S.call.state === 'ringing')) window.PhoneSound.ringStop(); var parent = S.setPage && S.setPage.parent, was = acting; S.setPage = null; if (parent && ACT[parent]) { acting = true; try { ACT[parent]({}); } finally { acting = was; } return true; } },
    sw: function (d) { S.set[d.k] = !S.set[d.k]; applyBars(); save(); },
    theme: function () { S.set.theme = theme() === 'dark' ? 'light' : 'dark'; applySettings(); save(); },
    case: function (d) { S.set.case = d.v; applySettings(); save(); },
    size: function (d) { S.set.size = +d.v; applySettings(); save(); }
  };
  screen.addEventListener('click', function (e) {
    if (e.target === sheet) { closeSheet(); return; }
    var el = e.target.closest('[data-act]'); if (!el || el.disabled) return;
    var fn = ACT[el.dataset.act]; if (!fn) return;
    acting = true;
    var quiet; try { quiet = fn(el.dataset, el); } finally { acting = false; }
    if (quiet !== true) render();
  });
  phone.addEventListener('click', function (e) { if (e.target.dataset.act === 'power') ACT.power(); });
  screen.addEventListener('submit', function (e) {
    e.preventDefault();
    var fn = FORMS[e.target.dataset.form]; if (fn) { acting = true; try { fn(e.target); } finally { acting = false; } }
  });
  screen.addEventListener('input', function (e) {
    var fn = INPUTS[e.target.dataset.in]; if (fn) fn(e.target.value, e.target);
  });
  document.addEventListener('focusin', function (e) { if (e.target.matches('input,textarea')) post('typing', { state: true }); });
  document.addEventListener('focusout', function (e) { if (e.target.matches('input,textarea')) post('typing', { state: false }); });
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape' || !S.open) return;
    if (sheet.classList.contains('is-on')) return closeSheet();
    if (S.setPage && S.app === 'settings' && !S.locked) { ACT['set-back'](); return render(); }
    post('close'); setOpen(false);
  });
  window.addEventListener('resize', fit);

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (typeof m.bars === 'number') applyBars(m.bars);
    if (m.type === 'open') {
      var last = S.app;
      S.data = m.data || {}; S.locked = true; S.app = null; S.sub = null;
      Object.assign(S.set, S.data.settings || {}); S.notes = S.data.notes || []; S.bars = S.data.bars;
      S.resume = S.set.homeOnOpen !== true && last && last !== 'camera' ? last : null;
      if (S.set.autolock === false && !S.data.pin) setTimeout(function () { if (S.open && S.locked && !S.sub) { unlocked(); render(); } }, 0);
      applySettings(); setOpen(true);
    }
    else if (m.type === 'signal') applyBars(m.bars);
    else if (m.type === 'close') setOpen(false);
    else if (m.type === 'notify') notify(m.data || {});
  });

  window.Phone = {
    streamHint: streamHint,
    S: S, VIEWS: VIEWS, ACT: ACT, FORMS: FORMS, INPUTS: INPUTS, APPS: APPS, post: post, rpc: rpc, render: render, ic: ic, esc: esc, bar: bar,
    tile: function (act, a, b, icon, label, attrs, f) { return '<button class="share__way" data-act="' + act + '" ' + (attrs || '') + '><span class="app__icon" style="--a:' + a + ';--b:' + b + ';--f:' + (f || '#fff') + '">' + ic(icon) + '</span><span>' + label + '</span></button>'; },
    appBtn: appBtn, save: save, widget: homeWidget, CASES: CASES, theme: theme, applySettings: applySettings, soundName: soundName, number: number, sheet: openSheet, closeSheet: closeSheet, page: openPage, pageBack: closePage, sheetPick: sheetPick, SEARCH: SEARCH, peekShow: showPeek, peekHide: hidePeek, callbar: setCallbar, noteHtml: noteHtml
  };

  applySettings();
  setInterval(function () { if (S.open || peek.classList.contains('is-on')) tick(); }, 15000);
})();
