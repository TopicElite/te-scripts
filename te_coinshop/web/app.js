(() => {
  const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'te_coinshop';
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];

  const Model = window.ShopModel;
  const TEXTS = window.TE_COINSHOP_TEXTS || {};
  let lang = TEXTS.en || {};
  const T = (key, ...args) => {
    const text = (lang[key] ?? (TEXTS.en || {})[key] ?? key);
    return typeof text === 'string' ? text.replace(/\{(\d+)\}/g, (_, i) => args[i] ?? '') : text;
  };
  const ERR = k => (T('err')[k] || T('err').error);

  function applyTexts(locale) {
    lang = TEXTS[locale] || TEXTS.en || {};
    document.documentElement.lang = locale || 'en';
    $$('[data-i18n]').forEach(el => { el.textContent = T(el.dataset.i18n); });
    $$('[data-i18n-title]').forEach(el => { el.title = T(el.dataset.i18nTitle); });
    $$('[data-i18n-aria]').forEach(el => { el.setAttribute('aria-label', T(el.dataset.i18nAria)); });
    $$('[data-i18n-placeholder]').forEach(el => { el.placeholder = T(el.dataset.i18nPlaceholder); });
  }

  // The shop's own logo wins; without one the operator logo of the UI theme is used.
  function applyLogo() {
    const brand = (state.data && state.data.brand) || {};
    const own = brand.logo ? (/^(https?|nui):/.test(brand.logo) ? brand.logo : `assets/${brand.logo}`) : '';
    const src = own || TEUI.resolveLogo(TEUI.current().logo);
    const logo = $('#brandlogo');
    logo.hidden = !src;
    $('#brandmark').hidden = !!src;
    if (src) { logo.src = src; logo.alt = brand.name || ''; } else logo.removeAttribute('src');
  }

  function applyBrand(data) {
    const brand = data.brand || {};
    $('#brandname').textContent = brand.name || T('title');
    $('#brandsub').textContent = brand.subtitle || '';
    const prefix = data.tebexPrefix || '';
    // '{0}' put in for itself: T fills a placeholder without an argument with nothing, and there is no place left to split.
    const parts = T(Model.textKey('redeemHelp', prefix), '{0}').split('{0}');
    $('#redeemhelp').innerHTML = parts.map(esc).join(`<b class="te-num">${esc(prefix)}</b>`);
    $('#code').placeholder = prefix ? `${prefix}…` : '…';
    $('#store').hidden = !data.storeUrl;
  }

  const state = { data: null, cat: null, q: '', sel: null, busy: false, confirm: null, stats: {} };

  const post = (name, body = {}) => fetch(`https://${RES}/${name}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  }).then(r => r.json()).catch(() => ({ ok: false, error: 'error' }));

  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  // The operator's number format (UI theme) wins over the one of the language.
  const locale = () => TEUI.current().numberLocale || T('numberLocale');
  const fmt = n => TEUI.fmt.number(Number(n || 0), { locale: locale() });
  const coinsTxt = n => `${fmt(n)} ${Math.abs(n) === 1 ? T('coin') : T('coins')}`;
  const icon = id => TEIcons.get(id);
  const date = ts => TEUI.fmt.date(ts * 1000, { locale: locale(), day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' });
  const day = ts => TEUI.fmt.date(ts * 1000, { locale: locale(), day: '2-digit', month: '2-digit', year: 'numeric' });
  const img = (src, cls = '') => src ? `<img class="${cls}" src="${esc(src)}" alt="" onerror="this.outerHTML='${icon('car').replace(/"/g, '&quot;')}'">` : icon('car');
  const badge = (kind, text) => `<span class="te-badge${kind ? ' te-badge--' + kind : ''}">${esc(text)}</span>`;

  // te-enter / te-enter--in: the start state has to be laid out before the target is set, or nothing animates.
  // Reading offsetWidth forces that layout; unlike waiting for a frame it also works while the page is throttled.
  function enter(el) {
    el.classList.remove('te-enter--in');
    el.classList.add('te-enter');
    void el.offsetWidth;
    el.classList.add('te-enter--in');
  }

  function toast(title, text, kind) {
    const el = document.createElement('div');
    el.className = `te-toast te-toast--${kind === 'error' ? 'error' : 'ok'}`;
    el.setAttribute('role', kind === 'error' ? 'alert' : 'status');
    el.innerHTML = `<span class="te-toast__icon">${icon(kind ? 'alert' : 'check')}</span><div><div class="te-toast__title">${esc(title)}</div>${text ? `<div class="te-toast__text">${esc(text)}</div>` : ''}</div>`;
    $('#toasts').appendChild(el);
    enter(el);
    setTimeout(() => {
      el.classList.add('is-leaving');
      el.classList.remove('te-enter--in');
      setTimeout(() => el.remove(), 200);
    }, 5200);
  }

  function showSheet(el) {
    el.hidden = false;
    enter(el);
    enter(el.querySelector('.te-modal'));
  }
  function hideSheet(el) {
    el.hidden = true;
    el.classList.remove('te-enter', 'te-enter--in');
  }

  const current = () => state.data && state.data.catalog.items.find(i => i.id === state.sel);

  function list() {
    if (!state.data) return [];
    const q = state.q.trim().toLowerCase();
    let l = state.data.catalog.items.filter(i => state.cat === 'all' || i.category === state.cat);
    if (q) l = l.filter(i => i.label.toLowerCase().includes(q) || i.model.toLowerCase().includes(q));
    return l;
  }

  function setBalance(n) {
    if (state.data) state.data.balance = n;
    $('#balance').textContent = fmt(n);
    $('#balance2').textContent = fmt(n);
    renderStage();
  }

  function renderCats() {
    const all = state.data.catalog.items;
    const rows = Model.tabs(state.data.catalog, T('all'));
    $('#cats').innerHTML = rows.map(r => {
      const fresh = r.id !== 'all' && all.some(i => i.category === r.id && i.isNew);
      const on = state.cat === r.id;
      return `<button type="button" class="te-tab${on ? ' is-active' : ''}" role="tab" aria-selected="${on}" data-cat="${r.id}">${esc(r.label)}${fresh ? '<span class="cat__dot"></span>' : ''}</button>`;
    }).join('');
  }

  function renderCards() {
    const l = list();
    if (!l.some(i => i.id === state.sel)) state.sel = l[0] ? l[0].id : null;
    $('#count').textContent = `${l.length} ${l.length === 1 ? T('vehicle') : T('vehicles')}`;
    $('#cards').innerHTML = l.length ? l.map(i => `
      <div class="card${i.id === state.sel ? ' is-active' : ''}${i.stock === 0 ? ' is-out' : ''}" data-id="${i.id}" role="option" aria-selected="${i.id === state.sel}" tabindex="${i.id === state.sel ? 0 : -1}">
        <span class="card__flags">${i.isNew ? badge('accent', T('isNew')) : ''}${i.discount > 0 ? badge('ok', `−${i.discount} %`) : ''}${i.stock > 0 ? badge('', T('limited')) : ''}</span>
        ${i.stock > 0 ? `<span class="card__left">${badge('warn', T('left', fmt(i.stock)))}</span>` : ''}
        <div class="card__img">${img(i.image)}</div>
        <div class="card__foot"><span class="card__name">${esc(i.label)}</span><span class="card__price"><span class="coin">${icon('coin')}</span>${fmt(i.final)}</span></div>
      </div>`).join('') : `<div class="empty te-empty">${esc(T('noVehicle'))}</div>`;
    renderStage(true);
  }

  async function loadStats(i) {
    if (state.stats[i.model]) return state.stats[i.model];
    const s = await post('stats', { model: i.model });
    state.stats[i.model] = s && s.ok ? s : { ok: false };
    return state.stats[i.model];
  }

  function renderStats(i, s) {
    if (!s || !s.ok) {
      $('#stats').innerHTML = `<div class="muted te-muted">${esc(T('noStats'))}</div>`;
      return;
    }
    const clamp = v => Math.max(0.04, Math.min(1, v));
    const rows = [
      [T('topSpeed'), `${fmt(s.speed)} km/h`, clamp(s.speed / 330)],
      [T('accel'), `${Math.round(clamp(s.accel / 0.55) * 100)}`, clamp(s.accel / 0.55)],
      [T('brakes'), `${Math.round(clamp(s.brake / 1.6) * 100)}`, clamp(s.brake / 1.6)],
      [T('traction'), `${Math.round(clamp(s.traction / 3.3) * 100)}`, clamp(s.traction / 3.3)],
    ];
    $('#stats').innerHTML = rows.map(r => `
      <div class="stat"><div class="stat__head"><span>${r[0]}</span><b>${r[1]}</b></div><div class="te-gauge__track"><div class="te-gauge__fill te-gauge__fill--ok stat__fill" style="--v:0" data-v="${r[2]}"></div></div></div>`).join('');
    requestAnimationFrame(() => $$('#stats .stat__fill').forEach(f => f.style.setProperty('--v', f.dataset.v)));
    if (s.class != null && T('classes')[s.class]) $('#vclass').textContent = T('classes')[s.class];
    renderFacts(i);
  }

  function renderFacts(i) {
    const s = state.stats[i.model];
    $('#facts').innerHTML = Model.facts(state.data, i, s && s.ok ? Number(s.seats) : 0).map(f => `
      <div class="fact">${icon(f.icon)}<span><small>${esc(T(f.key))}</small><b${f.key === 'delivery' ? '' : ' class="te-num"'}>${esc(f.key === 'trunk' ? fmt(f.value) : f.value)}</b></span></div>`).join('');
  }

  function renderStage(animate) {
    const i = current();
    const show = !!i;
    $('#stage').style.visibility = show ? 'visible' : 'hidden';
    if (!i) return;
    const cat = state.data.catalog.categories.find(c => c.id === i.category);
    if (animate) {
      $('#carimg').innerHTML = img(i.image);
      $('#vclass').textContent = cat ? cat.label : '';
      $('#stats').innerHTML = $$('#stats .stat').length ? $('#stats').innerHTML : '';
      loadStats(i).then(s => { if (state.sel === i.id) renderStats(i, s); });
    }
    $('#vname').textContent = i.label;
    const badges = [];
    if (i.isNew) badges.push(badge('accent', T('isNew')));
    if (i.discount > 0) badges.push(badge('ok', `−${i.discount} %${i.discountUntil ? ' ' + T('until') + ' ' + day(i.discountUntil) : ''}`));
    if (i.stock === 0) badges.push(badge('bad', T('soldOut')));
    else if (i.stock > 0) badges.push(badge('', T('limited')) + badge('warn', T('onlyLeft', fmt(i.stock))));
    $('#badges').innerHTML = badges.join('');

    renderFacts(i);

    const sold = i.stock === 0;
    const enough = state.data.balance >= i.final;
    $('#price').textContent = fmt(i.final);
    $('#oldprice').textContent = i.discount > 0 ? fmt(i.price) : '';
    const note = $('#pricenote');
    note.classList.toggle('is-short', !enough && !sold);
    note.textContent = sold ? T('soldOutNote') : (enough ? T('afterBuy', coinsTxt(state.data.balance - i.final)) : T('missing', coinsTxt(i.final - state.data.balance)));
    const td = $('#tdbtn');
    td.hidden = !(state.data.testdrive && i.testdrive);
    $('#tdlabel').textContent = `${T('testdrive')} · ${state.data.testdrive} s`;
    const buy = $('#buybtn');
    buy.disabled = sold;
    buy.textContent = sold ? T('soldOut') : (enough ? T('buy') : T('topUp'));
    buy.dataset.mode = enough ? 'buy' : 'wallet';
  }

  async function renderHistory() {
    const box = $('#history');
    box.innerHTML = `<div class="muted te-muted">${esc(T('loading'))}</div>`;
    const res = await post('history');
    const l = res && res.list || [];
    box.innerHTML = l.length ? l.map(r => `
      <div class="hrow">
        <div class="hrow__main"><b>${esc(T('reason')[r.reason] || r.reason)}${r.ref ? ` · <span class="te-num">${esc(r.ref)}</span>` : ''}</b><small class="te-num">${esc(date(r.at))}</small></div>
        <span class="hrow__delta${r.delta < 0 ? ' is-neg' : ''}">${r.delta > 0 ? '+' : ''}${fmt(r.delta)}</span>
      </div>`).join('') : `<div class="muted te-muted">${esc(T('noHistory'))}</div>`;
  }

  function openWallet(tab = 'redeem') {
    showSheet($('#wallet'));
    $('#redeemmsg').textContent = '';
    setTab(tab);
  }
  function setTab(tab) {
    $$('[data-tab]').forEach(t => {
      t.classList.toggle('is-active', t.dataset.tab === tab);
      t.setAttribute('aria-selected', String(t.dataset.tab === tab));
    });
    $$('.tabpane').forEach(p => { p.hidden = p.dataset.pane !== tab; });
    if (tab === 'history') renderHistory();
    if (tab === 'redeem') setTimeout(() => $('#code').focus(), 40);
  }

  function openConfirm() {
    const i = current();
    if (!i) return;
    state.confirm = i;
    $('#c-img').innerHTML = img(i.image);
    $('#c-title').textContent = i.label;
    $('#c-desc').textContent = T(Model.textKey('confirmDesc', Model.garageOf(state.data, i)), Model.garageOf(state.data, i));
    $('#c-now').textContent = fmt(state.data.balance);
    $('#c-price').textContent = `− ${fmt(i.final)}`;
    $('#c-after').textContent = fmt(state.data.balance - i.final);
    showSheet($('#confirm'));
    $('#c-ok').focus();
  }
  function closeConfirm() { state.confirm = null; hideSheet($('#confirm')); }
  function closeWallet() { hideSheet($('#wallet')); }

  async function buy() {
    const i = state.confirm;
    if (!i || state.busy) return;
    state.busy = true;
    $('#c-ok').disabled = true;
    const res = await post('buy', { id: i.id });
    state.busy = false;
    $('#c-ok').disabled = false;
    closeConfirm();
    if (!res.ok) return toast(T('buyFailed'), ERR(res.error), 'error');
    if (i.stock > 0) i.stock -= 1;
    setBalance(res.balance);
    renderCards();
    toast(T('bought', res.label), T(Model.textKey('boughtText', res.garage), res.plate, res.garage));
  }

  async function redeem(e) {
    e.preventDefault();
    const input = $('#code');
    const code = input.value.trim();
    const msg = $('#redeemmsg');
    if (!code || state.busy) return;
    state.busy = true;
    $('#redeembtn').disabled = true;
    msg.className = 'msg';
    msg.textContent = T('checking');
    const res = await post('redeem', { code });
    state.busy = false;
    $('#redeembtn').disabled = false;
    if (res.ok) {
      input.value = '';
      msg.className = 'msg is-ok';
      msg.textContent = T('credited', coinsTxt(res.coins));
      setBalance(res.balance);
    } else {
      msg.className = 'msg is-err';
      msg.textContent = ERR(res.error);
    }
  }

  async function testdrive() {
    if (state.busy) return;
    state.busy = true;
    const res = await post('testdrive', { id: state.sel });
    state.busy = false;
    if (!res.ok) toast(T('testdriveFailed'), ERR(res.error), 'error');
  }

  function close() { post('close'); }

  function open(data) {
    applyTexts(data.locale);
    applyBrand(data);
    state.data = data;
    state.cat = Model.openTab(state.cat, data.catalog);
    $('#storeurl').textContent = data.storeUrl || '';
    $('#balance').textContent = fmt(data.balance);
    $('#balance2').textContent = fmt(data.balance);
    closeWallet();
    closeConfirm();
    $('#app').hidden = false;
    applyLogo();
    renderCats();
    renderCards();
    if (data.view && data.view.startsWith('testdrive:')) toast(T('testdriveOver'), T('driveEnd')[data.view.split(':')[1]] || '');
  }

  function update(data) {
    data.view = null;
    applyBrand(data);
    state.data = data;
    applyLogo();
    state.cat = Model.openTab(state.cat, data.catalog);
    $('#storeurl').textContent = data.storeUrl || '';
    $('#balance').textContent = fmt(data.balance);
    $('#balance2').textContent = fmt(data.balance);
    const keep = $('#cards').scrollLeft;
    renderCats();
    renderCards();
    $('#cards').scrollLeft = keep;
  }

  let driveTimer = null;
  function drive(m) {
    clearInterval(driveTimer);
    $('#drive').hidden = !m.active;
    if (!m.active) return;
    $('#drive-label').textContent = m.label;
    const end = Date.now() + m.ends * 1000;
    const tick = () => {
      const s = Math.max(0, Math.ceil((end - Date.now()) / 1000));
      $('#drive-time').textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
    };
    tick();
    driveTimer = setInterval(tick, 250);
  }

  function step(dir) {
    const l = list();
    const idx = l.findIndex(i => i.id === state.sel);
    const next = l[Math.max(0, Math.min(l.length - 1, idx + dir))];
    if (!next || next.id === state.sel) return;
    select(next.id);
  }

  function select(id) {
    state.sel = id;
    $$('#cards .card').forEach(c => {
      const on = Number(c.dataset.id) === id;
      c.classList.toggle('is-active', on);
      c.setAttribute('aria-selected', String(on));
      c.tabIndex = on ? 0 : -1;
    });
    const el = $(`#cards .card[data-id="${id}"]`);
    if (el) {
      el.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: calm() ? 'auto' : 'smooth' });
      if (document.activeElement && document.activeElement.closest('#cards')) el.focus({ preventScroll: true });
    }
    renderStage(true);
  }

  window.addEventListener('message', e => {
    const m = e.data || {};
    if (m.action === 'te:theme') { TEUI.theme(m.theme); applyLogo(); fit(); }
    else if (m.type === 'open') open(m.data);
    else if (m.type === 'close') { closeConfirm(); closeWallet(); $('#app').hidden = true; }
    else if (m.type === 'balance') setBalance(m.balance);
    else if (m.type === 'update' && state.data) update(m.data);
    else if (m.type === 'testdrive') drive(m);
  });

  document.addEventListener('click', e => {
    const cat = e.target.closest('[data-cat]');
    if (cat) {
      state.cat = cat.dataset.cat === 'all' ? 'all' : Number(cat.dataset.cat);
      renderCats();
      renderCards();
      $('#cards').scrollLeft = 0;
      return;
    }
    const card = e.target.closest('.card[data-id]');
    if (card) return select(Number(card.dataset.id));
    const tab = e.target.closest('[data-tab]');
    if (tab) return setTab(tab.dataset.tab);
    if (e.target.classList.contains('sheet')) {
      if (e.target.id === 'confirm') closeConfirm(); else closeWallet();
      return;
    }
    const act = e.target.closest('[data-action]');
    if (!act || act.disabled) return;
    const a = act.dataset.action;
    if (a === 'close') close();
    else if (a === 'wallet') openWallet();
    else if (a === 'wallet-close') closeWallet();
    else if (a === 'buy') (act.dataset.mode === 'wallet' ? openWallet() : openConfirm());
    else if (a === 'testdrive') testdrive();
    else if (a === 'c-cancel') closeConfirm();
    else if (a === 'c-ok') buy();
    else if (a === 'prev') step(-1);
    else if (a === 'next') step(1);
  });

  document.addEventListener('keydown', e => {
    if ($('#app').hidden) return;
    if (e.key === 'Escape') {
      if (!$('#confirm').hidden) closeConfirm();
      else if (!$('#wallet').hidden) closeWallet();
      else close();
      return;
    }
    if (e.target.tagName === 'INPUT') return;
    const card = e.target.closest && e.target.closest('.card[data-id]');
    if (card && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); select(Number(card.dataset.id)); return; }
    if (e.key === 'ArrowRight') step(1);
    if (e.key === 'ArrowLeft') step(-1);
  });

  // The window is laid out for 1280×860: the operator scale of the UI theme sets the size, but never beyond the screen.
  function fit() { document.body.style.zoom = Math.min(TEUI.current().scale, innerWidth / 1280, innerHeight / 860).toFixed(3); }
  const calm = () => TEUI.current().motion !== 'normal' || matchMedia('(prefers-reduced-motion: reduce)').matches;

  TEIcons.mount();
  TEUI.theme(TEUI.current());
  fit();
  window.addEventListener('resize', fit);

  $('#search').addEventListener('input', e => { state.q = e.target.value; renderCards(); });
  $('#redeemform').addEventListener('submit', redeem);
  const strip = $('#cards');
  let target = 0, raf = 0;
  const glide = () => {
    const d = target - strip.scrollLeft;
    if (Math.abs(d) < 0.5) { strip.scrollLeft = target; raf = 0; return; }
    strip.scrollLeft += calm() ? d : d * 0.18;
    raf = requestAnimationFrame(glide);
  };
  strip.addEventListener('wheel', e => {
    const delta = Math.abs(e.deltaY) > Math.abs(e.deltaX) ? e.deltaY : e.deltaX;
    if (!delta) return;
    e.preventDefault();
    if (!raf) target = strip.scrollLeft;
    const step = e.deltaMode === 1 ? delta * 40 : delta;
    target = Math.max(0, Math.min(strip.scrollWidth - strip.clientWidth, target + step * 1.2));
    if (!raf) raf = requestAnimationFrame(glide);
  }, { passive: false });

  TEUI.ready();
})();
