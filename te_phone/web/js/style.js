(function () {
  'use strict';
  var P = window.Phone, S = P.S, phone = document.getElementById('phone'), scr = document.getElementById('screen'), peek = document.getElementById('peek');
  var sheet = document.getElementById('sheet'), cc = document.getElementById('cc');
  var esc = function (s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); };
  var recent = [];

  var nav = document.createElement('div');
  nav.className = 'navbar';
  nav.innerHTML = ('<button data-act="nav-recent" title="' + T("Recent") + '"><svg viewBox="0 0 24 24"><path d="M6 5v14M12 5v14M18 5v14"/></svg></button>') +
    ('<button data-act="home" title="' + T("Home screen") + '"><svg viewBox="0 0 24 24"><rect x="5" y="5" width="14" height="14" rx="5"/></svg></button>') +
    ('<button data-act="nav-back" title="' + T("Back") + '"><svg viewBox="0 0 24 24"><path d="M15 5l-7 7 7 7"/></svg></button>');
  scr.appendChild(nav);
  var rec = document.createElement('div');
  rec.className = 'recents';
  scr.insertBefore(rec, sheet);

  function style() { return S.set.style === 'android' ? 'android' : 'ios'; }
  function hide() { rec.classList.remove('is-on'); rec.innerHTML = ''; }
  function tile(id) {
    var a = P.APPS[id];
    return '<button class="app" data-act="recent-open" data-id="' + esc(id) + '"><span class="app__icon" style="--a:' + a.a + ';--b:' + a.b + ';--f:' + (a.f || '#fff') + '">' + (a.img ? '<img class="ic-img" src="' + esc(a.img) + '" alt="">' : P.ic(a.i)) + '</span><span class="app__name">' + esc(a.n) + '</span></button>';
  }
  function show() {
    var list = recent.filter(function (id) { return id !== S.app && P.APPS[id]; }).slice(0, 8);
    rec.innerHTML = ('<div class="fold-ov" data-act="recent-close"><div class="fold-panel"><div class="fold-name" readonly>' + T("Recent") + '</div>') +
      (list.length ? '<div class="fold-grid">' + list.map(tile).join('') + '</div>' : ('<div class="fold-hint">' + T("No app opened yet.") + '</div>')) + '</div></div>';
    rec.classList.add('is-on');
  }

  var apply = P.applyExtra;
  P.applyExtra = function () {
    if (apply) apply();
    var s = style();
    phone.dataset.style = s; if (peek) peek.dataset.style = s;
    if (s !== 'android') hide();
  };

  var open = P.ACT.open, home = P.ACT.home;
  P.ACT.open = function (d) {
    if (d && d.id) { recent = recent.filter(function (id) { return id !== d.id; }); recent.unshift(d.id); if (recent.length > 12) recent.length = 12; }
    hide();
    return open(d);
  };
  P.ACT.home = function (d) { hide(); return home(d); };
  P.ACT['nav-recent'] = function () { if (S.locked || (S.call && !S.callMin)) return true; if (rec.classList.contains('is-on')) hide(); else show(); return true; };
  P.ACT['recent-close'] = function () { hide(); return true; };
  P.ACT['recent-open'] = function (d) { hide(); P.ACT.open({ id: d.id }); };
  P.ACT['nav-back'] = function () {
    if (rec.classList.contains('is-on')) { hide(); return true; }
    if (sheet.classList.contains('is-on')) { P.closeSheet(); return true; }
    if (cc.classList.contains('is-on')) { P.ACT['cc-close'](); return true; }
    if (S.locked || (S.call && !S.callMin)) return true;
    if (S.folder) { S.folder = null; return; }
    if (S.edit) { S.edit = false; return; }
    var back = document.querySelector('#view .back, #view [data-act$="-back"]');
    if (back) { back.click(); return true; }
    if (S.app) { P.ACT.home({}); return; }
    return true;
  };
  P.ACT['set-style'] = function (d) { S.set.style = d.v === 'android' ? 'android' : 'ios'; P.applySettings(); P.save(); };
  window.addEventListener('message', function (e) { var m = e.data || {}; if (m.type === 'open' || m.type === 'close') hide(); });
})();
