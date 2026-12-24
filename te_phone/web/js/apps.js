(function () {
  'use strict';

  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic, Sound = window.PhoneSound;
  var A = { list: [], byId: {}, places: null, weather: null, alarms: [], clockTab: 'alarm', sw: { on: false, base: 0, sum: 0 }, timer: { end: 0, left: 300, handle: null }, calc: { cur: '0', prev: null, op: null, fresh: true }, tick: null, alarmTimer: null };
  var INFO = {
    phone: T("Calls, contacts and call history"), messages: T("Messages and groups"), settings: T("Set up your phone"), store: T("Get and remove apps"),
    clock: T("Alarms, stopwatch and timer"), calc: T("Quick sums"), memos: T("Record, listen and share"), music: T("Your songs from YouTube"),
    maps: T("Saved places and waypoints"), weather: T("Weather where you are")
  };
  var WEATHER = { EXTRASUNNY: T("Sunny"), CLEAR: T("Clear"), NEUTRAL: T("Fair"), SMOG: T("Haze"), FOGGY: T("Fog"), CLOUDS: T("Cloudy"), OVERCAST: T("Overcast"), CLEARING: T("Clearing"), RAIN: T("Rain"), THUNDER: T("Thunderstorm"), SNOWLIGHT: T("Light snow"), SNOW: T("Snow"), BLIZZARD: T("Blizzard"), XMAS: T("Snow"), HALLOWEEN: T("Gloomy") };

  function small(name, size) { return ic(name).replace('<svg', '<svg width="' + size + '" height="' + size + '"'); }
  function two(n) { return ('0' + n).slice(-2); }
  function hidden() { return S.set.hidden || []; }
  function isHidden(id) { return P.isHidden ? P.isHidden(id) : hidden().indexOf(id) >= 0; }

  /* ---------- App list ---------- */
  function setApps(list) {
    A.list = list || []; A.byId = {};
    A.list.forEach(function (app) {
      A.byId[app.id] = app;
      if (app.extern) P.APPS[app.id] = { n: app.name, i: app.icon || 'store', img: app.image, a: app.color[0], b: app.color[1], f: app.color[2], extern: true };
      if (app.frame && !P.VIEWS[app.id]) P.VIEWS[app.id] = frameView;
    });
  }
  P.appDraft = function (app, data) { if (!P.APPS[app]) return false; P.ACT.open({ id: app }); A.draft = { app: app, data: data }; P.render(); return true; };
  P.mailDraft = function (draft) { return P.appDraft('email', { compose: draft }); };
  P.appMeta = function (id) { return A.byId[id] || null; };
  P.appIds = function () { return A.list.map(function (a) { return a.id; }); };
  P.grid = function () { return A.list.filter(function (a) { return !a.dock && !isHidden(a.id) && P.APPS[a.id]; }).map(function (a) { return a.id; }); };
  P.dock = function () { return A.list.filter(function (a) { return a.dock && P.APPS[a.id]; }).map(function (a) { return a.id; }); };

  /* ---------- Embedded apps ---------- */
  // The corners of the device for a page in a frame: read from the stylesheet, so phone.css stays the only place that has them.
  var RADII = ['panel', 'ctrl', 'chip', 'btn-sm', 'btn', 'btn-lg', 'switch', 'sheet'];
  P.frameRadii = function () {
    var cs = getComputedStyle(document.getElementById('screen'));
    return RADII.map(function (k) { return k + ':' + (cs.getPropertyValue('--te-r-' + k).trim() || '0'); }).join(',');
  };
  function frameView() {
    var app = A.byId[S.app], f = app.frame;
    var own = f.resource === 'te_apps', scale = own ? (S.scale || 1) : 1;
    if (A.frameFor !== S.app) { A.frameFor = S.app; A.frameScale = scale; }
    var src = 'https://cfx-nui-' + f.resource + '/' + f.page + '?phone=1&theme=' + P.theme() + '&text=' + (Number(S.set.textScale) || 100) + (P.festive && P.festive() ? '&festive=1' : '') + '&radii=' + encodeURIComponent(P.frameRadii()) + (own ? '&scale=' + A.frameScale : '');
    return '<section class="appwin frame" style="' + (f.bar ? '--app-bg:' + f.bar : '') + '"><iframe id="appFrame" src="' + esc(src) + '" allow="autoplay; clipboard-write; microphone"' + (own ? ' data-own="1"' : '') + '></iframe></section>';
  }
  P.frameScale = function () {
    var frame = document.getElementById('appFrame'), s = S.scale || 1;
    if (!frame || !frame.dataset.own) return;
    frame.style.width = (100 * s) + '%'; frame.style.height = (100 * s) + '%';
    frame.style.transform = 'scale(' + (1 / s) + ')';
    if (frame.contentWindow) frame.contentWindow.postMessage({ kitScale: s }, '*');
  };
  function hookFrame() {
    var frame = document.getElementById('appFrame'); if (!frame || frame.dataset.hooked) return;
    frame.dataset.hooked = '1';
    P.frameScale();
    P.post('typing', { state: true });
    frame.addEventListener('load', function () {
      try {
        var doc = frame.contentDocument; if (!doc) return;
        doc.body.dataset.theme = P.theme();
        doc.addEventListener('keydown', function (e) { if (e.key === 'Escape') { e.preventDefault(); P.ACT.power(); } });
        doc.addEventListener('focusin', function (e) { if (/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) P.post('typing', { state: true }); });
        doc.addEventListener('focusout', function (e) { if (/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) P.post('typing', { state: false }); });
        P.post('typing', { state: false });
      } catch (err) { /* cross-origin frame: input stays with the phone */ }
    });
  }

  /* ---------- App Store ---------- */
  P.VIEWS.store = function () {
    var rows = A.list.filter(function (a) { return P.APPS[a.id]; }).map(function (a) {
      var m = P.APPS[a.id], off = isHidden(a.id);
      return '<div class="row"><span class="app__icon store__icon" style="--a:' + m.a + ';--b:' + m.b + ';--f:' + (m.f || '#fff') + '">' + (m.img ? '<img class="ic-img" src="' + esc(m.img) + '" alt="">' : ic(m.i)) + '</span><span><div class="row__t">' + esc(m.n) + '</div><div class="row__s">' + esc(a.summary || INFO[a.id] || '') + '</div></span>' +
        (a.system || a.dock ? ('<span class="row__m">' + T("Built in") + '</span>') : '<button class="lbtn ' + (off ? 'lbtn--go' : '') + '" data-act="store-toggle" data-id="' + a.id + '">' + (off ? T("Get") : T("Remove")) + '</button>') + '</div>';
    }).join('');
    return '<section class="appwin store">' + P.bar('App Store') + ('<div class="body"><div class="store__lead">' + T("All apps for your phone. Removed apps keep their data and can be added again at any time. On the home screen, hold an icon to move the icons or make folders.") + '</div>') + rows + '<div style="height:40px"></div></div></section>';
  };
  P.ACT['store-toggle'] = function (d) { if (P.isHidden(d.id)) P.showApp(d.id); else P.hideApp(d.id); };

  /* ---------- Map ---------- */
  function loadPlaces() { return P.rpc('placeList').then(function (r) { A.places = r || []; }); }
  // bounds and picture of the map from the setting map (boot); without a picture a neutral grid
  var MAP = { x0: -4151, x1: 4854, y0: -5104, y1: 8415, image: null };
  function mapRatio() { return (MAP.y1 - MAP.y0) / (MAP.x1 - MAP.x0); }
  function mapLayer() {
    if (MAP.image) return '<img class="map__img" src="' + esc(MAP.image) + '" alt="" draggable="false">';
    var sx = (1000 / (MAP.x1 - MAP.x0) * 100).toFixed(4), sy = (1000 / (MAP.y1 - MAP.y0) * 100).toFixed(4);
    var ox = (((-MAP.x0) % 1000) / (MAP.x1 - MAP.x0) * 100).toFixed(4), oy = ((MAP.y1 % 1000) / (MAP.y1 - MAP.y0) * 100).toFixed(4);
    return '<div class="map__grid" style="background-size:' + sx + '% ' + sy + '%;background-position:' + ox + '% ' + oy + '%"></div>';
  }
  var MV = { tab: 'map', zoom: 3, cx: 0.46, cy: 0.62, me: null, firms: null, poll: null, centered: false };
  function frac(x, y) { return { fx: (x - MAP.x0) / (MAP.x1 - MAP.x0), fy: (MAP.y1 - y) / (MAP.y1 - MAP.y0) }; }
  function mark(kind, id, x, y, inner, title) {
    var f = frac(x, y);
    if (f.fx < 0 || f.fx > 1 || f.fy < 0 || f.fy > 1) return '';
    return '<button class="mk mk--' + kind + '" data-act="map-pin" data-k="' + kind + '" data-id="' + esc(id) + '" title="' + esc(title) + '" style="left:' + (f.fx * 100).toFixed(3) + '%;top:' + (f.fy * 100).toFixed(3) + '%">' + inner + '</button>';
  }
  function mapPlace() {
    var box = document.getElementById('mapBox'), inn = document.getElementById('mapIn'); if (!box || !inn) return;
    var bw = box.clientWidth, bh = box.clientHeight, w = bw * MV.zoom, h = w * mapRatio();
    var left = bw / 2 - MV.cx * w, top = bh / 2 - MV.cy * h;
    left = w <= bw ? (bw - w) / 2 : Math.min(0, Math.max(bw - w, left));
    top = h <= bh ? (bh - h) / 2 : Math.min(0, Math.max(bh - h, top));
    MV.cx = (bw / 2 - left) / w; MV.cy = (bh / 2 - top) / h;
    inn.style.width = w + 'px'; inn.style.height = h + 'px'; inn.style.transform = 'translate(' + left.toFixed(1) + 'px,' + top.toFixed(1) + 'px)';
  }
  function mapMe() {
    var el = document.getElementById('mapMe'); if (!el) return;
    if (!MV.me) { el.hidden = true; return; }
    var f = frac(MV.me.x, MV.me.y);
    el.hidden = false; el.style.left = (f.fx * 100) + '%'; el.style.top = (f.fy * 100) + '%';
    el.firstChild.style.transform = 'rotate(' + (-(MV.me.h || 0)) + 'deg)';
  }
  function mapPoll() {
    clearInterval(MV.poll);
    var ask = function () {
      if (!S.open || S.app !== 'maps') { clearInterval(MV.poll); MV.poll = null; return; }
      P.post('position').then(function (p) {
        if (!p || typeof p.x !== 'number') return;
        MV.me = p;
        if (!MV.centered) { MV.centered = true; var f = frac(p.x, p.y); MV.cx = f.fx; MV.cy = f.fy; mapPlace(); }
        mapMe();
      });
    };
    ask(); MV.poll = setInterval(ask, 1500);
  }
  function mapHook() {
    var box = document.getElementById('mapBox'); if (!box) return;
    mapPlace(); mapMe();
    if (box.dataset.hooked) return;
    box.dataset.hooked = '1';
    var drag = null;
    box.addEventListener('pointerdown', function (e) { if (e.target.closest('.map__ctl')) return; drag = { x: e.clientX, y: e.clientY, cx: MV.cx, cy: MV.cy, moved: false }; });
    window.addEventListener('pointermove', function (e) {
      if (!drag || !box.isConnected) return;
      var k = S.scale || 1, dx = (e.clientX - drag.x) / k, dy = (e.clientY - drag.y) / k, w = box.clientWidth * MV.zoom;
      if (Math.abs(dx) + Math.abs(dy) > 5) drag.moved = true;
      if (!drag.moved) return;
      MV.cx = drag.cx - dx / w; MV.cy = drag.cy - dy / (w * mapRatio()); mapPlace();
    });
    window.addEventListener('pointerup', function () { if (drag && drag.moved) box.dataset.moved = String(Date.now()); drag = null; });
    box.addEventListener('click', function (e) { if (Date.now() - Number(box.dataset.moved || 0) < 250) { e.stopPropagation(); e.preventDefault(); } }, true);
    box.addEventListener('wheel', function (e) { e.preventDefault(); MV.zoom = Math.max(1, Math.min(10, MV.zoom * (e.deltaY < 0 ? 1.25 : 0.8))); mapPlace(); }, { passive: false });
  }
  P.VIEWS.maps = function () {
    var body;
    if (MV.tab === 'map') {
      var firms = (MV.firms || []).map(function (f) { return mark('firm', f.job, f.x, f.y, f.icon ? '<img src="' + esc(f.icon) + '" alt="" draggable="false">' : small('svc', 14), f.name); }).join('');
      var places = (A.places || []).map(function (p) { return mark('place', p.id, p.x, p.y, small('pin', 16), p.name); }).join('');
      body = '<div class="map" id="mapBox"><div class="map__in" id="mapIn">' + mapLayer() + firms + places + '<span class="mk mk--me" id="mapMe" hidden><i></i></span></div>' +
        ('<div class="map__ctl"><button data-act="map-zoom" data-d="1" title="' + T("Closer") + '">+</button><button data-act="map-zoom" data-d="-1" title="' + T("Further away") + '">−</button><button data-act="map-me" title="' + T("To me") + '">') + small('pin', 18) + '</button></div></div>';
    } else if (MV.tab === 'places') {
      var rows = (A.places || []).map(function (p) {
        return '<button class="row" data-act="place-open" data-id="' + p.id + '"><span class="sicon" style="--c:#2f8f6d">' + ic('pin') + '</span><span><div class="row__t">' + esc(p.name) + ('</div><div class="row__s">' + T("Saved place") + '</div></span><span class="row__m"></span></button>');
      }).join('');
      body = '<div class="body"><button class="maps__here" data-act="place-new">' + small('pin', 20) + (T("Save current place") + '</button>') +
        (!A.places ? ('<div class="empty">' + T("Loading places …") + '</div>') : rows || '<div class="empty">' + small('map', 44) + ('<b>' + T("No saved places") + '</b>' + T("Save your location to set a waypoint there later.") + '</div>')) + '</div>';
    } else {
      var list = (MV.firms || []).map(function (f) {
        return '<button class="row" data-act="map-pin" data-k="firm" data-id="' + esc(f.job) + '"><span class="sicon mk__logo" style="--c:#d49a2a">' + (f.icon ? '<img src="' + esc(f.icon) + '" alt="">' : ic('svc')) + '</span><span><div class="row__t">' + esc(f.name) + '</div><div class="row__s">' + esc(f.place || T("Company")) + '</div></span><span class="row__m"></span></button>';
      }).join('');
      body = '<div class="body">' + (!MV.firms ? ('<div class="empty">' + T("Loading companies …") + '</div>') : list || ('<div class="empty"><b>' + T("No companies listed") + '</b></div>')) + '</div>';
    }
    var tabs = [['map', 'map', T("Map")], ['places', 'pin', T("Places")], ['firms', 'svc', T("Companies")]];
    return ('<section class="appwin maps"><header class="appbar"><h2>' + T("Map") + '</h2><span class="appbar__r"><button data-act="place-new" title="' + T("Save place") + '">') + ic('plus') + '</button></span></header>' + body + '<nav class="tabs">' + tabs.map(function (t) {
      return '<button data-act="map-tab" data-t="' + t[0] + '" class="' + (MV.tab === t[0] ? 'is-on' : '') + '">' + ic(t[1]) + t[2] + '</button>';
    }).join('') + '</nav></section>';
  };
  function firmOf(job) { return (MV.firms || []).filter(function (f) { return f.job === job; })[0]; }
  Object.assign(P.ACT, {
    'map-tab': function (d) { MV.tab = d.t; },
    'map-zoom': function (d) { MV.zoom = Math.max(1, Math.min(10, MV.zoom * (d.d === '1' ? 1.5 : 1 / 1.5))); mapPlace(); return true; },
    'map-me': function () { if (MV.me) { var f = frac(MV.me.x, MV.me.y); MV.cx = f.fx; MV.cy = f.fy; if (MV.zoom < 3) MV.zoom = 3; mapPlace(); } return true; },
    'map-pin': function (d) {
      if (d.k === 'place') return P.ACT['place-open']({ id: d.id });
      var f = firmOf(d.id); if (!f) return true;
      var fid = 'data-id="' + esc(f.job) + '"';
      P.sheet('<h3>' + esc(f.name) + '</h3>' + (f.place ? '<p>' + esc(f.place) + '</p>' : '') + '<div class="share__ways share__ways--mid">' + P.tile('map-way', '#5fd58a', '#1f9d55', 'pin', T("Waypoint"), fid) + P.tile('map-show', '#7fd88a', '#2f8f6d', 'map', T("On the map"), fid) + P.tile('map-share', '#9aa3b2', '#5b6474', 'share', T("Share"), fid) + '</div>');
      return true;
    },
    'map-way': function (d) { var f = firmOf(d.id); P.closeSheet(); if (f) P.post('waypoint', { x: f.x, y: f.y }); return true; },
    'map-show': function (d) { var f = firmOf(d.id); P.closeSheet(); if (!f) return true; var c = frac(f.x, f.y); MV.tab = 'map'; MV.cx = c.fx; MV.cy = c.fy; MV.zoom = Math.max(MV.zoom, 5); },
    'map-share': function (d) { var f = firmOf(d.id); if (f && P.share) P.share({ kind: 'location', title: f.name, place: { x: f.x, y: f.y, name: f.name } }); return true; }
  });
  function placeOf(id) { return (A.places || []).filter(function (p) { return String(p.id) === String(id); })[0]; }
  Object.assign(P.ACT, {
    'place-new': function () { P.sheet(('<form class="csheet--form" data-form="place-save"><h3 style="margin-left:0">' + T("Save place") + '</h3><label class="field"><span>' + T("Name") + '</span><input name="name" maxlength="50" autocomplete="off"></label><div class="field__msg" id="placeMsg"></div><div class="csheet__acts"><button type="button" class="lbtn" data-act="sheet-close">' + T("Cancel") + '</button><button class="lbtn lbtn--go">' + T("Save") + '</button></div></form>')); return true; },
    'place-open': function (d) {
      var p = placeOf(d.id); if (!p) return true;
      var pid = 'data-id="' + p.id + '"';
      P.sheet('<h3>' + esc(p.name) + ('</h3><p>' + T("Saved place") + '</p><div class="share__ways share__ways--mid">') + P.tile('place-way', '#5fd58a', '#1f9d55', 'pin', T("Waypoint"), pid) + P.tile('place-share', '#9aa3b2', '#5b6474', 'share', T("Share"), pid) + P.tile('place-delete', '#ff7a6b', '#d0342c', 'trash', T("Delete"), pid) + '</div>');
      return true;
    },
    'place-way': function (d) { var p = placeOf(d.id); P.closeSheet(); if (p) P.post('waypoint', { x: p.x, y: p.y }); return true; },
    'place-share': function (d) { var p = placeOf(d.id); if (p && P.share) P.share({ kind: 'location', title: p.name, place: { x: p.x, y: p.y, name: p.name } }); return true; },
    'place-delete': function (d) { P.closeSheet(); P.rpc('placeDelete', { id: +d.id }).then(function () { loadPlaces().then(P.render); }); return true; }
  });
  P.FORMS['place-save'] = function (form) {
    P.rpc('placeSave', { name: form.elements.name.value.trim() }).then(function (r) {
      if (r && r.ok) { P.closeSheet(); loadPlaces().then(P.render); return; }
      var m = document.getElementById('placeMsg'); if (m) m.textContent = r && r.why === 'limit' ? T("You cannot save more than 100 places.") : T("Please enter a name.");
    });
  };

  /* ---------- Weather ---------- */
  P.VIEWS.weather = function () {
    var w = A.weather;
    if (w === null) return '<section class="appwin weather">' + P.bar(T("Weather")) + ('<div class="body empty">' + T("Loading weather …") + '</div></section>');
    if (!w) return '<section class="appwin weather">' + P.bar(T("Weather")) + ('<div class="body empty"><b>' + T("No weather data") + '</b>' + T("The weather service is not answering right now.") + '</div></section>');
    var next = (w.forecast || []).filter(function (f) { return w.minute == null || f.at > w.minute; }).slice(0, 6).map(function (f) {
      return '<div class="wx__slot"><span>' + two(Math.floor(f.at / 60) % 24) + ':' + two(f.at % 60) + '</span><b>' + Math.round(f.temperature) + '°</b><small>' + esc(WEATHER[f.weather] || f.weather || '') + '</small></div>';
    }).join('');
    var place = function (n) { return String(n || '').toLowerCase().replace(/(^|[\s-])\S/g, function (c) { return c.toUpperCase(); }); };
    var wind = w.wind == null ? '' : w.wind < 0.3 ? T("Calm") : w.wind < 3 ? T("Light wind") : w.wind < 6 ? T("Moderate wind") : w.wind < 9 ? T("Strong wind") : T("Storm");
    var now = new Date(), clock = two(now.getHours()) + ':' + two(now.getMinutes());
    var others = (w.places || []).map(function (p) {
      return '<div class="wx__city"><span>' + esc(place(p.name)) + '</span><small>' + esc(WEATHER[p.weather] || p.weather || '') + '</small><b>' + (p.temperature != null ? Math.round(p.temperature) + '°' : '–') + '</b></div>';
    }).join('');
    return '<section class="appwin weather">' + P.bar(T("Weather")) + '<div class="body"><div class="wx__now"><div class="wx__place">' + esc(place(w.name) || 'Los Santos') + '</div><div class="wx__temp">' + (w.temperature != null ? Math.round(w.temperature) + '°' : '–') + '</div><div class="wx__what">' + esc(WEATHER[w.weather] || w.weather || '') + (wind ? ' · ' + wind : '') + '</div></div>' +
      (w.heat ? ('<div class="wx__warn">' + T("Heat wave in your area") + '</div>') : '') +
      '<div class="wx__clock"><b data-clock>' + clock + '</b><span>' + esc(now.toLocaleDateString(T.dateLocale(), { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })) + '</span></div>' +
      (next ? ('<h3>' + T("Later") + '</h3><div class="wx__row">') + next + '</div>' : '') +
      (others ? ('<h3>' + T("Other places") + '</h3><div class="wx__cities">') + others + '</div>' : '') + '</div></section>';
  };

  /* ---------- Calculator ---------- */
  function calcShow() { var c = A.calc, n = String(c.cur); return n.length > 11 ? String(Number(Number(n).toPrecision(9))) : n; }
  function calcDo() {
    var c = A.calc, a = Number(c.prev), b = Number(c.cur), r = b;
    if (c.op === '+') r = a + b; else if (c.op === '−') r = a - b; else if (c.op === '×') r = a * b; else if (c.op === '÷') r = b === 0 ? NaN : a / b;
    c.cur = isFinite(r) ? String(Math.round(r * 1e9) / 1e9) : T("Error"); c.prev = null; c.op = null; c.fresh = true;
  }
  P.VIEWS.calc = function () {
    var keys = ['C', '±', '%', '÷', '7', '8', '9', '×', '4', '5', '6', '−', '1', '2', '3', '+', '0', '.', '='];
    return '<section class="appwin calc"><div class="calc__out">' + esc(calcShow().replace('.', T.decimal())) + '</div><div class="calc__keys">' + keys.map(function (k) {
      var cls = /[÷×−+=]/.test(k) ? 'is-op' : /[C±%]/.test(k) ? 'is-fn' : '';
      return '<button class="' + cls + (k === '0' ? ' is-wide' : '') + (A.calc.op === k && A.calc.fresh ? ' is-on' : '') + '" data-act="calc" data-k="' + k + '">' + (k === '.' ? T.decimal() : k) + '</button>';
    }).join('') + '</div></section>';
  };
  P.ACT.calc = function (d) {
    var c = A.calc, k = d.k;
    if (c.cur === T("Error") && k !== 'C') c.cur = '0';
    if (/\d/.test(k)) { c.cur = c.fresh || c.cur === '0' ? k : (c.cur.length < 12 ? c.cur + k : c.cur); c.fresh = false; }
    else if (k === '.') { if (c.fresh) { c.cur = '0.'; c.fresh = false; } else if (c.cur.indexOf('.') < 0) c.cur += '.'; }
    else if (k === 'C') { A.calc = { cur: '0', prev: null, op: null, fresh: true }; }
    else if (k === '±') c.cur = String(-Number(c.cur));
    else if (k === '%') c.cur = String(Number(c.cur) / 100);
    else if (k === '=') { if (c.op) calcDo(); }
    else { if (c.op && !c.fresh) calcDo(); c.prev = A.calc.cur; A.calc.op = k; A.calc.fresh = true; }
  };

  /* ---------- Clock ---------- */
  function swTime() { var s = A.sw, ms = s.sum + (s.on ? Date.now() - s.base : 0); return two(Math.floor(ms / 60000)) + ':' + two(Math.floor(ms / 1000) % 60) + T.decimal() + two(Math.floor(ms / 10) % 100); }
  function timerLeft() { var t = A.timer; return t.end ? Math.max(0, Math.ceil((t.end - Date.now()) / 1000)) : t.left; }
  function timerText() { var s = timerLeft(); return two(Math.floor(s / 60)) + ':' + two(s % 60); }
  P.VIEWS.clock = function () {
    var body = '';
    if (A.clockTab === 'alarm') {
      body = (A.alarms || []).map(function (a) {
        return '<div class="row"><span></span><button class="clock__time" data-act="alarm-edit" data-id="' + a.id + '">' + two(a.hours) + ':' + two(a.minutes) + '<small>' + esc(a.label || T("Alarm")) + '</small></button><button class="sw ' + (a.enabled ? 'is-on' : '') + '" data-act="alarm-toggle" data-id="' + a.id + '" role="switch"></button></div>';
      }).join('') || '<div class="empty">' + small('clock', 44) + ('<b>' + T("No alarm") + '</b>' + T("Set one with the plus.") + '</div>');
    } else if (A.clockTab === 'watch') {
      body = '<div class="clock__big" id="swOut">' + swTime() + ('</div><div class="clock__acts"><button class="lbtn" data-act="sw-reset">' + T("Reset") + '</button><button class="lbtn ') + (A.sw.on ? 'lbtn--stop' : 'lbtn--go') + '" data-act="sw-toggle">' + (A.sw.on ? T("Stop") : 'Start') + '</button></div>';
    } else {
      body = '<div class="clock__big" id="tmOut">' + timerText() + '</div>' + (A.timer.end ? '' : '<div class="clock__steps">' + [1, 5, 10, 15, 30, 60].map(function (m) { return '<button class="lbtn ' + (A.timer.left === m * 60 ? 'is-on' : '') + '" data-act="tm-set" data-m="' + m + '">' + m + (' ' + T("min") + '</button>'); }).join('') + '</div>') +
        '<div class="clock__acts"><button class="lbtn ' + (A.timer.end ? 'lbtn--stop' : 'lbtn--go') + '" data-act="tm-toggle">' + (A.timer.end ? T("Cancel") : 'Start') + '</button></div>';
    }
    var tabs = [['alarm', 'bell', T("Alarm")], ['watch', 'clock', T("Stopwatch")], ['timer', 'hold', 'Timer']];
    return ('<section class="appwin clock"><header class="appbar"><h2>' + T("Clock") + '</h2><span class="appbar__r">') + (A.clockTab === 'alarm' ? ('<button data-act="alarm-new" title="' + T("New alarm") + '">') + ic('plus') + '</button>' : '') + '</span></header><div class="body">' + body + '</div><nav class="tabs">' + tabs.map(function (t) {
      return '<button data-act="clock-tab" data-t="' + t[0] + '" class="' + (A.clockTab === t[0] ? 'is-on' : '') + '">' + ic(t[1]) + t[2] + '</button>';
    }).join('') + '</nav></section>';
  };
  function alarmSheet(a) {
    a = a || { hours: new Date().getHours(), minutes: 0, label: '' };
    P.sheet('<form class="csheet--form" data-form="alarm-save"><h3 style="margin-left:0">' + (a.id ? T("Edit alarm") : T("New alarm")) + '</h3><input type="hidden" name="id" value="' + (a.id || '') + ('"><div class="alarm__time"><label class="field"><span>' + T("Hour") + '</span><input name="h" type="number" min="0" max="23" value="') + a.hours + ('"></label><label class="field"><span>' + T("Minute") + '</span><input name="m" type="number" min="0" max="59" value="') + a.minutes + '"></label></div>' +
      ('<label class="field"><span>' + T("Name") + '</span><input name="label" maxlength="50" value="') + esc(a.label || '') + '" autocomplete="off"></label><div class="csheet__acts">' + (a.id ? '<button type="button" class="lbtn lbtn--stop" data-act="alarm-delete" data-id="' + a.id + ('">' + T("Delete") + '</button>') : '') + ('<button type="button" class="lbtn" data-act="sheet-close">' + T("Cancel") + '</button><button class="lbtn lbtn--go">' + T("Save") + '</button></div></form>'));
  }
  function alarmOf(id) { return (A.alarms || []).filter(function (a) { return String(a.id) === String(id); })[0]; }
  function setAlarms(list) { if (Array.isArray(list)) A.alarms = list; schedule(); }
  function schedule() {
    clearTimeout(A.alarmTimer); A.alarmTimer = null;
    var now = new Date(), best = null;
    (A.alarms || []).forEach(function (a) {
      if (!a.enabled) return;
      var t = new Date(now); t.setHours(a.hours, a.minutes, 0, 0); if (t <= now) t.setDate(t.getDate() + 1);
      if (!best || t < best.t) best = { t: t, a: a };
    });
    if (!best) return;
    A.alarmTimer = setTimeout(function () { ring(best.a.label || T("Alarm"), two(best.a.hours) + ':' + two(best.a.minutes)); schedule(); }, Math.min(best.t - now, 2147000000));
  }
  function ring(title, text) {
    window.postMessage({ type: 'notify', data: { app: 'clock', title: title, text: text } }, '*');
    if (S.set.dnd) return;
    Sound.ring(S.set.ring || 'default', 0.8); setTimeout(function () { if (!(S.call && S.call.state === 'ringing')) Sound.ringStop(); }, 12000);
  }
  function ticking(on) {
    clearInterval(A.tick); A.tick = null; if (!on) return;
    A.tick = setInterval(function () {
      if (!S.open || S.app !== 'clock') return ticking(false);
      var s = document.getElementById('swOut'); if (s) s.textContent = swTime();
      var t = document.getElementById('tmOut'); if (t) t.textContent = timerText();
    }, 70);
  }
  Object.assign(P.ACT, {
    'clock-tab': function (d) { A.clockTab = d.t; ticking(d.t !== 'alarm' && (A.sw.on || A.timer.end)); },
    'alarm-new': function () { alarmSheet(null); return true; },
    'alarm-edit': function (d) { alarmSheet(alarmOf(d.id)); return true; },
    'alarm-toggle': function (d) { var a = alarmOf(d.id); if (!a) return; a.enabled = a.enabled ? 0 : 1; P.rpc('alarmSave', { id: a.id, hours: a.hours, minutes: a.minutes, label: a.label, enabled: !!a.enabled }).then(setAlarms); schedule(); },
    'alarm-delete': function (d) { P.closeSheet(); P.rpc('alarmDelete', { id: +d.id }).then(function (r) { setAlarms(r); P.render(); }); return true; },
    'sw-toggle': function () { var s = A.sw; if (s.on) { s.sum += Date.now() - s.base; s.on = false; } else { s.base = Date.now(); s.on = true; } ticking(s.on || A.timer.end); },
    'sw-reset': function () { A.sw = { on: false, base: 0, sum: 0 }; },
    'tm-set': function (d) { A.timer.left = +d.m * 60; },
    'tm-toggle': function () {
      var t = A.timer; clearTimeout(t.handle);
      if (t.end) { t.end = 0; } else { t.end = Date.now() + t.left * 1000; t.handle = setTimeout(function () { t.end = 0; ring('Timer', T("Time is up.")); if (S.open && S.app === 'clock') P.render(); }, t.left * 1000); }
      ticking(A.sw.on || t.end);
    }
  });
  P.FORMS['alarm-save'] = function (form) {
    var h = Math.max(0, Math.min(23, parseInt(form.elements.h.value, 10) || 0)), m = Math.max(0, Math.min(59, parseInt(form.elements.m.value, 10) || 0));
    var old = alarmOf(form.elements.id.value);
    P.rpc('alarmSave', { id: form.elements.id.value ? +form.elements.id.value : undefined, hours: h, minutes: m, label: form.elements.label.value.trim(), enabled: old ? !!old.enabled : true }).then(function (r) { P.closeSheet(); setAlarms(r); P.render(); });
  };

  /* ---------- Wiring ---------- */
  var open = P.ACT.open;
  P.ACT.open = function (d) {
    open(d);
    A.draft = d.ref && A.byId[d.id] && A.byId[d.id].frame ? { app: d.id, data: { open: String(d.ref) } } : null;
    if (d.id === 'maps') { MV.centered = false; loadPlaces().then(function () { if (S.app === 'maps') P.render(); }); P.rpc('mapFirms').then(function (r) { MV.firms = r || []; if (S.app === 'maps') P.render(); }); mapPoll(); }
    else if (d.id === 'weather') { A.weather = null; P.rpc('weather').then(function (r) { A.weather = r || false; if (S.app === 'weather') P.render(); }); }
    else if (d.id === 'clock') ticking(A.clockTab !== 'alarm' && (A.sw.on || A.timer.end));
  };
  function pickPhoto(id) {
    A.photoFor = id;
    P.sheet('<h3>' + T("Choose a photo") + '</h3><div class="attach__photos" id="kitPhotos"><p>' + T("Loading photos …") + '</p></div>');
    P.rpc('photoList').then(function (rows) {
      var box = document.getElementById('kitPhotos');
      if (!box) return;
      rows = rows || [];
      box.innerHTML = rows.length ? rows.map(function (p) { return '<button type="button" data-act="kit-photo" data-u="' + esc(p.link) + '"><img src="' + esc(p.link) + '" loading="lazy" alt=""></button>'; }).join('') : '<p>' + T("You have no photos yet. Take one with the camera.") + '</p>';
    });
  }
  P.ACT['kit-photo'] = function (d) {
    var frame = document.getElementById('appFrame');
    if (frame && frame.contentWindow && A.photoFor) frame.contentWindow.postMessage({ phoneKit: 'photo', id: A.photoFor, link: d.u }, '*');
    A.photoFor = null;
    P.closeSheet();
    return true;
  };

  var home = P.ACT.home;
  P.ACT.home = function (d) { if (A.byId[S.app] && A.byId[S.app].frame) P.post('typing', { state: false }); return home(d); };
  P.afterRender = function () { hookFrame(); mapHook(); };

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.phoneKit) {
      var frame = document.getElementById('appFrame');
      if (!frame || e.source !== frame.contentWindow) return;
      if (m.phoneKit === 'ready') { P.post('typing', { state: false }); if (A.draft && S.app === A.draft.app) { var draft = A.draft; A.draft = null; setTimeout(function () { if (frame.contentWindow) frame.contentWindow.postMessage({ phoneApp: draft.app, payload: { app: draft.app, data: draft.data } }, '*'); }, 300); } }
      else if (m.phoneKit === 'typing') P.post('typing', { state: m.state === true });
      else if (m.phoneKit === 'photo' && Number(m.id) > 0) pickPhoto(Number(m.id));
      else if (m.phoneKit === 'close') P.ACT.power();
      else if (m.phoneKit === 'share' && m.item && P.share) { var it = m.item; P.share({ kind: 'share', app: S.app, title: String(it.title || P.APPS[S.app].n).slice(0, 80), text: String(it.text || '').slice(0, 140), image: typeof it.image === 'string' ? it.image : null, ref: String(it.ref || '').slice(0, 60), note: typeof it.note === 'string' ? it.note.slice(0, 2000) : undefined }); }
      else if (m.phoneKit === 'live' && P.Live) { if (m.start) { P.camWant = 'live'; P.ACT.open({ id: 'camera' }); P.render(); } else if (Number(m.id) > 0) P.Live.watch(Number(m.id)); }
      else if (m.phoneKit === 'message' && /^\d{3,15}$/.test(String(m.number || ''))) { P.ACT.open({ id: 'messages' }); if (P.ACT['msg-to']({ n: String(m.number) }) !== true) P.render(); }
      else if (m.phoneKit === 'tone') { if (m.dark === true) document.getElementById('screen').style.setProperty('--bar', '#fff'); }
      else if (m.phoneKit === 'home') { P.ACT.home({}); P.render(); }
      else if (m.phoneKit === 'badge') { if (P.APPS[S.app]) P.APPS[S.app].badge = Math.max(0, Math.min(999, Number(m.count) || 0)); }
      else if (m.phoneKit === 'toast') window.postMessage({ type: 'notify', data: { app: S.app, title: String(m.title || '').slice(0, 60), text: String(m.text || '').slice(0, 140) } }, '*');
      return;
    }
    if (m.type === 'open') { setApps(m.data && m.data.apps); setAlarms(m.data && m.data.alarms); }
    else if (m.type === 'boot') { if (m.data && m.data.settings) Object.assign(S.set, m.data.settings); if (m.data && m.data.map) { var mp = m.data.map; MAP = { x0: +mp.x0 || MAP.x0, x1: +mp.x1 || MAP.x1, y0: +mp.y0 || MAP.y0, y1: +mp.y1 || MAP.y1, image: typeof mp.image === 'string' ? mp.image : null }; } setAlarms(m.data && m.data.alarms); if (m.data && m.data.unread != null) S.data.unread = m.data.unread; }
    else if (m.type === 'app') { var f = document.getElementById('appFrame'); if (f && S.app === m.id && f.contentWindow) f.contentWindow.postMessage({ phoneApp: m.id, payload: m.payload }, '*'); }
    else if (m.type === 'apps') {
      setApps(m.apps);
      if (S.open) { if (S.app && P.APPS[S.app] && P.APPS[S.app].extern && !A.byId[S.app]) P.ACT.home({}); P.render(); }
    }
    else if (m.type === 'close') { ticking(false); }
  });
})();
