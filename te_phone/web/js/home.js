(function () {
  'use strict';
  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic;
  var PER = 20, DOCK_MAX = 4;
  var scr = document.getElementById('screen'), view = document.getElementById('view');
  var down = null, drag = null, longPress = null, longPressFired = false, flipAt = 0, signature = '';

  function isFolder(x) { return !!x && typeof x === 'object' && x.folder === true; }
  function lay() { return S.set.layout; }
  function allEntries() { return lay().grid.concat(lay().dock); }
  function findFolder(id) { return allEntries().filter(function (x) { return isFolder(x) && x.id === id; })[0]; }
  function known() { return P.appIds().filter(function (id) { return P.APPS[id]; }); }
  function fixedApp(id) { var m = P.appMeta(id); return !!(m && m.system); }

  function defaultLayout() {
    var ids = known(), dock = ids.filter(function (id) { return (P.appMeta(id) || {}).dock; }).slice(0, DOCK_MAX);
    var hidden = (S.set.hidden || []).filter(function (id) { return ids.indexOf(id) >= 0 && dock.indexOf(id) < 0 && !fixedApp(id); });
    return { grid: ids.filter(function (id) { return dock.indexOf(id) < 0 && hidden.indexOf(id) < 0; }), dock: dock, hidden: hidden };
  }
  function reconcile(layout) {
    if (!layout || !Array.isArray(layout.grid) || !Array.isArray(layout.dock)) return defaultLayout();
    var ids = known(), seen = {};
    var clean = function (list) {
      var out = [];
      list.forEach(function (x) {
        if (typeof x === 'string') {
          if (ids.indexOf(x) >= 0 && !seen[x]) { seen[x] = true; out.push(x); }
        } else if (isFolder(x) && Array.isArray(x.apps)) {
          var apps = x.apps.filter(function (id) { return typeof id === 'string' && ids.indexOf(id) >= 0 && !seen[id]; });
          apps.forEach(function (id) { seen[id] = true; });
          if (apps.length > 1) out.push({ folder: true, id: String(x.id), name: String(x.name || T("Folder")), apps: apps });
          else if (apps.length === 1) out.push(apps[0]);
        }
      });
      return out;
    };
    var dock = clean(layout.dock).slice(0, DOCK_MAX), grid = clean(layout.grid);
    var hidden = (Array.isArray(layout.hidden) ? layout.hidden : []).filter(function (id) { return typeof id === 'string' && ids.indexOf(id) >= 0 && !seen[id] && !fixedApp(id); });
    hidden.forEach(function (id) { seen[id] = true; });
    ids.forEach(function (id) { if (!seen[id]) grid.push(id); });
    return { grid: grid, dock: dock, hidden: hidden };
  }
  function sync() {
    var sig = known().join(',');
    if (lay() && sig === signature) return;
    signature = sig;
    S.set.layout = reconcile(lay());
  }

  P.isHidden = function (id) { sync(); return lay().hidden.indexOf(id) >= 0; };
  P.hideApp = function (id) {
    sync();
    if (fixedApp(id) || !P.APPS[id]) return;
    var L = lay();
    var strip = function (list) {
      for (var i = list.length - 1; i >= 0; i -= 1) {
        var x = list[i];
        if (x === id) list.splice(i, 1);
        else if (isFolder(x) && x.apps.indexOf(id) >= 0) {
          x.apps = x.apps.filter(function (a) { return a !== id; });
          if (x.apps.length === 1) list[i] = x.apps[0]; else if (!x.apps.length) list.splice(i, 1);
        }
      }
    };
    strip(L.grid); strip(L.dock);
    L.hidden = L.hidden.filter(function (x) { return x !== id; }).concat(id);
    S.folder = null;
    P.save();
  };
  P.showApp = function (id) {
    sync();
    var L = lay();
    L.hidden = L.hidden.filter(function (x) { return x !== id; });
    if (P.APPS[id] && !allEntries().some(function (x) { return x === id || (isFolder(x) && x.apps.indexOf(id) >= 0); })) L.grid.push(id);
    P.save();
  };

  function appTile(id, zone, idx) {
    var a = P.APPS[id]; if (!a) return '';
    return '<button class="app" data-app="' + esc(id) + '" data-zone="' + zone + '" data-idx="' + idx + '"><span class="app__icon" style="--a:' + a.a + ';--b:' + a.b + ';--f:' + (a.f || '#fff') + '">' + (a.img ? '<img class="ic-img" src="' + esc(a.img) + '" alt="" draggable="false">' : ic(a.i)) +
      (a.badge && S.set.badges !== false ? '<span class="badge">' + (a.badge > 99 ? '99+' : a.badge) + '</span>' : '') +
      (S.edit && !fixedApp(id) ? '<i class="app__x" data-hide="' + esc(id) + ('" title="' + T("Remove from the home screen") + '">–</i>') : '') + '</span><span class="app__name">' + esc(a.n) + '</span></button>';
  }
  function folderTile(f, zone, idx) {
    var badge = 0; f.apps.forEach(function (id) { badge += (P.APPS[id] && P.APPS[id].badge) || 0; });
    return '<button class="app app--folder" data-folder="' + esc(f.id) + '" data-zone="' + zone + '" data-idx="' + idx + '"><span class="app__icon fold">' + f.apps.slice(0, 4).map(function (id) {
      var a = P.APPS[id]; return a ? '<span class="fold__mini" style="--a:' + a.a + ';--b:' + a.b + ';--f:' + (a.f || '#fff') + '">' + (a.img ? '' : ic(a.i)) + '</span>' : '';
    }).join('') + (badge && S.set.badges !== false ? '<span class="badge">' + (badge > 99 ? '99+' : badge) + '</span>' : '') + '</span><span class="app__name">' + esc(f.name) + '</span></button>';
  }
  function tile(it, zone, idx) { return typeof it === 'string' ? appTile(it, zone, idx) : folderTile(it, zone, idx); }

  P.VIEWS.home = function () {
    sync();
    var L = lay(), edit = S.edit === true;
    var pages = Math.max(1, Math.ceil(L.grid.length / PER));
    S.page = Math.max(0, Math.min(pages - 1, S.page || 0)); S.pages = pages;
    var dots = '', track = '';
    var pageHtml = function (n) { return L.grid.slice(n * PER, n * PER + PER).map(function (it, k) { return tile(it, 'grid', n * PER + k); }).join(''); };
    for (var i = 0; i < pages; i++) {
      dots += '<button type="button" class="' + (i === S.page ? 'is-on' : '') + '" data-page="' + i + '" title="' + T("Page") + ' ' + (i + 1) + '"></button>';
      track += '<div class="grid__page">' + pageHtml(i) + '</div>';
    }
    var f = S.folder && findFolder(S.folder);
    return '<section class="home' + (edit ? ' is-edit' : '') + '">' +
      (edit ? ('<div class="edit-bar"><span>' + T("Drag to move · drop on another icon to make a folder · drag into the dock at the bottom (at most") + ' ') + DOCK_MAX + (T(") · “–” removes an app") + '</span><button class="edit-done" data-act="home-done">' + T("Done") + '</button></div>') : S.set.widgets === false ? '' : P.widget()) +
      '<div class="grid" id="homeGrid" data-dropzone="grid"><div class="grid__track" data-track style="transform:translateX(' + (-S.page * 100) + '%)">' + track + '</div></div>' +
      '<div class="pagedots" data-dots' + (pages > 1 ? '' : ' hidden') + '>' + dots + '</div>' +
      '<div class="dock" data-dropzone="dock">' + L.dock.map(function (it, k) { return tile(it, 'dock', k); }).join('') + (edit && !L.dock.length ? ('<span class="dock__hint">' + T("Drag apps here") + '</span>') : '') + '</div>' +
      (f ? '<div class="fold-ov" data-foldclose><div class="fold-panel" data-dropzone="folder"><input class="fold-name" id="foldName" value="' + esc(f.name) + '" maxlength="24" ' + (edit ? '' : 'readonly') + ' data-fname autocomplete="off" spellcheck="false">' +
        '<div class="fold-grid">' + f.apps.map(function (id, k) { return appTile(id, 'folder', k); }).join('') + '</div>' +
        (edit ? ('<div class="fold-hint">' + T("Drag an app out of the folder to put it back on the home screen.") + '</div>') : '') + '</div></div>' : '') + '</section>';
  };

  function showPage(page, instant) {
    var track = view.querySelector('.home [data-track]'), dots = view.querySelector('.home [data-dots]');
    S.page = Math.max(0, Math.min((S.pages || 1) - 1, page));
    if (track) {
      if (instant) track.style.transition = 'none';
      track.style.transform = 'translateX(' + (-S.page * 100) + '%)';
      if (instant) { void track.offsetWidth; track.style.transition = ''; }
    }
    if (dots) [].forEach.call(dots.children, function (dot, i) { dot.classList.toggle('is-on', i === S.page); });
  }
  P.showPage = showPage;

  function toast(text) {
    var b = document.getElementById('banner'); if (!b) return;
    b.innerHTML = '<div class="note">' + P.noteHtml({ app: 'store', title: T("Home screen"), text: text }) + '</div>'; b.classList.add('is-on');
    setTimeout(function () { b.classList.remove('is-on'); }, 2600);
  }
  function scale() { return scr.getBoundingClientRect().width / scr.offsetWidth; }
  function tileAt(zone, idx) { return view.querySelector('.home [data-zone="' + zone + '"][data-idx="' + idx + '"]'); }
  function clearMarks() {
    view.querySelectorAll('.is-merge,.is-before,.is-after,.dz-on').forEach(function (x) { x.classList.remove('is-merge', 'is-before', 'is-after', 'dz-on'); });
  }
  function startDrag(d, ev) {
    var it = tileAt(d.zone, d.idx); if (!it) return null;
    var icon = it.querySelector('.app__icon'), r = icon.getBoundingClientRect(), sr = scr.getBoundingClientRect(), k = scale();
    var ghost = icon.cloneNode(true);
    ghost.classList.add('drag-ghost');
    ghost.style.width = icon.offsetWidth + 'px'; ghost.style.height = icon.offsetHeight + 'px';
    scr.appendChild(ghost);
    it.classList.add('is-dragging');
    return { zone: d.zone, idx: d.idx, folder: !!it.dataset.folder, ghost: ghost, k: k, sr: sr, ox: (ev.clientX - r.left) / k, oy: (ev.clientY - r.top) / k, target: null };
  }
  function moveDrag(d, ev) {
    d.ghost.style.transform = 'translate(' + ((ev.clientX - d.sr.left) / d.k - d.ox) + 'px,' + ((ev.clientY - d.sr.top) / d.k - d.oy) + 'px) scale(1.12)';
    clearMarks();
    d.target = null;
    var grid = view.querySelector('.home .grid'); if (!grid) return;
    if ((S.pages || 1) > 1 && d.zone !== 'folder') {
      var box = grid.getBoundingClientRect(), edge = 30 * d.k, now = Date.now();
      var dir = ev.clientY < box.bottom && ev.clientX < box.left + edge ? -1 : ev.clientY < box.bottom && ev.clientX > box.right - edge ? 1 : 0;
      if (!dir) flipAt = 0;
      else if (!flipAt) flipAt = now;
      else if (now - flipAt > 650) { flipAt = now; showPage(S.page + dir); }
    }
    var under = document.elementFromPoint(ev.clientX, ev.clientY);
    if (!under) return;
    var panel = view.querySelector('.fold-panel');
    if (panel && d.zone === 'folder' && !panel.contains(under)) { d.target = { type: 'out' }; grid.classList.add('dz-on'); return; }
    var t = under.closest('.home [data-zone]');
    if (t && !(t.dataset.zone === d.zone && +t.dataset.idx === d.idx)) {
      var r = t.querySelector('.app__icon').getBoundingClientRect();
      var cx = r.left + r.width / 2, cy = r.top + r.height / 2;
      var dist = Math.hypot(ev.clientX - cx, ev.clientY - cy) / d.k;
      if (dist < 20 && !d.folder && t.dataset.zone !== 'folder') { t.classList.add('is-merge'); d.target = { type: 'merge', zone: t.dataset.zone, idx: +t.dataset.idx }; return; }
      var after = ev.clientX > cx;
      t.classList.add(after ? 'is-after' : 'is-before');
      d.target = { type: 'insert', zone: t.dataset.zone, idx: +t.dataset.idx, after: after };
      return;
    }
    var z = under.closest('.home [data-dropzone]');
    if (z) { z.classList.add('dz-on'); d.target = { type: 'end', zone: z.dataset.dropzone }; }
  }
  function dropDrag(d) {
    d.ghost.remove();
    clearMarks();
    var target = d.target;
    if (!target) { P.render(); return; }
    var L = lay(), lists = { grid: L.grid, dock: L.dock };
    var fold = d.zone === 'folder' ? findFolder(S.folder) : null;
    var src = fold ? fold.apps[d.idx] : lists[d.zone][d.idx];
    var tgt = target.idx === undefined ? null : (target.zone === 'folder' ? (fold ? fold.apps[target.idx] : null) : lists[target.zone][target.idx]);
    if (src === undefined) { P.render(); return; }

    if (target.zone === 'dock' && d.zone !== 'dock' && target.type !== 'merge' && L.dock.length >= DOCK_MAX) {
      toast((T("The dock is full (at most") + ' ') + DOCK_MAX + ').');
      P.render();
      return;
    }
    if (target.zone === 'folder' && !fold) { P.render(); return; }

    if (fold) fold.apps.splice(d.idx, 1); else lists[d.zone].splice(d.idx, 1);

    if (target.type === 'out') {
      L.grid.push(src);
    } else if (target.type === 'merge') {
      var list = lists[target.zone], at = list.indexOf(tgt);
      if (isFolder(tgt)) tgt.apps.push(src);
      else if (at >= 0) list[at] = { folder: true, id: 'f' + Date.now(), name: T("Folder"), apps: [tgt, src] };
      else L.grid.push(src);
    } else if (target.type === 'insert') {
      var into = target.zone === 'folder' ? fold.apps : lists[target.zone];
      var pos = into.indexOf(tgt);
      if (pos < 0) pos = into.length; else if (target.after) pos += 1;
      into.splice(pos, 0, src);
    } else {
      (target.zone === 'folder' ? fold.apps : lists[target.zone]).push(src);
    }

    if (fold && fold.apps.length <= 1) {
      var where = L.grid.indexOf(fold) >= 0 ? L.grid : L.dock, spot = where.indexOf(fold);
      if (fold.apps.length === 1) where[spot] = fold.apps[0]; else where.splice(spot, 1);
      S.folder = null;
    }
    if (target.type === 'out') S.folder = null;
    P.save();
    P.render();
  }

  P.ACT['home-done'] = function () { S.edit = false; };
  P.resetLayout = function () { S.set.layout = null; signature = ''; sync(); P.save(); };

  view.addEventListener('click', function (e) {
    if (!e.target.closest('.home')) return;
    var dot = e.target.closest('[data-page]');
    if (dot) { showPage(Number(dot.dataset.page)); return; }
    if (e.target.hasAttribute('data-foldclose')) { S.folder = null; P.render(); return; }
    if (S.edit && !e.target.closest('[data-zone],.edit-bar,.fold-panel,.pagedots')) { S.edit = false; P.render(); }
  });
  view.addEventListener('change', function (e) {
    if (!e.target.matches('.home [data-fname]')) return;
    var f = findFolder(S.folder);
    if (f) { f.name = e.target.value.trim().replace(/[<>]/g, '').slice(0, 24) || T("Folder"); P.save(); }
  });
  view.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' && e.target.matches('.home [data-fname]')) e.target.blur();
  });
  view.addEventListener('contextmenu', function (e) {
    if (e.target.closest('.home [data-zone]')) { e.preventDefault(); S.edit = true; P.render(); }
  });
  view.addEventListener('pointerdown', function (e) {
    if (!e.target.closest('.home')) return;
    var gone = e.target.closest('[data-hide]');
    if (gone && e.button === 0) {
      e.preventDefault();
      var app = P.APPS[gone.dataset.hide];
      P.hideApp(gone.dataset.hide);
      toast((app ? app.n : T("The app")) + (' ' + T("is removed. You can get it back in the App Store.")));
      P.render();
      return;
    }
    var it = e.target.closest('[data-zone]');
    if (!it || e.button !== 0) return;
    down = { zone: it.dataset.zone, idx: +it.dataset.idx, app: it.dataset.app, folder: it.dataset.folder, x: e.clientX, y: e.clientY };
    longPressFired = false;
    clearTimeout(longPress);
    if (!S.edit) longPress = setTimeout(function () { longPressFired = true; S.edit = true; P.render(); }, 480);

    var move = function (ev) {
      if (!down) return;
      if (!drag && Math.hypot(ev.clientX - down.x, ev.clientY - down.y) > 6) {
        clearTimeout(longPress);
        if (S.edit) drag = startDrag(down, ev);
      }
      if (drag) moveDrag(drag, ev);
    };
    var up = function () {
      document.removeEventListener('pointermove', move);
      document.removeEventListener('pointerup', up);
      clearTimeout(longPress);
      if (drag) { var d = drag; drag = null; down = null; dropDrag(d); return; }
      var t = down;
      down = null;
      if (!t || longPressFired) return;
      if (t.folder) { S.folder = t.folder; P.render(); return; }
      if (S.edit || !t.app) return;
      S.folder = null;
      P.ACT.open({ id: t.app });
      P.render();
    };
    document.addEventListener('pointermove', move);
    document.addEventListener('pointerup', up);
  });

  var open = P.ACT.open, home = P.ACT.home;
  P.ACT.open = function (d) { S.edit = false; return open(d); };
  P.ACT.home = function (d) { S.edit = false; return home(d); };
  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'open') { signature = ''; S.edit = false; S.folder = null; }
    else if (m.type === 'close') { S.edit = false; if (drag) { drag.ghost.remove(); drag = null; } down = null; }
  });
})();
