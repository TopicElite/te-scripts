(function (global) {
  'use strict';

  const App = global.App, doc = document, root = doc.documentElement;
  const ID = root.dataset.app, AS = root.dataset.as || ID;
  const scr = doc.getElementById('screen'), view = doc.getElementById('view');
  const phone = App.device === 'phone';
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const st = { open: true, app: AS, apps: [{ id: AS }], me: { key: 'ich' }, set: {} };
  const T = { RES: App.inGame ? 'te_apps' : null, st, esc, ic: global.TabletIcons.get, $: (s) => doc.querySelector(s), views: {}, onOpen: [], poll: [], ping: {}, tick: {}, leave: {}, after: [], phone };

  T.t = App.t;
  T.num = App.num;
  T.date = App.date;
  T.h = (html) => { const d = doc.createElement('div'); d.innerHTML = html.trim(); return d.firstChild; };
  T.appById = (id) => (id === AS ? st.apps[0] : null);
  T.isDark = () => App.theme === 'dark';
  T.post = (name, data) => App.post(name, data);
  T.rpc = (app, op, args) => App.rpc(ID, op, args).then((r) => {
    if (!r) return { ok: false, reason: 'error' };
    if (!r.ok && !r.reason) r.reason = r.why === 'wait' ? 'busy' : (r.why || 'error');
    return r;
  });
  T.toast = (title, text) => App.toast(title, text);
  T.badge = (app, count) => App.badge(count);
  T.festive = () => new URLSearchParams(global.location.search).get('festive') === '1';
  T.go = (id, arg) => { if (id === 'home') App.home(); else if (id === AS) T.render(); else App.open(id, arg); };
  T.close = () => App.close();
  T.money = App.money;
  T.dateOf = (v) => {
    if (v == null || v === '') return null;
    const d = typeof v === 'number' ? new Date(v) : new Date(String(v).replace(' ', 'T'));
    return isNaN(d.getTime()) ? null : d;
  };
  T.state = (text, retry) => {
    const el = T.h(`<div class="app-state"><div>${text}${retry ? `<br><button data-retry>${esc(T.t('ui_common_retry'))}</button>` : ''}</div></div>`);
    if (retry) el.querySelector('[data-retry]').addEventListener('click', retry);
    return el;
  };

  T.modal = (html, onMount, cls) => {
    const scrim = doc.createElement('div');
    scrim.className = 'te-scrim te-enter is-sheet' + (cls ? ' ' + cls : '');
    scrim.innerHTML = `<div class="te-modal te-enter"><div class="sh">${html}</div></div>`;
    scr.appendChild(scrim);
    requestAnimationFrame(() => { scrim.classList.add('te-enter--in'); scrim.firstChild.classList.add('te-enter--in'); });
    const close = () => { scrim.classList.remove('te-enter--in'); setTimeout(() => scrim.remove(), 180); };
    scrim.addEventListener('click', (e) => { if (e.target === scrim || e.target.closest('[data-close]')) close(); });
    global.TabletIcons.mount(scrim);
    if (onMount) onMount(scrim, close);
    return close;
  };
  const ic = T.ic, $ = T.$;
  T.confirm = (o) => new Promise((resolve) => {
    const opt = o || {};
    const rows = Array.isArray(opt.rows) ? opt.rows.filter((r) => r && r[1] != null && r[1] !== '') : [];
    const scrim = document.createElement('div');
    scrim.className = 'te-scrim te-enter tb-ask' + (opt.danger ? ' tb-ask--danger' : '');
    scrim.innerHTML = `<div class="te-modal te-enter" role="alertdialog" aria-modal="true">
      <div class="te-modal__head"><div class="tb-ask__title">${opt.danger ? `<span class="tb-ask__ic">${ic('alert')}</span>` : ''}<h3 class="te-h3">${esc(opt.title || T.t('ui_common_sure'))}</h3></div>${opt.text ? `<p class="te-modal__desc">${esc(opt.text)}</p>` : ''}</div>
      ${rows.length ? `<div class="te-modal__body"><dl class="te-kv">${rows.map((r) => `<dt>${esc(r[0])}</dt><dd${r[2] ? ' class="te-num"' : ''}>${esc(r[1])}</dd>`).join('')}</dl></div>` : ''}
      <div class="te-modal__foot"><button class="te-btn te-btn--secondary" data-no><span>${esc(opt.cancel || T.t('ui_common_cancel'))}</span></button><button class="te-btn ${opt.danger ? 'te-btn--danger' : 'te-btn--primary'}" data-yes><span>${esc(opt.label || T.t('ui_common_confirm'))}</span></button></div>
    </div>`;
    let settled = false;
    const onKey = (e) => {
      if (e.key !== 'Escape') return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (e.type === 'keyup') finish(false);
    };
    const finish = (yes) => {
      if (settled) return;
      settled = true;
      global.removeEventListener('keydown', onKey, true);
      global.removeEventListener('keyup', onKey, true);
      scrim.dismiss = null;
      scrim.classList.remove('te-enter--in');
      scrim.firstChild.classList.add('is-leaving');
      scrim.firstChild.classList.remove('te-enter--in');
      setTimeout(() => scrim.remove(), 140);
      resolve(yes === true);
    };
    scrim.dismiss = () => finish(false);
    scrim.addEventListener('click', (e) => {
      if (e.target.closest('[data-yes]')) finish(true);
      else if (e.target === scrim || e.target.closest('[data-no]')) finish(false);
    });
    global.addEventListener('keydown', onKey, true);
    global.addEventListener('keyup', onKey, true);
    scr.appendChild(scrim);
    global.TabletIcons.mount(scrim);
    requestAnimationFrame(() => { scrim.classList.add('te-enter--in'); scrim.firstChild.classList.add('te-enter--in'); });
    scrim.querySelector('[data-no]').focus({ preventScroll: true });
  });

  T.loader = (app, op) => {
    const L = { data: null, loading: false, failed: false, reason: null, at: 0, owner: null };
    L.sync = () => { if (L.owner !== st.me.key) { L.data = null; L.at = 0; L.failed = false; L.reason = null; L.owner = st.me.key; } };
    L.refresh = () => {
      if (L.loading) return;
      L.loading = true;
      T.rpc(app, op, {}).then((res) => {
        L.loading = false;
        if (res.ok) { L.data = res.data; L.at = Date.now(); L.failed = false; L.reason = null; }
        else { L.failed = true; L.reason = res.reason; }
        if (st.open && st.app === app) T.render();
      });
    };
    L.ensure = (maxAge) => { L.sync(); if (!L.loading && !L.failed && Date.now() - L.at > (maxAge || 15000)) L.refresh(); };
    L.retry = () => { L.failed = false; L.refresh(); };
    return L;
  };
  T.isMod = (app) => !!(st.mod && st.mod[app]);
  T.closeModals = () => doc.querySelectorAll('#screen > .te-scrim').forEach((x) => x.remove());

  T.photoPicker = (onPick) => {
    if (App.photo(onPick)) return;
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_kit_photo_title'))}</b><button class="sh-link" data-ok><b>${esc(T.t('ui_kit_done'))}</b></button></div>
      <div class="sh-pad"><div class="tb-pick" data-grid><p class="tb-pick__none">${esc(T.t('ui_kit_gallery_loading'))}</p></div><input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_kit_link_placeholder'))}" maxlength="500" autocomplete="off" spellcheck="false" data-link><p class="bk-err" data-err></p></div>`,
    (box, close) => {
      const grid = box.querySelector('[data-grid]');
      App.rpc('gallery', 'list', {}).then((r) => {
        const items = r && r.ok && r.data && Array.isArray(r.data.items) ? r.data.items.filter((x) => !x.video) : [];
        grid.innerHTML = items.length ? items.map((x) => `<button class="tb-pick__ph" data-link="${esc(x.link)}"><img src="${esc(x.link)}" alt="" loading="lazy"></button>`).join('') : `<p class="tb-pick__none">${esc(T.t('ui_kit_gallery_empty'))}</p>`;
      });
      grid.addEventListener('click', (e) => {
        const ph = e.target.closest('[data-link]');
        if (!ph) return;
        close();
        onPick(ph.dataset.link);
      });
      box.querySelector('[data-ok]').addEventListener('click', () => {
        const link = box.querySelector('[data-link]').value.trim();
        if (!/^https:\/\/[\w.-]+\/\S+$/.test(link)) { box.querySelector('[data-err]').textContent = T.t('ui_kit_link_invalid'); return; }
        close();
        onPick(link);
      });
    });
  };

  const reuseImages = (from, to) => {
    const pool = new Map();
    from.querySelectorAll('img[src]').forEach((n) => {
      if (!n.complete || !n.naturalWidth) return;
      const src = n.getAttribute('src');
      if (!pool.has(src)) pool.set(src, []);
      pool.get(src).push(n);
    });
    if (!pool.size) return;
    to.querySelectorAll('img[src]').forEach((n) => {
      const list = pool.get(n.getAttribute('src'));
      const old = list && list.shift();
      if (!old) return;
      Array.from(old.attributes).forEach((a) => { if (!n.hasAttribute(a.name)) old.removeAttribute(a.name); });
      Array.from(n.attributes).forEach((a) => { if (old.getAttribute(a.name) !== a.value) old.setAttribute(a.name, a.value); });
      n.replaceWith(old);
    });
  };

  T.render = () => {
    const make = T.views[st.app];
    const inner = make ? make(st.apps[0]) : T.state(esc(T.t('ui_common_app_unavailable')));
    const el = T.h('<div class="appwin"><div class="appwin__body"></div></div>');
    el.firstChild.appendChild(inner);
    const keep = Array.from(view.querySelectorAll('*')).filter((n) => n.scrollTop > 0 && n.classList.length).map((n) => {
      const cls = n.classList[0];
      return { cls, at: Array.from(view.getElementsByClassName(cls)).indexOf(n), top: n.scrollTop };
    });
    reuseImages(view, el);
    view.innerHTML = '';
    view.appendChild(el);
    keep.forEach((k) => { const n = view.getElementsByClassName(k.cls)[k.at]; if (n) n.scrollTop = k.top; });
    global.TabletIcons.mount(view);
    T.after.forEach((fn) => fn(view));
    return el;
  };

  const visible = () => global.innerWidth > 0 && !doc.hidden;
  const opened = () => { T.onOpen.forEach((fn) => fn()); if (T.tick[AS]) T.tick[AS](); };

  T.start = () => {
    const dark = T.isDark();
    scr.classList.add(dark ? 'theme-dark' : 'theme-light', 'is-app');
    scr.dataset.app = AS;
    const text = Number(new URLSearchParams(global.location.search).get('text'));
    if (text >= 80 && text <= 130) scr.style.setProperty('--tb-text', String(text / 100));
    const bar = dark ? root.dataset.barDark : root.dataset.barLight;
    // The ink of the status bar depends on the bar, not on the theme: YellowPages is yellow in the dark as well.
    if (bar) { const n = parseInt(bar.slice(1), 16); App.tone(0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255) < 140, bar); }
    T.render();
    opened();
    if (phone) setTimeout(() => T.poll.forEach((fn) => fn()), 1500);
    setInterval(() => {
      if (!visible()) return;
      if (T.tick[AS]) T.tick[AS]();
      if (phone) T.poll.forEach((fn) => fn());
    }, 20000);
  };

  T.boot = () => App.rpc('kit', 'boot').then((r) => {
    if (r && r.ok) { st.me.key = r.key || st.me.key; st.me.name = r.name || ''; st.photoHosts = r.photoHosts || []; st.mod = r.mod || {}; }
    T.start();
  });

  global.addEventListener('message', (e) => { if (e.data && e.data.tablet === 'shown') opened(); });
  App.on((data, app) => {
    if (app !== ID && app !== AS) return;
    if (T.ping[AS]) T.ping[AS](data); else if (T.tick[AS]) T.tick[AS]();
    if (phone) T.poll.forEach((fn) => fn());
  });

  global.Tablet = T;
})(window);
