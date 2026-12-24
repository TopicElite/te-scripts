(function () {
  'use strict';
  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic, Sound = window.PhoneSound;
  var cc = document.getElementById('cc'), dim = document.getElementById('dim'), wall = document.querySelector('#screen .wall');
  var WALLS = [['accent', T("Accent colour")], ['night', T("Night")], ['sand', T("Sand")], ['moss', T("Moss")], ['wine', T("Wine")], ['steel', T("Steel")]];
  // 'leaf' is the former id of 'accent'
  function wallId() { return !S.set.wall || S.set.wall === 'leaf' ? 'accent' : S.set.wall; }
  var X = { cc: false, light: false, saveTimer: null };

  function save() { clearTimeout(X.saveTimer); X.saveTimer = setTimeout(function () { P.rpc('save', S.set); }, 300); }
  function muted() { return S.set.muted || []; }
  function isLink(v) { return typeof v === 'string' && /^https:\/\/[\w.-]+\/[^\s"'<>()]*$/.test(v); }

  P.applyExtra = function () {
    var bright = S.set.bright == null ? 100 : S.set.bright, w = wallId();
    dim.style.opacity = String((100 - bright) / 100 * 0.75);
    if (isLink(w)) { wall.dataset.wall = 'bild'; wall.style.backgroundImage = 'url("' + w + '")'; }
    else { wall.dataset.wall = w; wall.style.backgroundImage = ''; }
  };

  /* ---------- Control centre ---------- */
  function ccHtml() {
    var b = function (act, extra, icon, on, title) { return '<button class="cc__b ' + (on ? 'is-on' : '') + '" data-act="' + act + '" ' + extra + '><span class="cc__i">' + ic(icon) + '</span><small>' + title + '</small></button>'; };
    var now = P.musicNow ? P.musicNow() : null;
    return '<div class="cc__box"><div class="cc__grid">' +
      b('sw', 'data-k="flight"', 'plane', S.set.flight, T("Airplane mode")) + b('sw', 'data-k="dnd"', 'moon', S.set.dnd, T("Do not disturb")) +
      b('light', '', 'torch', X.light, T("Flashlight")) + b('theme', '', 'sun', P.theme() === 'light', T("Light")) + b('streamer', '', 'eye', S.streamer, T("Streamer mode")) + b('cc-cam', '', 'cam', false, T("Camera")) + '</div>' +
      (now ? '<div class="cc__music"><img src="' + esc(now.thumb) + '" alt=""><span class="cc__song"><b>' + esc(now.title) + '</b><small>' + esc(now.author) + ('</small></span><span class="cc__ctl"><button data-act="song-prev" title="' + T("Back") + '">') + ic('prev') + '</button><button data-act="song-toggle" title="' + (now.on ? T("Pause") : T("Play")) + '">' + ic(now.on ? 'pause' : 'play') + ('</button><button data-act="song-next" title="' + T("Next") + '">') + ic('next') + '</button></span></div>' : '') +
      '<label class="cc__s">' + ic('spk') + '<input class="range" type="range" min="0" max="100" step="5" value="' + (S.set.vol == null ? 80 : S.set.vol) + '" data-in="set-vol"></label>' +
      '<label class="cc__s">' + ic('sun') + '<input class="range" type="range" min="30" max="100" step="5" value="' + (S.set.bright == null ? 100 : S.set.bright) + '" data-in="set-bright"></label></div>';
  }
  function drawCc(still) {
    cc.classList.toggle('is-on', X.cc);
    cc.innerHTML = X.cc ? ccHtml() : '';
    if (still && X.cc) cc.firstChild.style.animation = 'none';
  }
  P.ccRefresh = function () { if (X.cc) drawCc(true); };
  P.ACT.cc = function () { if (S.locked && S.data.pin) return true; X.cc = !X.cc; drawCc(); return true; };
  P.ACT['cc-close'] = function () { X.cc = false; drawCc(); return true; };
  P.ACT['cc-cam'] = function () {
    if (S.locked && S.data.pin) return true;
    X.cc = false; drawCc();
    if (S.locked) P.ACT.unlock();
    P.ACT.open({ id: 'camera' });
  };
  P.ACT.light = function () { X.light = !X.light; P.post('light', { state: X.light }); if (X.cc) { drawCc(true); return true; } };
  P.INPUTS['set-bright'] = function (value) { S.set.bright = Math.max(30, Math.min(100, +value || 100)); var el = document.getElementById('brightVal'); if (el) el.textContent = S.set.bright + ' %'; P.applyExtra(); save(); };
  cc.addEventListener('click', function (e) {
    if (e.target === cc) { X.cc = false; drawCc(); return; }
    if (e.target.closest('[data-act]')) setTimeout(P.ccRefresh, 0);
  });

  var after = P.afterRender;
  P.afterRender = function () { if (after) after(); if (X.cc) drawCc(true); };

  /* ---------- Lock screen ---------- */
  var lock = P.VIEWS.lock;
  P.VIEWS.lock = function () {
    var keys = '<div class="lock__keys"><button class="' + (X.light ? 'is-on' : '') + ('" data-act="light" title="' + T("Flashlight") + '">') + ic('torch') + ('</button><button data-act="cc-cam" title="' + T("Camera") + '">') + ic('cam') + '</button></div>';
    return lock().replace('<div class="lock__hint">', keys + '<div class="lock__hint">');
  };

  /* ---------- Settings ---------- */
  function wallName() { var w = wallId(); return isLink(w) ? T("Own picture") : (WALLS.filter(function (x) { return x[0] === w; })[0] || WALLS[0])[1]; }
  function nav(act, color, icon, text, right) { return '<button class="row" data-act="' + act + '"><span class="sicon" style="--c:' + color + '">' + ic(icon) + '</span><span class="row__t">' + text + '</span><span class="row__m">' + (right ? esc(right) + ' ' : '') + '<i class="chev">›</i></span></button>'; }
  function sw(key, on, act) { return '<button class="sw ' + (on ? 'is-on' : '') + '" data-act="' + (act || 'sw') + '" data-k="' + key + '" role="switch" aria-checked="' + !!on + '"></button>'; }
  function line(text, right, sub) { return '<div class="row" style="grid-template-columns:1fr auto"><span class="row__t">' + text + (sub ? '<small>' + sub + '</small>' : '') + '</span>' + right + '</div>'; }
  var THEMES = { dark: T("Dark"), light: T("Light"), auto: T("Automatic") };

  P.settingsExtra = function () {
    return '<div class="card"><div class="row"><span class="sicon" style="--c:#6b4fd0">' + ic('eye') + ('</span><span class="row__t">' + T("Streamer mode") + '</span><button class="sw ') + (S.streamer ? 'is-on' : '') + '" data-act="streamer" role="switch"></button></div></div>' +
      '<div class="card">' + nav('set-sounds', '#e0412f', 'bell', T("Sounds & microphone"), P.soundName('rings', S.set.ring)) + nav('set-mute', '#e08a1c', 'msg', T("Notifications"), muted().length ? muted().length + ' aus' : '') + '</div>' +
      '<div class="card">' + nav('set-wall', '#8e5cf7', 'pic', T("Wallpaper"), wallName()) + nav('set-home', '#f59e0b', 'store', T("Home screen"), '') + nav('set-display', '#2f80ed', 'sun', T("Display & brightness"), THEMES[S.set.theme] || T("Dark")) + nav('set-lock', '#6b7280', 'lock', T("Lock screen"), S.data.pin ? T("Code on") : T("No code")) + '</div>' +
      '<div class="card">' + nav('set-phone', '#3fbf52', 'phone', T("Phone"), '') + nav('set-info', '#6b7280', 'gear', 'Info', '') + '</div>';
  };

  function soundsHtml() {
    var vol = S.set.vol == null ? 80 : S.set.vol;
    return P.streamHint() + '<div class="card">' + nav('set-ring', '#e0412f', 'bell', T("Ringtone"), P.soundName('rings', S.set.ring)) + nav('set-tone', '#e08a1c', 'msg', T("Notification sound"), P.soundName('tones', S.set.tone)) + '</div>' +
      ('<h4>' + T("Volume") + '</h4><div class="card"><div class="row" style="grid-template-columns:auto 1fr auto"><span class="setp__ic">') + ic('spk') + '</span><input class="range" type="range" min="0" max="100" step="5" value="' + vol + '" data-in="set-vol"><b class="setp__val" id="volVal">' + vol + ' %</b></div></div>' +
      ('<p>' + T("For ringing and notifications. Single contacts and apps can have a sound of their own.") + '</p>') +
      ('<h4>' + T("Recording") + '</h4><div class="card">') + nav('set-mic', '#3fbf52', 'mic', T("Microphone"), micName()) + ('</div><p>' + T("This microphone records voice messages, voice memos and videos.") + '</p>');
  }
  P.ACT['set-sounds'] = function () { P.page(('<h3>' + T("Sounds & microphone") + '</h3>'), null, soundsHtml); return true; };

  function displayHtml() {
    var size = S.set.size || 62, bright = S.set.bright == null ? 100 : S.set.bright, cur = S.set.theme === 'auto' ? P.theme() : S.set.theme, text = Number(S.set.textScale) || 100;
    var cases = '<span class="swatches">' + P.CASES.map(function (c) { return '<button data-act="case" data-v="' + c[0] + '" class="' + (S.set.case === c[0] ? 'is-on' : '') + '" style="--c:' + c[1] + '" title="' + c[2] + '"></button>'; }).join('') + '</span>';
    return ('<h4>' + T("Appearance") + '</h4><div class="card"><div class="themes">') + [['light', T("Light")], ['dark', T("Dark")]].map(function (t) { return '<button class="themes__b ' + (cur === t[0] ? 'is-on' : '') + '" data-act="set-theme" data-v="' + t[0] + '"><span class="themes__mock themes__mock--' + t[0] + '"><i></i><i></i><i></i></span><span>' + t[1] + '</span><span class="themes__radio"></span></button>'; }).join('') + '</div>' +
      line(T("Automatic"), sw('auto', S.set.theme === 'auto', 'set-theme-auto'), T("dark at night, light by day")) + '</div>' +
      ('<h4>' + T("Style") + '</h4><div class="card"><div class="themes">') + [['ios', T("iOS style")], ['android', T("Android style")]].map(function (t) { return '<button class="themes__b ' + ((S.set.style === 'android' ? 'android' : 'ios') === t[0] ? 'is-on' : '') + '" data-act="set-style" data-v="' + t[0] + '"><span class="themes__mock forms__mock forms__mock--' + t[0] + '"><b></b><b></b><b></b></span><span>' + t[1] + '</span><span class="themes__radio"></span></button>'; }).join('') + '</div></div>' +
      ('<p>' + T("Changes the case, the camera and the controls at the bottom: a bar or three buttons for recent apps, home screen and back.") + '</p>') +
      ('<h4>' + T("Brightness") + '</h4><div class="card"><div class="row" style="grid-template-columns:auto 1fr auto"><span class="setp__ic">') + ic('sun') + '</span><input class="range" type="range" min="30" max="100" step="5" value="' + bright + '" data-in="set-bright"><b class="setp__val" id="brightVal">' + bright + ' %</b></div></div>' +
      ('<h4>' + T("Size of the phone") + '</h4><div class="card"><div class="row" style="grid-template-columns:auto 1fr auto auto"><span class="setp__sub">' + T("small") + '</span><input class="range" type="range" min="50" max="80" step="1" value="') + size + ('" data-in="set-size"><span class="setp__sub">' + T("large") + '</span><b class="setp__val" id="sizeVal">') + size + ' %</b></div></div>' +
      ('<h4>' + T("Motion") + '</h4><div class="card">') + line(T("Reduce motion"), sw('calm', S.set.calm === true, 'set-flag'), T("turns off transitions and animations")) + '</div>' +
      ('<h4>' + T("Text size") + '</h4><div class="card"><div class="row" style="grid-template-columns:auto 1fr auto auto"><span class="setp__sub">' + T("small") + '</span><input class="range" type="range" min="80" max="130" step="5" value="') + text + ('" data-in="set-text"><span class="setp__sub">' + T("large") + '</span><b class="setp__val" id="textVal">') + text + ' %</b></div></div>' +
      ('<h4>' + T("Case colour") + '</h4><div class="card"><div class="row" style="grid-template-columns:1fr">') + cases + '</div></div>';
  }
  P.ACT['set-display'] = function () { P.page(('<h3>' + T("Display & brightness") + '</h3>'), null, displayHtml); return true; };
  P.ACT['set-theme'] = function (d) { S.set.theme = d.v === 'light' ? 'light' : 'dark'; P.applySettings(); save(); };
  P.ACT['set-theme-auto'] = function () { S.set.theme = S.set.theme === 'auto' ? P.theme() : 'auto'; P.applySettings(); save(); };

  function lockHtml() {
    return '<div class="card">' + line(T("Lock when put away"), sw('autolock', S.set.autolock !== false, 'set-flag')) + '</div>' +
      ('<p>' + T("When this is off, the phone opens straight to the home screen. With a screen code the phone always stays locked.") + '</p>') +
      '<div class="card">' + nav('pin-setup', '#3fbf52', 'lock', T("Screen code"), S.data.pin ? T("On") : T("Off")) + '</div>' +
      ('<p>' + T("With a code the phone asks for it every time you pick it up.") + '</p>');
  }
  var TRUE_BY_DEFAULT = { autolock: true, widgets: true, badges: true, festive: true };
  P.ACT['set-flag'] = function (d) { S.set[d.k] = TRUE_BY_DEFAULT[d.k] ? S.set[d.k] === false : S.set[d.k] !== true; P.applySettings(); save(); };

  function homeHtml() {
    return '<div class="card">' + line(T("Show widgets"), sw('widgets', S.set.widgets !== false, 'set-flag')) + line(T("Badges on the icons"), sw('badges', S.set.badges !== false, 'set-flag'), T("shows unread items on the app")) + line(T("Always open on the home screen"), sw('homeOnOpen', S.set.homeOnOpen === true, 'set-flag'), T("otherwise the last app stays open")) + '</div>' +
      '<div class="card">' + nav('set-home-edit', '#f59e0b', 'store', T("Edit home screen"), '') + ('<button class="row" data-act="set-home-reset" style="grid-template-columns:1fr"><span class="row__t setp__red">' + T("Reset layout") + '</span></button></div>') +
      ('<p>' + T("Hold an app icon, then drag it. Dropping it on another icon makes a folder. The dock holds up to 4 apps or folders.") + '</p>') +
      '<div class="card">' + nav('set-home-store', '#0a84ff', 'store', T("Get and remove apps"), 'App Store') + '</div>';
  }
  P.ACT['set-home'] = function () { P.page(('<h3>' + T("Home screen") + '</h3>'), null, homeHtml); return true; };
  P.ACT['set-home-edit'] = function () { P.ACT.home({}); S.edit = true; };
  P.ACT['set-home-reset'] = function () { P.resetLayout(); note(T("The layout is reset.")); };
  P.ACT['set-home-store'] = function () { P.ACT.open({ id: 'store' }); };
  function note(text) {
    var b = document.getElementById('banner'); if (!b) return;
    b.innerHTML = '<div class="note">' + P.noteHtml({ app: 'settings', title: T("Settings"), text: text }) + '</div>'; b.classList.add('is-on');
    setTimeout(function () { b.classList.remove('is-on'); }, 2600);
  }
  var DEFAULTS = { theme: 'dark', case: 'graphite', peek: true, dnd: false, flight: false, size: 62, bright: 100, wall: 'accent', vol: 80, ring: 'default', tone: 'default', appTones: {}, muted: [], hideId: false, festive: true, widgets: true, badges: true, homeOnOpen: false, autolock: true, calm: false, textScale: 100 };
  P.ACT['set-defaults'] = function () {
    P.sheet(('<h3>' + T("Reset settings?") + '</h3><p>' + T("Wallpaper, display, sounds and switches go back to factory settings.") + '</p><div class="csheet__acts"><button class="lbtn" data-act="sheet-close">' + T("Cancel") + '</button><button class="lbtn lbtn--stop" data-act="set-defaults-go">' + T("Reset") + '</button></div>'));
    return true;
  };
  P.ACT['set-defaults-go'] = function () { P.closeSheet(); Object.assign(S.set, JSON.parse(JSON.stringify(DEFAULTS))); P.applySettings(); save(); note(T("Everything is reset.")); };

  P.ACT['set-lock'] = function () { P.page(('<h3>' + T("Lock screen") + '</h3>'), null, lockHtml); return true; };

  function phoneHtml() {
    return '<div class="card">' + line(T("Hide my number"), sw('hideId', S.set.hideId), T("People you call do not see your number")) + '</div>' +
      '<div class="card">' + nav('set-blocked', '#e0412f', 'x', T("Blocked numbers"), '') + '</div>' +
      '<div class="card">' + nav('tel-share-me', '#3fbf52', 'share', T("Share my contact card"), '') + '<button class="row" data-act="set-copy"><span class="sicon" style="--c:#2f8cf2">' + ic('phone') + ('</span><span class="row__t">' + T("Copy my number") + '</span><span class="row__m">') + esc(P.number()) + '</span></button></div>';
  }
  P.ACT['set-phone'] = function () { P.page(('<h3>' + T("Phone") + '</h3>'), null, phoneHtml); return true; };

  function infoHtml() {
    var first = String(S.data.name || '').split(' ')[0];
    var rows = [[T("Name"), (T("Phone of") + ' ') + (first || T("you"))], [T("Model"), 'TE Phone'], [T("Maker"), 'TopicElite'], ['Version', S.data.version || ''], [T("Owner"), S.data.name || ''], [T("Number"), P.number()], [T("Close with"), S.data.key ? (T("key") + ' ') + String(S.data.key).toUpperCase() + (' ' + T("or Escape")) : 'Escape']];
    return '<div class="card">' + rows.map(function (r) { return '<div class="row" style="grid-template-columns:1fr auto"><span class="row__t">' + r[0] + '</span><span class="row__m">' + esc(r[1]) + '</span></div>'; }).join('') + '</div>' +
      ('<div class="card"><button class="row" data-act="set-defaults" style="grid-template-columns:1fr"><span class="row__t setp__red">' + T("Reset settings") + '</span></button></div>') +
      ('<p>' + T("Puts wallpaper, display, sounds and switches back to factory settings. Apps, folders and your data stay.") + '</p>');
  }
  P.ACT['set-info'] = function () { P.page('<h3>Info</h3>', null, infoHtml); return true; };

  var wallPhotos = null;
  function wallSheet(photos) {
    if (photos) wallPhotos = photos; else photos = wallPhotos;
    var cur = wallId();
    P.page(('<h3>' + T("Wallpaper") + '</h3><div class="walls">') + WALLS.map(function (x) { return '<button class="walls__b ' + (cur === x[0] ? 'is-on' : '') + '" data-act="set-wall-pick" data-v="' + x[0] + '"><i class="wall" data-wall="' + x[0] + '"></i>' + x[1] + '</button>'; }).join('') + '</div>' +
      ('<p>' + T("From your photos") + '</p><div class="attach__photos">') + (photos === null ? ('<p>' + T("Loading photos …") + '</p>') : photos.length ? photos.map(function (p) { return '<button type="button" class="' + (cur === p.link ? 'is-on' : '') + '" data-act="set-wall-pick" data-v="' + esc(p.link) + '"><img src="' + esc(p.link) + '" loading="lazy" alt=""></button>'; }).join('') : ('<p>' + T("You have no photos yet.") + '</p>')) + '</div>' +
      ('<form class="csheet--form" data-form="set-wall-link"><label class="field"><span>' + T("Picture by link (https)") + '</span><input name="u" maxlength="300" autocomplete="off" placeholder="https://…"></label><div class="csheet__acts"><button class="lbtn lbtn--go">' + T("Apply") + '</button></div></form>') +
      (S.data.season === 'xmas' ? '<div class="card">' + line(T("Christmas decoration"), sw('festive', S.set.festive !== false, 'set-flag'), T("Snow and fairy lights")) + '</div>' : '') +
      ('<p>' + T("The wallpaper is for the home screen and the lock screen. For a picture of your own, take a photo from your gallery or paste a picture link.") + '</p>'));
  }
  P.ACT['set-wall'] = function () { wallSheet(null); P.rpc('photoList').then(function (rows) { wallSheet(rows || []); }); return true; };
  P.ACT['set-wall-pick'] = function (d) { S.set.wall = d.v; P.applyExtra(); save(); wallSheet(null); return true; };
  P.FORMS['set-wall-link'] = function (form) { var u = form.elements.u.value.trim(); if (!isLink(u)) return; S.set.wall = u; P.applyExtra(); save(); wallSheet(null); };

  function setStreamer(on) {
    S.streamer = on === true;
    if (Sound) Sound.streamer(S.streamer);
    if (X.cc) drawCc(true);
    if (S.open) P.render();
    window.dispatchEvent(new CustomEvent('phone-streamer', { detail: S.streamer }));
  }
  P.ACT.streamer = function () { P.post('streamer', { state: !S.streamer }).then(setStreamer); return true; };
  function toneName(id) { var hit = Sound.tones().filter(function (x) { return x[0] === id; })[0]; return hit ? hit[1] : T("As set"); }
  function appToneSheet(id) {
    var cur = (S.set.appTones || {})[id] || '';
    P.page(('<h3>' + T("Sound for") + ' ') + esc(P.APPS[id] ? P.APPS[id].n : id) + '</h3>' + [['', T("As set")]].concat(Sound.tones()).map(function (x) { return '<button class="row" data-act="set-app-tone-pick" data-id="' + esc(id) + '" data-v="' + x[0] + '"><span></span><span class="row__t">' + esc(x[1]) + '</span><span class="row__m">' + (cur === x[0] ? '✓' : '') + '</span></button>'; }).join('') +
      '', 'set-mute');
  }
  P.ACT['set-app-tone'] = function (d) { appToneSheet(d.id); return true; };
  P.ACT['set-app-tone-pick'] = function (d) {
    var map = Object.assign({}, S.set.appTones || {});
    if (d.v) { map[d.id] = d.v; Sound.note(d.v, (S.set.vol == null ? 80 : S.set.vol) / 100); } else delete map[d.id];
    S.set.appTones = map; save(); appToneSheet(d.id); return true;
  };
  function muteHtml() {
    var list = P.appIds().map(function (id) { return [id, P.APPS[id] ? P.APPS[id].n : id]; }).sort(function (a, b) { return a[1] < b[1] ? -1 : 1; });
    return '<div class="card">' + line(T("Show notifications briefly"), sw('peek', S.set.peek), T("at the bottom of the screen")) + ('</div><h4>' + T("Per app") + '</h4><div class="card">') + list.map(function (x) { var off = muted().indexOf(x[0]) >= 0; return '<div class="row" style="grid-template-columns:1fr auto auto"><span class="row__t">' + esc(x[1]) + '</span><button class="lbtn" data-act="set-app-tone" data-id="' + esc(x[0]) + '">' + esc(toneName((S.set.appTones || {})[x[0]])) + '</button><button class="sw ' + (off ? '' : 'is-on') + '" data-act="set-mute-app" data-id="' + esc(x[0]) + '" role="switch"></button></div>'; }).join('') + ('</div><p>' + T("Muted apps still show the badge on the icon, but make no sound.") + '</p>');
  }
  P.ACT['set-mute'] = function () { P.page(('<h3>' + T("Notifications") + '</h3>'), null, muteHtml); return true; };
  P.ACT['set-mute-app'] = function (d) { var list = muted().slice(), i = list.indexOf(d.id); if (i >= 0) list.splice(i, 1); else list.push(d.id); S.set.muted = list; save(); };

  function blockedSheet(rows) {
    P.page(('<h3>' + T("Blocked numbers") + '</h3>') + (rows === null ? ('<p>' + T("Loading …") + '</p>') : rows.length ? rows.map(function (r) { return '<div class="row"><span></span><span class="row__t">' + esc(P.Tel.label(r.number)) + '</span><button class="lbtn" data-act="set-unblock" data-n="' + esc(r.number) + ('">' + T("Unblock") + '</button></div>'); }).join('') : ('<p>' + T("You have not blocked any number.") + '</p>')) +
      '');
  }
  function loadBlocked() { P.rpc('blocked').then(function (rows) { blockedSheet(rows || []); }); }
  P.ACT['set-blocked'] = function () { blockedSheet(null); loadBlocked(); return true; };
  P.ACT['set-unblock'] = function (d) { P.rpc('block', { number: d.n, state: false }).then(loadBlocked); return true; };

  function micSheet(list) {
    var cur = '', curName = ''; try { cur = localStorage.getItem('tePhoneMic') || ''; curName = cur ? localStorage.getItem('tePhoneMicName') || '' : ''; } catch (e) { cur = ''; }
    P.page(('<h3>' + T("Microphone") + '</h3><p>' + T("For voice messages, voice memos and videos.") + '</p><div class="card">') + (list === null ? ('<p>' + T("Looking for devices …") + '</p>') : [{ deviceId: '', label: T("Default") }].concat(list).map(function (m, i) { return '<button class="row" data-act="set-mic-pick" data-v="' + esc(m.deviceId) + '" data-n="' + esc(m.label || (T("Microphone") + ' ') + i) + '"><span></span><span class="row__t">' + esc(m.label || (T("Microphone") + ' ') + i) + '</span><span class="row__m">' + (cur === m.deviceId || (curName && m.deviceId && m.label === curName) ? '✓' : '') + '</span></button>'; }).join('')) +
      '</div>', 'set-sounds');
  }
  P.ACT['set-mic'] = function () {
    micSheet(null);
    var md = navigator.mediaDevices;
    if (!md || !md.enumerateDevices) { micSheet([]); return true; }
    var listAll = function () { return md.enumerateDevices().then(function (all) { micSheet(all.filter(function (x) { return x.kind === 'audioinput' && x.deviceId && x.deviceId !== 'default'; })); }); };
    md.getUserMedia({ audio: true }).then(function (stream) { stream.getTracks().forEach(function (t) { t.stop(); }); return listAll(); }).catch(listAll);
    return true;
  };
  P.ACT['set-mic-pick'] = function (d) { try { if (d.v) { localStorage.setItem('tePhoneMic', d.v); localStorage.setItem('tePhoneMicName', d.n || T("Microphone")); } else { localStorage.removeItem('tePhoneMic'); localStorage.removeItem('tePhoneMicName'); } } catch (e) { /* no storage */ } P.ACT['set-mic'](); return true; };
  function micName() { var n = ''; try { n = localStorage.getItem('tePhoneMic') ? localStorage.getItem('tePhoneMicName') || T("Own") : ''; } catch (e) { n = ''; } return n || T("Default"); }
  P.micChoice = function () { var id = ''; try { id = localStorage.getItem('tePhoneMic') || ''; } catch (e) { id = ''; } return id ? { deviceId: id } : true; };
  P.getMic = function () {
    var md = navigator.mediaDevices;
    if (!md || !md.getUserMedia) return Promise.reject(new Error('nomic'));
    var id = '', name = '';
    try { id = localStorage.getItem('tePhoneMic') || ''; name = id ? localStorage.getItem('tePhoneMicName') || '' : ''; } catch (e) { id = ''; }
    return md.getUserMedia({ audio: true }).then(function (base) {
      if (!id || !md.enumerateDevices) return base;
      return md.enumerateDevices().then(function (all) {
        var ins = all.filter(function (x) { return x.kind === 'audioinput'; });
        var hit = ins.filter(function (x) { return x.deviceId === id; })[0] || ins.filter(function (x) { return name && x.label === name; })[0];
        if (!hit) return base;
        if (hit.deviceId !== id) try { localStorage.setItem('tePhoneMic', hit.deviceId); } catch (e) { }
        var t = base.getAudioTracks()[0], now = t && t.getSettings ? t.getSettings().deviceId : '';
        if (now === hit.deviceId) return base;
        return md.getUserMedia({ audio: { deviceId: { exact: hit.deviceId } } }).then(function (s) { base.getTracks().forEach(function (x) { x.stop(); }); return s; }, function () { return base; });
      }, function () { return base; });
    });
  };

  P.ACT['set-copy'] = function () {
    var area = document.createElement('textarea');
    area.value = String(S.data.number || ''); area.style.position = 'fixed'; area.style.opacity = '0';
    document.body.appendChild(area); area.select();
    try { document.execCommand('copy'); } catch (e) { /* not possible */ }
    area.remove();
    if (Sound) Sound.once('key', 0.5);
    return true;
  };

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'open') { X.cc = false; drawCc(); P.applyExtra(); P.post('streamer', { get: true }).then(setStreamer); }
    else if (m.type === 'streamer') setStreamer(m.state === true);
    else if (m.type === 'boot') P.post('streamer', { get: true }).then(function (on) { S.streamer = on === true; if (Sound) Sound.streamer(S.streamer); });
    else if (m.type === 'close') { X.cc = false; drawCc(); }
    else if (m.type === 'light') { X.light = m.state === true; if (X.cc) drawCc(); }
  });
  P.applyExtra();
})();
