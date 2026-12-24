(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic, $ = T.$;

  const isFolder = (x) => x && typeof x === 'object' && x.folder === true;
  const allEntries = () => st.layout.grid.concat(st.layout.dock);
  const findFolder = (id) => allEntries().find((x) => isFolder(x) && x.id === id);

  T.defaultLayout = (dock) => {
    const ids = st.apps.map((a) => a.id);
    const d = (dock || []).filter((id) => ids.includes(id)).slice(0, st.dockMax);
    return { grid: ids.filter((id) => !d.includes(id)), dock: d, hidden: [] };
  };

  T.reconcile = (layout, dock) => {
    if (!layout || !Array.isArray(layout.grid) || !Array.isArray(layout.dock)) return T.defaultLayout(dock);
    const known = new Set(st.apps.map((a) => a.id));
    const seen = new Set();
    const clean = (list) => {
      const out = [];
      list.forEach((x) => {
        if (typeof x === 'string') {
          if (known.has(x) && !seen.has(x)) { seen.add(x); out.push(x); }
        } else if (isFolder(x) && Array.isArray(x.apps)) {
          const apps = x.apps.filter((id) => typeof id === 'string' && known.has(id) && !seen.has(id));
          apps.forEach((id) => seen.add(id));
          if (apps.length > 1) out.push({ folder: true, id: String(x.id), name: String(x.name || T.t('ui_home_folder')), apps });
          else if (apps.length === 1) out.push(apps[0]);
        }
      });
      return out;
    };
    const d = clean(layout.dock).slice(0, st.dockMax);
    const g = clean(layout.grid);
    const hidden = (Array.isArray(layout.hidden) ? layout.hidden : []).filter((id) => typeof id === 'string' && id !== 'settings' && id !== 'store' && known.has(id) && !seen.has(id));
    hidden.forEach((id) => seen.add(id));
    st.apps.forEach((a) => { if (!seen.has(a.id)) g.push(a.id); });
    return { grid: g, dock: d, hidden };
  };

  T.fixedApp = (id) => id === 'settings' || id === 'store';
  T.isHidden = (id) => (st.layout.hidden || []).includes(id);
  T.hideApp = (id) => {
    if (T.fixedApp(id) || !T.appById(id)) return;
    const L = st.layout;
    const strip = (list) => {
      for (let i = list.length - 1; i >= 0; i -= 1) {
        const x = list[i];
        if (x === id) list.splice(i, 1);
        else if (isFolder(x) && x.apps.includes(id)) {
          x.apps = x.apps.filter((a) => a !== id);
          if (x.apps.length === 1) list[i] = x.apps[0]; else if (!x.apps.length) list.splice(i, 1);
        }
      }
    };
    strip(L.grid);
    strip(L.dock);
    L.hidden = (L.hidden || []).filter((x) => x !== id).concat(id);
    st.openFolder = null;
    T.save();
  };
  T.showApp = (id) => {
    const L = st.layout;
    L.hidden = (L.hidden || []).filter((x) => x !== id);
    if (T.appById(id) && !allEntries().some((x) => x === id || (isFolder(x) && x.apps.includes(id)))) L.grid.push(id);
    T.save();
  };

  const appTile = (id, zone, idx) => {
    const a = T.appById(id);
    if (!a) return '';
    return `<button class="app" data-app="${esc(id)}" data-zone="${zone}" data-idx="${idx}"><span class="app__icon" style="${T.colorVars(a)}">${ic(a.icon)}${st.set.badges !== false && st.badges[id] ? `<i class="app__badge">${st.badges[id] > 99 ? '99+' : st.badges[id]}</i>` : ''}${st.edit && !T.fixedApp(id) && zone !== 'recent' ? `<i class="app__x" data-hide="${esc(id)}" title="${esc(T.t('ui_home_remove_app'))}">–</i>` : ''}</span><span class="app__name">${esc(a.name)}</span></button>`;
  };
  const folderTile = (f, zone, idx) => `<button class="app app--folder" data-folder="${esc(f.id)}" data-zone="${zone}" data-idx="${idx}"><span class="app__icon fold">${f.apps.slice(0, 4).map((id) => { const a = T.appById(id); return a ? `<span class="fold__mini app-mini" style="${T.colorVars(a)}">${ic(a.icon)}</span>` : ''; }).join('')}</span><span class="app__name">${esc(f.name)}</span></button>`;
  const tile = (it, zone, idx) => (typeof it === 'string' ? appTile(it, zone, idx) : folderTile(it, zone, idx));

  const hint = (k) => `<div class="w-hint">${esc(T.t('ui_home_' + k))}</div>`;
  const COLS = 8;
  const P = { page: 0, pages: 1, flipAt: 0 };

  const showPage = (el, page, instant) => {
    const track = el.querySelector('[data-track]'), dots = el.querySelector('[data-dots]');
    P.page = Math.max(0, Math.min(P.pages - 1, page));
    if (track) {
      if (instant) track.style.transition = 'none';
      track.style.transform = `translateX(${-P.page * 100}%)`;
      if (instant) { void track.offsetWidth; track.style.transition = ''; }
    }
    if (dots) Array.from(dots.children).forEach((dot, i) => dot.classList.toggle('is-on', i === P.page));
  };

  const paginate = (el) => {
    const grid = el.querySelector('.grid'), track = grid && grid.querySelector('[data-track]'), dots = el.querySelector('[data-dots]');
    if (!track || !grid.clientHeight) return;
    const tiles = Array.from(track.querySelectorAll(':scope > .grid__page > .app'));
    if (!tiles.length) { P.pages = 1; if (dots) dots.hidden = true; return; }
    const style = getComputedStyle(grid), first = track.firstElementChild;
    const gap = parseFloat(getComputedStyle(first).rowGap) || 0;
    const room = grid.clientHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom);
    const rows = Math.max(1, Math.floor((room + gap) / (tiles[0].offsetHeight + gap)));
    const per = rows * COLS;
    P.pages = Math.max(1, Math.ceil(tiles.length / per));
    track.innerHTML = '';
    for (let p = 0; p < P.pages; p += 1) {
      const page = document.createElement('div');
      page.className = 'grid__page';
      tiles.slice(p * per, (p + 1) * per).forEach((tile) => page.appendChild(tile));
      track.appendChild(page);
    }
    if (dots) {
      dots.hidden = P.pages < 2;
      dots.innerHTML = Array.from({ length: P.pages }, (_, i) => `<button type="button" data-page="${i}" title="${esc(T.t('ui_home_page', { n: i + 1 }))}"></button>`).join('');
    }
    showPage(el, P.page, true);
  };

  // The tiles of other apps: te_apps answers for all of them. null = no data (app closed to the player, te_apps too old):
  // no tile instead of one that loads forever.
  const TILES = ['email', 'lifeinvader'];
  const W = { owner: null, at: 0, busy: false };
  const refreshTiles = () => {
    if (W.owner !== st.me.key) { W.owner = st.me.key; W.at = 0; }
    if (!st.open || !st.set.widgets || W.busy || Date.now() - W.at < 10000 || !TILES.some((id) => T.appById(id))) return;
    W.busy = true;
    W.at = Date.now();
    const owner = st.me.key;
    T.post('widgets').then((res) => {
      W.busy = false;
      if (owner !== st.me.key) return;
      const data = res && res.ok ? res.data || {} : null;
      TILES.forEach((id) => { if (data) T.widget(id, data[id] || null); else if (st.widgets[id] === undefined) T.widget(id, null); });
    });
  };
  T.poll.push(() => { if (st.app === 'home') refreshTiles(); });

  const ago = (ts) => {
    const d = Math.max(0, Math.floor(Date.now() / 1000) - (Number(ts) || 0));
    if (d < 60) return T.t('ui_home_ago_now');
    if (d < 3600) return T.t('ui_home_ago_min', { n: Math.floor(d / 60) });
    if (d < 86400) return T.t('ui_home_ago_hours', { n: Math.floor(d / 3600) });
    return T.date(ts * 1000, { day: '2-digit', month: '2-digit', year: 'numeric' });
  };
  const sender = (address) => String(address || '').split('@')[0] || String(address || '');
  // bold and italic of a post are written as **text** and *text*
  const plain = (text) => String(text || '').replace(/(\*\*?)(?=\S)([^*\n]+?)\1/g, '$2');

  T.views.home = () => {
    refreshTiles();
    const L = st.layout, S = st.set;
    const inDock = new Set(L.dock.filter((x) => typeof x === 'string'));
    const recent = S.dockRecent ? st.recent.filter((id) => !inDock.has(id) && T.appById(id) && !T.isHidden(id)).slice(0, 2) : [];
    const f = st.openFolder && findFolder(st.openFolder);
    const mailWidget = () => {
      const w = st.widgets.email;
      if (!T.appById('email') || w === null) return '';
      const body = !w ? hint('loading') : !w.logged ? hint('mail_login')
        : ((w.items || []).map((m) => `<div class="w-line"><span class="w-line__who te-truncate">${esc(sender(m.sender))}</span><span class="w-line__what te-truncate">${esc(m.subject || T.t('ui_home_mail_no_subject'))}</span></div>`).join('') || hint('mail_none'));
      return `<div class="widget" data-open="email"><div class="widget__head">${ic('mail')}Mail<div class="te-spacer"></div>${w && w.logged && w.unread ? `<span class="chip-n">${esc(T.t('ui_home_mail_new', { n: Number(w.unread) }))}</span>` : ''}</div>${body}</div>`;
    };
    const liWidget = () => {
      const w = st.widgets.lifeinvader, p = w && w.post;
      if (!T.appById('lifeinvader') || w === null) return '';
      const body = !w ? hint('loading')
        : p ? `<div class="w-post__who te-truncate">${esc(p.display)}${p.verified ? '<i class="w-ver"></i>' : ''}</div><p class="w-post__text">${esc(plain(p.text) || T.t('ui_home_li_photo'))}</p>` : hint('li_none');
      return `<div class="widget" data-open="lifeinvader"><div class="widget__head">${ic('globe')}Life Invader<div class="te-spacer"></div>${p ? `<span class="te-meta">${esc(ago(p.ts))}</span>` : ''}</div>${body}</div>`;
    };
    const el = T.h(`<div class="home ${st.edit ? 'is-edit' : ''}">
      ${st.edit ? `<div class="edit-bar"><span>${esc(T.t('ui_home_edit_hint', { n: st.dockMax }))}</span><button class="edit-done" data-act="done">${esc(T.t('ui_home_done'))}</button></div>` : ''}
      ${S.widgets ? `<div class="widgets">
        <div class="widget widget--clock"><div class="widget__head">${ic('clock')}Los Santos</div><div class="w-time te-num" data-clock>00:00</div><div class="te-meta" style="margin-top:8px" data-date-long></div><div class="te-spacer"></div><div class="te-meta te-truncate">${esc(st.me.name || '')}${st.me.job ? ' · ' + esc(st.me.job) : ''}</div></div>
        ${mailWidget()}
        ${liWidget()}
      </div>` : ''}
      <div class="grid" data-dropzone="grid"><div class="grid__track" data-track><div class="grid__page">${L.grid.map((it, i) => tile(it, 'grid', i)).join('')}</div></div></div>
      <div class="pagedots" data-dots hidden></div>
      <div class="dock" data-dropzone="dock" ${L.dock.length || recent.length || st.edit ? '' : 'hidden'}>${L.dock.map((it, i) => tile(it, 'dock', i)).join('')}${recent.length ? `${L.dock.length ? '<span class="dock__sep"></span>' : ''}${recent.map((id) => appTile(id, 'recent', 0)).join('')}` : ''}${st.edit && !L.dock.length && !recent.length ? `<span class="te-meta" style="padding:0 20px">${esc(T.t('ui_home_dock_empty'))}</span>` : ''}</div>
      ${f ? `<div class="fold-ov" data-act="closefold"><div class="fold-panel" data-dropzone="folder">
        <input class="fold-name" value="${esc(f.name)}" maxlength="24" ${st.edit ? '' : 'readonly'} data-fname>
        <div class="fold-grid">${f.apps.map((id, i) => appTile(id, 'folder', i)).join('')}</div>
        ${st.edit ? `<div class="fold-hint">${esc(T.t('ui_home_folder_hint'))}</div>` : ''}</div></div>` : ''}
    </div>`);
    wire(el);
    Promise.resolve().then(() => { if (el.isConnected) paginate(el); });
    return el;
  };

  function wire(el) {
    let longPress = null, longPressFired = false, down = null, drag = null;
    const scr = $('#screen');
    const scale = () => scr.getBoundingClientRect().width / scr.offsetWidth;

    el.addEventListener('wheel', (e) => {
      if (P.pages < 2 || st.openFolder || e.target.closest('.widget')) return;
      const now = Date.now(), delta = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
      if (Math.abs(delta) < 8 || now - P.flipAt < 350) return;
      P.flipAt = now;
      showPage(el, P.page + (delta > 0 ? 1 : -1));
    }, { passive: true });

    el.addEventListener('click', (e) => {
      const dot = e.target.closest('[data-page]');
      if (dot) { showPage(el, Number(dot.dataset.page)); return; }
      const a = e.target.closest('[data-act]');
      if (a && a.dataset.act === 'done') { st.edit = false; T.render(); return; }
      const w = e.target.closest('.widget[data-open]');
      if (w && !st.edit) { T.go(w.dataset.open, w); return; }
      if (a && a.dataset.act === 'closefold' && e.target === a) { st.openFolder = null; T.render(); return; }
      if (st.edit && !e.target.closest('[data-zone],.edit-bar,.fold-panel,.widget')) { st.edit = false; T.render(); }
    });
    el.addEventListener('change', (e) => {
      if (!e.target.matches('[data-fname]')) return;
      const f = findFolder(st.openFolder);
      if (f) { f.name = e.target.value.trim().slice(0, 24) || T.t('ui_home_folder'); T.save(); }
    });
    el.addEventListener('contextmenu', (e) => {
      if (e.target.closest('[data-zone]')) { e.preventDefault(); st.edit = true; T.render(); }
    });

    el.addEventListener('pointerdown', (e) => {
      const gone = e.target.closest('[data-hide]');
      if (gone && e.button === 0) {
        e.preventDefault();
        const app = T.appById(gone.dataset.hide);
        T.hideApp(gone.dataset.hide);
        T.toast(T.t('ui_home_title'), T.t('ui_home_app_removed', { name: app ? app.name : T.t('ui_store_the_app') }), 'store');
        T.render();
        return;
      }
      const it = e.target.closest('[data-zone]');
      if (!it && e.button === 0 && P.pages > 1 && e.target.closest('.grid') && !st.openFolder) {
        const x0 = e.clientX;
        const swipeEnd = (ev) => {
          document.removeEventListener('pointerup', swipeEnd);
          const dx = (ev.clientX - x0) / scale();
          if (Math.abs(dx) > 60) showPage(el, P.page + (dx < 0 ? 1 : -1));
        };
        document.addEventListener('pointerup', swipeEnd);
        return;
      }
      if (!it || e.button !== 0) return;
      down = { it, x: e.clientX, y: e.clientY };
      longPressFired = false;
      if (!st.edit) longPress = setTimeout(() => { longPressFired = true; st.edit = true; T.render(); }, 480);

      const move = (ev) => {
        if (!down) return;
        if (!drag && Math.hypot(ev.clientX - down.x, ev.clientY - down.y) > 6) {
          clearTimeout(longPress);
          if (st.edit && down.it.dataset.zone !== 'recent') drag = startDrag(down.it, ev);
        }
        if (drag) moveDrag(drag, ev);
      };
      const up = () => {
        document.removeEventListener('pointermove', move);
        document.removeEventListener('pointerup', up);
        clearTimeout(longPress);
        if (drag) { dropDrag(drag); drag = null; down = null; return; }
        const t = down && down.it;
        down = null;
        if (!t || longPressFired) return;
        if (t.dataset.folder) { st.openFolder = t.dataset.folder; T.render(); return; }
        if (st.edit) return;
        st.openFolder = null;
        T.go(t.dataset.app, t.querySelector('.app__icon') || t);
      };
      document.addEventListener('pointermove', move);
      document.addEventListener('pointerup', up);
    });

    function startDrag(it, ev) {
      const icon = it.querySelector('.app__icon');
      const r = icon.getBoundingClientRect(), sr = scr.getBoundingClientRect(), k = scale();
      const ghost = icon.cloneNode(true);
      ghost.classList.add('drag-ghost');
      ghost.style.width = icon.offsetWidth + 'px';
      ghost.style.height = icon.offsetHeight + 'px';
      scr.appendChild(ghost);
      it.classList.add('is-dragging');
      return { it, ghost, k, sr, ox: (ev.clientX - r.left) / k, oy: (ev.clientY - r.top) / k, target: null };
    }

    function clearMarks() {
      el.querySelectorAll('.is-merge,.is-before,.is-after,.dz-on').forEach((x) => x.classList.remove('is-merge', 'is-before', 'is-after', 'dz-on'));
    }

    function moveDrag(d, ev) {
      d.ghost.style.transform = `translate(${(ev.clientX - d.sr.left) / d.k - d.ox}px,${(ev.clientY - d.sr.top) / d.k - d.oy}px) scale(1.12)`;
      clearMarks();
      d.target = null;
      if (P.pages > 1 && d.it.dataset.zone !== 'folder') {
        const box = el.querySelector('.grid').getBoundingClientRect(), edge = 46 * d.k, now = Date.now();
        const dir = ev.clientY < box.bottom && ev.clientX < box.left + edge ? -1 : ev.clientY < box.bottom && ev.clientX > box.right - edge ? 1 : 0;
        if (!dir) P.flipAt = 0;
        else if (!P.flipAt) P.flipAt = now;
        else if (now - P.flipAt > 650) { P.flipAt = now; showPage(el, P.page + dir); }
      }
      const under = document.elementFromPoint(ev.clientX, ev.clientY);
      if (!under) return;
      const panel = el.querySelector('.fold-panel');
      if (panel && d.it.dataset.zone === 'folder' && !panel.contains(under)) { d.target = { type: 'out' }; el.querySelector('.grid').classList.add('dz-on'); return; }
      const t = under.closest('[data-zone]');
      if (t && t !== d.it && t.dataset.zone !== 'recent') {
        const r = t.querySelector('.app__icon').getBoundingClientRect();
        const cx = r.left + r.width / 2, cy = r.top + r.height / 2;
        const dist = Math.hypot(ev.clientX - cx, ev.clientY - cy) / d.k;
        if (dist < 24 && !d.it.dataset.folder && t.dataset.zone !== 'folder') { t.classList.add('is-merge'); d.target = { type: 'merge', zone: t.dataset.zone, idx: +t.dataset.idx }; return; }
        const after = ev.clientX > cx;
        t.classList.add(after ? 'is-after' : 'is-before');
        d.target = { type: 'insert', zone: t.dataset.zone, idx: +t.dataset.idx, after };
        return;
      }
      const z = under.closest('[data-dropzone]');
      if (z) { z.classList.add('dz-on'); d.target = { type: 'end', zone: z.dataset.dropzone }; }
    }

    function dropDrag(d) {
      d.ghost.remove();
      d.it.classList.remove('is-dragging');
      clearMarks();
      const target = d.target;
      if (!target) { T.render(); return; }
      const L = st.layout, lists = { grid: L.grid, dock: L.dock };
      const fromZone = d.it.dataset.zone, fromIdx = +d.it.dataset.idx;
      const fold = fromZone === 'folder' ? findFolder(st.openFolder) : null;
      const src = fold ? fold.apps[fromIdx] : lists[fromZone][fromIdx];
      const tgt = target.idx === undefined ? null : (target.zone === 'folder' ? (fold ? fold.apps[target.idx] : null) : lists[target.zone][target.idx]);

      if (target.zone === 'dock' && fromZone !== 'dock' && target.type !== 'merge' && L.dock.length >= st.dockMax) {
        T.toast(T.t('ui_home_title'), T.t('ui_home_dock_full', { n: st.dockMax }), 'grid');
        T.render();
        return;
      }
      if (target.zone === 'folder' && !fold) { T.render(); return; }

      if (fold) fold.apps.splice(fromIdx, 1); else lists[fromZone].splice(fromIdx, 1);

      if (target.type === 'out') {
        L.grid.push(src);
      } else if (target.type === 'merge') {
        const list = lists[target.zone], at = list.indexOf(tgt);
        if (isFolder(tgt)) tgt.apps.push(src);
        else if (at >= 0) list[at] = { folder: true, id: 'f' + Date.now(), name: T.t('ui_home_folder'), apps: [tgt, src] };
        else L.grid.push(src);
      } else if (target.type === 'insert') {
        const list = target.zone === 'folder' ? fold.apps : lists[target.zone];
        let at = list.indexOf(tgt);
        if (at < 0) at = list.length; else if (target.after) at += 1;
        list.splice(at, 0, src);
      } else {
        (target.zone === 'folder' ? fold.apps : lists[target.zone]).push(src);
      }

      if (fold && fold.apps.length <= 1) {
        const where = L.grid.indexOf(fold) >= 0 ? L.grid : L.dock;
        const at = where.indexOf(fold);
        if (fold.apps.length === 1) where[at] = fold.apps[0]; else where.splice(at, 1);
        st.openFolder = null;
      }
      if (target.type === 'out') st.openFolder = null;
      T.save();
      T.render();
    }
  }
})(window);
