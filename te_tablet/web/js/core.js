(function (global) {
  const RES = typeof global.GetParentResourceName === 'function' ? global.GetParentResourceName() : null;
  const $ = (s) => document.querySelector(s);
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const ic = global.TabletIcons.get;
  const EASE = 'cubic-bezier(.23,1,.32,1)';
  const COLOR = /^#[0-9a-f]{3,8}$/i;
  const DEFAULTS = { theme: 'dark', wall: 'accent', wallImage: null, size: 100, bright: 100, text: 'M', widgets: true, dockRecent: true, autolock: true, motion: false, textScale: 0, festive: true, homeOnOpen: false, calm: false, badges: true };

  const st = {
    badges: {}, widgets: {}, widgetKeys: {},
    open: false, app: 'home', apps: [], me: {}, set: Object.assign({}, DEFAULTS), layout: { grid: [], dock: [] },
    edit: false, openFolder: null, recent: [], dockMax: 6, wallpapers: ['accent'], version: '', origin: null,
  };

  const T = { RES, $, esc, ic, st, views: {}, onOpen: [], DEFAULTS };

  // Texts come from the Lua side (NUI callback locale, ui_* keys); a missing key shows itself, so gaps are visible.
  T.texts = {};
  T.t = (key, vars) => {
    const text = Object.prototype.hasOwnProperty.call(T.texts, key) ? String(T.texts[key]) : key;
    return vars ? text.replace(/\{(\w+)\}/g, (m, k) => (vars[k] == null ? m : String(vars[k]))) : text;
  };
  T.applyTexts = (root) => {
    (root || document).querySelectorAll('[data-t]').forEach((n) => { n.textContent = T.t(n.dataset.t); });
    (root || document).querySelectorAll('[data-t-title]').forEach((n) => { n.title = T.t(n.dataset.tTitle); });
  };
  T.setTexts = (lang, texts) => {
    if (texts && typeof texts === 'object') T.texts = texts;
    if (typeof lang === 'string' && /^[a-z]{2,3}$/.test(lang)) document.documentElement.lang = lang;
    T.applyTexts();
  };
  const fmt = () => (global.TEUI ? global.TEUI.fmt : null);
  T.money = (n) => (fmt() ? fmt().money(Math.round(Number(n) || 0), { decimals: 0 }) : String(Math.round(Number(n) || 0)));
  T.num = (n, decimals) => (fmt() ? fmt().number(Number(n) || 0, decimals == null ? undefined : { decimals }) : String(n));
  T.date = (d, opts) => (fmt() && d ? fmt().date(d, opts) : '');

  T.h = (html) => { const d = document.createElement('div'); d.innerHTML = html.trim(); return d.firstChild; };
  T.appById = (id) => st.apps.find((a) => a.id === id);
  T.colorVars = (a) => {
    const c = (a && Array.isArray(a.color)) ? a.color : [];
    const parts = [];
    if (COLOR.test(c[0] || '')) parts.push(`--g1:${c[0]}`);
    if (COLOR.test(c[1] || '')) parts.push(`--g2:${c[1]}`);
    if (COLOR.test(c[2] || '')) parts.push(`--gf:${c[2]}`);
    return parts.join(';');
  };

  T.post = (name, data) => {
    if (!RES) return Promise.resolve(global.TabletMock ? global.TabletMock(name, data) : null);
    return fetch(`https://${RES}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {}),
    }).then((r) => r.json()).catch(() => null);
  };

  T.poll = [];
  T.ping = {};
  T.badge = (id, count) => {
    const n = Math.max(0, Number(count) || 0);
    if ((st.badges[id] || 0) === n) return;
    st.badges[id] = n;
    if (st.open && st.app === 'home' && !st.edit && !st.openFolder) T.render();
  };

  T.widget = (id, data) => {
    const next = JSON.stringify(data || null);
    if (st.widgetKeys[id] === next) return;
    st.widgetKeys[id] = next;
    st.widgets[id] = data;
    if (st.open && st.app === 'home' && !st.edit && !st.openFolder) T.render();
  };

  T.toast = (title, text, icon, onClick) => {
    const t = document.createElement('div');
    t.className = 'te-toast te-enter' + (onClick ? ' is-link' : '');
    if (onClick) t.addEventListener('click', () => { t.remove(); onClick(); });
    t.innerHTML = `<div class="te-toast__icon">${ic(icon || 'check')}</div><div><div class="te-toast__title">${esc(title)}</div><div class="te-toast__text">${esc(text)}</div></div>`;
    $('#toasts').appendChild(t);
    requestAnimationFrame(() => requestAnimationFrame(() => t.classList.add('te-enter--in')));
    setTimeout(() => { t.classList.add('is-leaving'); t.classList.remove('te-enter--in'); setTimeout(() => t.remove(), 220); }, onClick ? 6000 : 3200);
  };

  T.rpc = (app, op, args) => T.post('rpc', { app, op, args: args || {} }).then((r) => r || { ok: false, reason: 'error' });

  T.modal = (html, onMount, cls) => {
    const scrim = document.createElement('div');
    scrim.className = 'te-scrim te-enter is-sheet' + (cls ? ' ' + cls : '');
    scrim.innerHTML = `<div class="te-modal te-enter"><div class="sh">${html}</div></div>`;
    $('#screen').appendChild(scrim);
    requestAnimationFrame(() => { scrim.classList.add('te-enter--in'); scrim.firstChild.classList.add('te-enter--in'); });
    const close = () => { scrim.classList.remove('te-enter--in'); setTimeout(() => scrim.remove(), 180); };
    scrim.addEventListener('click', (e) => { if (e.target === scrim || e.target.closest('[data-close]')) close(); });
    global.TabletIcons.mount(scrim);
    if (onMount) onMount(scrim, close);
    return close;
  };
  T.closeModals = () => document.querySelectorAll('#screen > .te-scrim').forEach((x) => { if (x.dismiss) x.dismiss(); x.remove(); });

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
    $('#screen').appendChild(scrim);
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
  T.tick = {};
  T.isMod = (app) => !!(st.mod && st.mod[app]);
  T.leave = {};
  T.state = (text, retry) => {
    const el = T.h(`<div class="app-state"><div>${text}${retry ? `<br><button data-retry>${esc(T.t('ui_common_retry'))}</button>` : ''}</div></div>`);
    if (retry) el.querySelector('[data-retry]').addEventListener('click', retry);
    return el;
  };
  T.dateOf = (v) => {
    if (v == null || v === '') return null;
    const d = typeof v === 'number' ? new Date(v) : new Date(String(v).replace(' ', 'T'));
    return isNaN(d.getTime()) ? null : d;
  };

  let saveTimer = null;
  const flush = () => {
    if (!saveTimer) return;
    clearTimeout(saveTimer);
    saveTimer = null;
    T.post('save', { set: st.set, layout: st.layout });
  };
  T.save = () => { clearTimeout(saveTimer); saveTimer = setTimeout(flush, 800); };
  T.flush = flush;

  T.isDark = () => {
    if (st.set.theme === 'auto') { const hour = new Date().getHours(); return hour >= 19 || hour < 7; }
    return st.set.theme === 'dark';
  };

  T.fit = () => {
    const W = 1236, H = 796;
    const max = Math.min(global.innerWidth / W, global.innerHeight / H);
    const scale = Math.min(Math.min(max * 0.88, 1.5) * st.set.size / 100, max * 0.98);
    $('#stage').style.transform = `translate(-50%,-50%) scale(${scale})`;
    T.scale = Number(scale.toFixed(3));
    if (T.frameScale) T.frameScale();
  };

  T.textScale = () => Number(st.set.textScale) || ({ S: 90, L: 110 }[st.set.text] || 100);
  T.applySettings = () => {
    const scr = $('#screen'), dark = T.isDark();
    scr.classList.toggle('theme-dark', dark);
    scr.classList.toggle('theme-light', !dark);
    scr.dataset.text = st.set.text;
    scr.classList.toggle('is-calm', st.set.calm === true);
    scr.style.setProperty('--tb-text', String(T.textScale() / 100));
    const own = typeof st.set.wallImage === 'string' && /^https:\/\/[\w.-]+\/[^\s"'<>()]*$/.test(st.set.wallImage) ? st.set.wallImage : '';
    document.querySelectorAll('.wall').forEach((w) => {
      w.dataset.wall = own ? 'custom' : st.set.wall;
      w.style.backgroundImage = own ? `url("${own}")` : '';
    });
    if (T.season) T.season();
    $('#dim').style.opacity = String((100 - st.set.bright) / 100 * 0.85);
    T.fit();
  };

  T.clock = () => {
    const now = new Date();
    const time = T.date(now, { hour: '2-digit', minute: '2-digit' });
    document.querySelectorAll('[data-clock]').forEach((e) => { e.textContent = time; });
    const long = T.date(now, { weekday: 'long', day: 'numeric', month: 'long' });
    const short = T.date(now, { weekday: 'short', day: 'numeric', month: 'short' });
    document.querySelectorAll('[data-date-long]').forEach((e) => { e.textContent = long; });
    document.querySelectorAll('[data-date-short]').forEach((e) => { e.textContent = short; });
  };

  const solid = (node, stop) => {
    while (node && node.nodeType === 1 && node !== stop) {
      const cs = node.ownerDocument.defaultView.getComputedStyle(node);
      const flat = cs.backgroundColor.match(/rgba?\(([^)]+)\)/);
      if (flat) {
        const p = flat[1].split(',').map(Number);
        if ((p.length < 4 ? 1 : p[3]) > 0.5) return p;
      }
      const img = cs.backgroundImage;
      if (img && img !== 'none') {
        const list = img.match(/rgba?\([^)]+\)/g);
        if (list && list.length) {
          const p = list[list.length - 1].match(/rgba?\(([^)]+)\)/)[1].split(',').map(Number);
          if ((p.length < 4 ? 1 : p[3]) > 0.5) return p;
        }
        if (/url\(/.test(img)) return null;
      }
      node = node.parentElement;
    }
    return null;
  };
  let homebarTimer = null;
  T.homebar = () => {
    const scr = $('#screen'), bar = $('#homebar');
    if (!scr || !bar || !st.open) return;
    const r = bar.getBoundingClientRect();
    if (!r.width) return;
    const x = r.left + r.width / 2, y = r.top + r.height * 0.52;
    bar.style.pointerEvents = 'none';
    let el = document.elementFromPoint(x, y);
    bar.style.pointerEvents = '';
    let color = null;
    try {
      while (el && el.tagName === 'IFRAME' && el.contentDocument) {
        const fr = el.getBoundingClientRect();
        const k = el.offsetWidth ? fr.width / el.offsetWidth : 1;
        const inner = el.contentDocument.elementFromPoint((x - fr.left) / k, (y - fr.top) / k);
        if (!inner) break;
        const found = solid(inner, null);
        if (found) { color = found; break; }
        if (inner.tagName !== 'IFRAME') break;
        el = inner;
      }
    } catch (e) { color = null; }
    if (!color && el) color = solid(el, null);
    const tone = !color && el && el.tagName === 'IFRAME' ? T.frameTone : null;
    const light = color ? (0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2]) / 255 > 0.55 : tone ? tone === 'light' : !T.isDark();
    scr.dataset.home = light ? 'dark' : 'light';
  };
  T.homebarSoon = () => {
    clearTimeout(homebarTimer);
    homebarTimer = setTimeout(T.homebar, 120);
  };
  document.addEventListener('scroll', T.homebarSoon, true);

  T.mesh = () => {
    const M = global.TEMesh, scr = $('#screen'), lock = $('#lock');
    if (!M || !scr) return;
    const live = !!st.set.motion, locked = scr.classList.contains('is-locked');
    [[scr.querySelector(':scope > .wall'), live && !locked && !scr.classList.contains('is-app')], [lock && lock.querySelector(':scope > .wall'), live && locked]].forEach((p) => {
      const el = p[0], mode = p[1] ? 'live' : 'still';
      if (!el || el.dataset.meshMode === mode) return;
      el.dataset.meshMode = mode;
      M.unmount(el);
      el.toggleAttribute('data-mesh-static', !p[1]);
      M.mount(el.parentNode);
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
    const view = $('#view'), scr = $('#screen');
    if (global.TEMesh) global.TEMesh.unmount(view);
    const app = st.app === 'home' ? null : T.appById(st.app);
    if (st.app !== 'home' && !app) st.app = 'home';
    const before = scr.dataset.app;
    if (before && before !== st.app && T.leave[before]) T.leave[before]();

    let el = app && app.type === 'frame' && before === st.app && T.keptFrame ? T.keptFrame(app) : null;
    if (el) {
      if (el.parentNode !== view) { view.innerHTML = ''; view.appendChild(el); }
    } else {
      if (!app) {
        el = T.views.home();
      } else {
        const inner = app.type === 'web' ? T.views.web(app) : app.type === 'frame' ? T.views.frame(app) : T.views[app.id] ? T.views[app.id](app) : T.state(esc(T.t('ui_common_app_unavailable')));
        el = T.h('<div class="appwin"><div class="appwin__body"></div></div>');
        el.firstChild.appendChild(inner);
      }
      const keep = scr.dataset.app === st.app ? Array.from(view.querySelectorAll('*')).filter((n) => n.scrollTop > 0 && n.classList.length).map((n) => {
        const cls = n.classList[0];
        return { cls, at: Array.from(view.getElementsByClassName(cls)).indexOf(n), top: n.scrollTop };
      }) : [];
      reuseImages(view, el);
      view.innerHTML = '';
      view.appendChild(el);
      keep.forEach((k) => { const n = view.getElementsByClassName(k.cls)[k.at]; if (n) n.scrollTop = k.top; });
    }
    global.TabletIcons.mount(view);
    scr.classList.toggle('is-app', !!app);
    scr.dataset.app = st.app;
    scr.dataset.bar = app ? (app.type === 'web' ? 'light' : app.type === 'frame' && T.frameBar ? 'frame' : 'clear') : '';
    if (global.TEMesh) global.TEMesh.mount(view);
    T.mesh();
    T.clock();
    T.homebar();
    setTimeout(T.homebar, 420);
    setTimeout(T.homebar, 1500);
    return el;
  };

  const originOf = (el) => {
    const vw = $('#view'), v = vw.getBoundingClientRect(), r = el.getBoundingClientRect(), k = v.width / vw.offsetWidth;
    return { x: (r.left + r.width / 2 - v.left) / k, y: (r.top + r.height / 2 - v.top) / k };
  };

  T.go = (id, fromEl) => {
    const view = $('#view');
    if (id === 'home') {
      if (st.app === 'home') { T.render(); return; }
      const cur = view.firstElementChild;
      const o = st.origin || { x: view.offsetWidth / 2, y: view.offsetHeight };
      const finish = () => {
        st.app = 'home';
        const el = T.render();
        el.animate([{ transform: 'scale(1.06)', opacity: 0.4 }, { transform: 'scale(1)', opacity: 1 }], { duration: 260, easing: EASE });
      };
      if (!cur) { finish(); return; }
      cur.style.transformOrigin = `${o.x}px ${o.y}px`;
      cur.animate([{ transform: 'scale(1)', opacity: 1, borderRadius: '0px' }, { transform: 'scale(.1)', opacity: 0, borderRadius: '60px' }], { duration: 240, easing: EASE, fill: 'forwards' }).onfinish = finish;
      return;
    }
    const app = T.appById(id);
    if (!app || id === st.app) return;
    if (app.type === 'launch') { T.post('launch', { id }); return; }
    st.recent = [id].concat(st.recent.filter((x) => x !== id)).slice(0, 4);
    st.origin = fromEl ? originOf(fromEl) : { x: view.offsetWidth / 2, y: view.offsetHeight / 2 };
    st.app = id;
    const el = T.render();
    el.style.transformOrigin = `${st.origin.x}px ${st.origin.y}px`;
    el.animate([{ transform: 'scale(.1)', opacity: 0, borderRadius: '60px' }, { transform: 'scale(1)', opacity: 1, borderRadius: '0px' }], { duration: 300, easing: EASE });
    if (T.tick[id]) T.tick[id]();
  };

  global.Tablet = T;
})(window);
