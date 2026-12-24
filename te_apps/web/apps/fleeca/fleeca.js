(function () {
  'use strict';

  const App = window.App, esc = App.esc, APP = 'fleeca';
  const root = document.getElementById('app');
  const PATHS = {
    repeat: '<path d="M4 11V9a3 3 0 0 1 3-3h12l-3-3"/><path d="M20 13v2a3 3 0 0 1-3 3H5l3 3"/>',
    person: '<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 4-6 8-6s8 2 8 6"/>',
    bank: '<path d="M3 9.5L12 4l9 5.5"/><path d="M5 10v8M9.7 10v8M14.3 10v8M19 10v8M3 20h18"/>',
    receipt: '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2Z"/><path d="M9 8h6M9 12h6"/>',
    transfer: '<path d="M4 8h14l-3-3M20 16H6l3 3"/>',
    people: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c0-3.5 3-5.5 6.5-5.5s6.5 2 6.5 5.5"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18 14.8c2 .7 3.5 2.4 3.5 5.2"/>',
    key: '<circle cx="8" cy="15" r="4"/><path d="M11 12l9-9M17 6l3 3M15 8l2 2"/>',
    logout: '<path d="M15 4h4v16h-4"/><path d="M10 8l-4 4 4 4M6 12h10"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>',
    case: '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V4h6v3M3 12h18"/>',
  };
  const ic = (name) => `<svg viewBox="0 0 24 24">${PATHS[name] || ''}</svg>`;
  const LOGO = '<span class="bk-logo"><span class="bk-logo__mark"></span>FLEECA</span>';
  const REASON_CODES = ['wrong', 'noaccount', 'locked', 'format', 'busy', 'error', 'unsupported'];
  const reasonText = (r) => App.t('ui_fleeca_err_' + (REASON_CODES.includes(r) ? r : 'error'));
  const TX_TYPES = ['transfer', 'deposit', 'withdraw', 'invoice', 'salary', 'standing_order'];
  const txLabel = (type) => App.t(TX_TYPES.includes(type) ? 'ui_fleeca_tx_' + type : 'ui_fleeca_tx_booking');
  const TYPE_ICON = { personal: 'person', job: 'case', shared: 'people' };
  // what the banking script behind te_bridge can do (getBankingFeatures); unknown = only what always works
  let FEATURES = null;
  const F = () => FEATURES || {};
  const INV = () => F().invoices || {};
  const invTabs = () => (INV().list ? [['in', App.t('ui_fleeca_inv_received')]] : []).concat(INV().create ? [['new', App.t('ui_fleeca_inv_create')]] : []);

  const B = { booting: true, token: null, data: null, loading: false, failed: false, at: 0, iban: null, invIban: null, tab: 'tx', inv: 'in', busy: false, invData: null, invAt: 0, invLoading: false, invDays: 30, all: null, allQ: '', draft: {}, score: null, due: null, dueAt: 0 };

  const rpc = (op, args) => App.rpc(APP, op, args);
  const toast = (text) => App.toast('Fleeca', text);
  const h = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild; };
  const money = (n) => App.money(n);
  const toDate = (v) => {
    if (v == null) return null;
    const d = typeof v === 'number' ? new Date(v) : new Date(String(v).replace(' ', 'T'));
    return isNaN(d.getTime()) ? null : d;
  };
  const dateTime = (v) => { const d = toDate(v); return d ? App.date(d, { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : ''; };
  const dateOnly = (v) => { const d = toDate(v); return d ? App.date(d, { day: '2-digit', month: '2-digit', year: 'numeric' }) : '—'; };
  const same = (a, b) => String(a || '').toUpperCase() === String(b || '').toUpperCase();
  const openBills = (n) => App.t(n === 1 ? 'ui_fleeca_open_bills_one' : 'ui_fleeca_open_bills_other', { n });
  const everyDays = (n) => App.t(n === 1 ? 'ui_fleeca_every_days_one' : 'ui_fleeca_every_days_other', { n });
  const typing = () => { const f = document.activeElement; return !!(f && f.matches && f.matches('.bk input, .bk select, .bk textarea')); };
  const sheetOpen = () => !!document.querySelector('.fl-scrim');
  const visible = () => window.innerWidth > 0 && !document.hidden;

  const reset = () => { B.token = null; B.data = null; B.loading = false; B.failed = false; B.at = 0; B.iban = null; B.invIban = null; B.tab = 'tx'; B.inv = 'in'; B.invData = null; B.invAt = 0; B.invLoading = false; B.all = null; B.allQ = ''; B.draft = {}; B.score = null; };

  function render() {
    const keep = ['.bk', '.bk-body', '.bk-accs'].map((sel) => { const el = root.querySelector(sel); return el ? [el.scrollTop, el.scrollLeft] : [0, 0]; });
    root.replaceChildren(view());
    ['.bk', '.bk-body', '.bk-accs'].forEach((sel, i) => { const el = root.querySelector(sel); if (el) { el.scrollTop = keep[i][0]; el.scrollLeft = keep[i][1]; } });
  }

  function sheet(html, onMount) {
    const scrim = document.createElement('div');
    scrim.className = 'fl-scrim bk-sheet';
    scrim.innerHTML = `<div class="fl-modal"><div class="sh">${html}</div></div>`;
    document.body.appendChild(scrim);
    requestAnimationFrame(() => requestAnimationFrame(() => scrim.classList.add('is-in')));
    const close = () => { scrim.classList.remove('is-in'); setTimeout(() => scrim.remove(), 180); };
    scrim.addEventListener('click', (e) => { if (e.target === scrim || e.target.closest('[data-close]')) close(); });
    if (onMount) onMount(scrim, close);
    return close;
  }

  const dueFor = (iban) => {
    const by = B.due && B.due.byIban;
    if (!by) return null;
    const k = Object.keys(by).find((x) => same(x, iban));
    return k ? Number(by[k]) || 0 : 0;
  };

  const checkDue = () => {
    B.dueAt = Date.now();
    rpc('open', B.token ? { token: B.token } : {}).then((res) => {
      if (!res.ok || !res.data) return;
      const before = B.due, next = res.data;
      if (next.features) FEATURES = next.features;
      B.due = next;
      App.badge(next.count);
      if (JSON.stringify(before) !== JSON.stringify(next) && !typing() && !sheetOpen()) render();
    });
  };

  const openDue = () => {
    B.tab = 'inv';
    B.inv = 'in';
    const by = (B.due && B.due.byIban) || {};
    if (!(dueFor(B.invIban || B.iban) > 0)) {
      const target = Object.keys(by).find((k) => by[k] > 0);
      if (target && B.data && B.data.accounts.some((a) => same(a.iban, target))) { B.iban = B.data.accounts.find((a) => same(a.iban, target)).iban; B.invIban = null; }
      else if (target) B.invIban = target;
    }
    if (B.token && B.invData) loadInvoices(true);
    render();
  };

  const refresh = () => {
    if (!B.token || B.loading) return;
    B.loading = true;
    rpc('data', { token: B.token }).then((res) => {
      B.loading = false;
      if (res.ok) {
        B.data = res.data;
        if (res.data.features) FEATURES = res.data.features;
        B.at = Date.now();
        if (!B.data.accounts.some((a) => same(a.iban, B.iban))) B.iban = B.data.accounts.length ? B.data.accounts[0].iban : null;
      } else if (res.reason === 'session') {
        reset();
      } else {
        B.failed = true;
      }
      if (!sheetOpen() || !B.token) render();
    });
  };

  const act = (name, args, done) => {
    if (B.busy) return;
    B.busy = true;
    rpc('action', { token: B.token, name, args }).then((res) => {
      B.busy = false;
      if (res.reason === 'session') { reset(); render(); return; }
      if (res.ok) { if (done) done(); refresh(); if (B.invData) loadInvoices(true); if (B.all) loadAll(); checkDue(); }
      else toast(res.message || REASONS[res.reason] || REASONS.error);
    });
  };

  const loadInvoices = (force) => {
    if (!B.token || B.invLoading || (!force && B.invData && Date.now() - B.invAt < 15000)) return;
    B.invLoading = true;
    rpc('invoices', { token: B.token, days: B.invDays }).then((res) => {
      B.invLoading = false;
      B.invAt = Date.now();
      if (res.ok) { B.invData = res.data; if (!res.data.all && B.inv === 'all') B.inv = 'in'; }
      else if (!B.invData) B.invData = { accounts: [], received: [], sent: [], all: false };
      if (B.token && B.tab === 'inv' && !typing() && !sheetOpen()) render();
    });
  };
  const loadAll = () => rpc('invoicesAll', { token: B.token }).then((res) => {
    B.all = res.ok ? res.data : [];
    if (B.token && B.tab === 'inv' && B.inv === 'all' && !typing()) render();
  });

  const loggedIn = (token) => {
    B.token = token;
    B.data = null;
    B.failed = false;
    refresh();
    checkDue();
    render();
  };

  function newPinSheet(pin) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(App.t('ui_common_cancel'))}</button><b>${esc(App.t('ui_fleeca_newpin_title'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(App.t('ui_fleeca_newpin_text'))}</p>
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(App.t('ui_fleeca_pin_new'))}" data-f="a">
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(App.t('ui_fleeca_pin_repeat'))}" style="margin-top:10px" data-f="b">
      <p class="bk-err" data-err></p>
      <button class="bk-btn bk-btn--block" data-ok>${esc(App.t('ui_fleeca_save'))}</button></div>`,
    (box, close) => {
      const err = box.querySelector('[data-err]');
      box.querySelector('[data-ok]').addEventListener('click', () => {
        const a = box.querySelector('[data-f="a"]').value, b = box.querySelector('[data-f="b"]').value;
        if (!/^\d{4}$/.test(a) || a === '1234') { err.textContent = reasonText('format'); return; }
        if (a !== b) { err.textContent = App.t('ui_fleeca_pin_mismatch'); return; }
        rpc('setPin', { pin, newPin: a }).then((res) => {
          if (!res.ok) { err.textContent = reasonText(res.reason); return; }
          close();
          loggedIn(res.token);
          toast(App.t('ui_fleeca_toast_pin_saved'));
        });
      });
    });
  }

  function loginView() {
    const usePin = !FEATURES || FEATURES.pin;
    const el = h(`<div class="bk bk--login"><div class="bk-login">
      ${LOGO}<div class="bk-login__title">${esc(App.t('ui_fleeca_online_banking'))}</div>
      ${B.due && B.due.count ? `<div class="bk-due bk-due--login">${ic('receipt')}<span>${App.t(B.due.count === 1 ? 'ui_fleeca_login_due_one' : 'ui_fleeca_login_due_other', { bills: `<b>${esc(openBills(B.due.count))}</b>` })}</span></div>` : ''}
      ${usePin ? `<label class="bk-field"><span>${esc(App.t('ui_fleeca_pin'))}</span><input data-f="pin" type="password" inputmode="numeric" maxlength="4" placeholder="••••" autocomplete="off"></label>` : ''}
      <p class="bk-err" data-err></p>
      <button class="bk-btn bk-btn--block" data-act="login">${esc(App.t('ui_fleeca_login'))}</button>
      <p class="bk-fine">${esc(App.t(usePin ? 'ui_fleeca_login_hint_pin' : 'ui_fleeca_login_hint'))}</p>
    </div></div>`);
    const err = el.querySelector('[data-err]');
    const submit = () => {
      const field = el.querySelector('[data-f="pin"]');
      const pin = field ? field.value : '';
      if (usePin && !/^\d{4}$/.test(pin)) { err.textContent = App.t('ui_fleeca_err_pin_enter'); return; }
      if (B.busy) return;
      B.busy = true;
      err.textContent = '';
      rpc('login', { pin }).then((res) => {
        B.busy = false;
        if (res.ok) { loggedIn(res.token); return; }
        if (res.reason === 'default') { newPinSheet(pin); return; }
        err.textContent = reasonText(res.reason);
      });
    };
    el.addEventListener('click', (e) => { if (e.target.closest('[data-act="login"]')) submit(); });
    el.addEventListener('keydown', (e) => { if (e.key === 'Enter') submit(); });
    return el;
  }

  function changePinSheet() {
    const fee = B.data && B.data.pinFee;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(App.t('ui_common_cancel'))}</button><b>${esc(App.t('ui_fleeca_change_pin'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(App.t('ui_fleeca_changepin_text'))}${fee ? ' ' + esc(App.t('ui_fleeca_changepin_fee', { amount: money(fee) })) : ''}</p>
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(App.t('ui_fleeca_pin_current'))}" data-f="old">
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(App.t('ui_fleeca_pin_new'))}" style="margin-top:10px" data-f="a">
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(App.t('ui_fleeca_pin_new_repeat'))}" style="margin-top:10px" data-f="b">
      <p class="bk-err" data-err></p>
      <button class="bk-btn bk-btn--block" data-ok>${esc(App.t('ui_fleeca_change_pin'))}</button></div>`,
    (box, close) => {
      const err = box.querySelector('[data-err]');
      box.querySelector('[data-ok]').addEventListener('click', () => {
        const old = box.querySelector('[data-f="old"]').value, a = box.querySelector('[data-f="a"]').value, b = box.querySelector('[data-f="b"]').value;
        if (!/^\d{4}$/.test(old)) { err.textContent = App.t('ui_fleeca_err_pin_current_enter'); return; }
        if (!/^\d{4}$/.test(a) || a === '1234') { err.textContent = reasonText('format'); return; }
        if (a !== b) { err.textContent = App.t('ui_fleeca_pin_mismatch'); return; }
        rpc('changePin', { token: B.token, pin: old, newPin: a }).then((res) => {
          if (!res.ok) { err.textContent = res.reason === 'wrong' ? App.t('ui_fleeca_err_pin_current_wrong') : (res.message || reasonText(res.reason)); return; }
          B.token = res.token;
          close();
          refresh();
          toast(App.t('ui_fleeca_toast_pin_changed'));
        });
      });
    });
  }

  // Name of the recipient for the confirmation, only for somebody standing next to the player: the same people "Nearby"
  // names. Any other number stays a number, so nobody can look up names by trying ids.
  function recipient(to) {
    const id = (/^#\s*(\d+)$/.exec(to) || [])[1];
    return App.post('nearby').then((ids) => rpc('nearby', { token: B.token, ids: Array.isArray(ids) ? ids : [] })).then((res) => {
      const list = res && res.ok && Array.isArray(res.data) ? res.data : [];
      const hit = list.find((p) => (id ? Number(p.id) === Number(id) : same(p.iban, to.replace(/\s/g, ''))));
      return hit ? `<b>${esc(hit.name)}</b> (${esc(to)})` : `<b>${esc(to)}</b>`;
    }).catch(() => `<b>${esc(to)}</b>`);
  }

  function confirmSheet(title, text, label, onOk) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(App.t('ui_common_cancel'))}</button><b>${esc(title)}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${text}</p><button class="bk-btn bk-btn--block" data-ok>${esc(label)}</button></div>`,
    (box, close) => { box.querySelector('[data-ok]').addEventListener('click', () => { close(); onOk(); }); });
  }

  const accountName = (iban) => { const a = B.data.accounts.find((x) => same(x.iban, iban)); return a ? a.label : iban; };

  function tabTx(acc) {
    const list = B.data.transactions.filter((t) => same(t.from, acc.iban) || same(t.to, acc.iban)).slice(0, 60);
    if (!list.length) return `<div class="bk-empty">${esc(App.t('ui_fleeca_tx_empty'))}</div>`;
    return list.map((t) => {
      const out = same(t.from, acc.iban);
      const other = out ? t.to : t.from;
      return `<div class="bk-row"><span class="bk-row__ic">${ic(out ? 'transfer' : 'receipt')}</span><div class="bk-row__main"><b>${esc(t.reason || txLabel(t.type))}</b><span class="bk-sub">${esc(dateTime(t.time))}${other ? ' · ' + esc(other) : ''}</span></div><span class="bk-val ${out ? 'bk-neg' : 'bk-pos'}">${out ? '−' : '+'} ${money(t.amount)}</span></div>`;
    }).join('');
  }

  function tabSend(acc) {
    return `<div class="bk-form">
      <label class="bk-field bk-field--full"><span>${esc(App.t(F().accountNumber ? 'ui_fleeca_recipient_account' : 'ui_fleeca_recipient_server'))}</span><input data-f="to" maxlength="64" autocomplete="off"></label>
      <label class="bk-field"><span>${esc(App.t('ui_fleeca_amount'))}</span><input data-f="amount" inputmode="numeric" maxlength="10" autocomplete="off"></label>
      <label class="bk-field"><span>${esc(App.t('ui_fleeca_from_account'))}</span><input value="${esc(acc.label)}" disabled></label>
      <label class="bk-field bk-field--full"><span>${esc(App.t('ui_fleeca_purpose'))}</span><input data-f="reason" maxlength="100" autocomplete="off"></label>
      <div class="bk-field--full"><button class="bk-btn" data-act="send">${ic('transfer')}${esc(App.t('ui_fleeca_transfer'))}</button></div></div>`;
  }

  function tabOrders(acc) {
    const list = B.data.orders.filter((o) => same(o.from, acc.iban) || same(o.to, acc.iban));
    const rows = list.map((o) => {
      const out = same(o.from, acc.iban);
      return `<div class="bk-row"><span class="bk-row__ic">${ic('repeat')}</span><div class="bk-row__main"><b>${esc(o.label || App.t('ui_fleeca_tx_standing_order'))}</b><span class="bk-sub">${esc(out ? App.t('ui_fleeca_to_name', { name: o.to }) : App.t('ui_fleeca_from_name', { name: o.from }))} · ${esc(everyDays(Number(o.days) || 30))} · ${esc(App.t('ui_fleeca_order_next', { date: dateOnly(o.next) }))}</span></div>
        <span class="bk-chip ${o.active ? 'bk-chip--open' : 'bk-chip--off'}">${esc(App.t(o.active ? 'ui_fleeca_order_active' : 'ui_fleeca_order_paused'))}</span><span class="bk-amt ${out ? 'bk-neg' : 'bk-pos'}">${out ? '−' : '+'} ${money(o.amount)}</span>
        ${out ? `<span class="bk-row__acts"><button class="bk-btn bk-btn--sm bk-btn--grey" data-act="toggle" data-id="${Number(o.id)}">${esc(App.t(o.active ? 'ui_fleeca_pause' : 'ui_fleeca_resume'))}</button><button class="bk-btn bk-btn--sm bk-btn--grey" data-act="delorder" data-id="${Number(o.id)}">${esc(App.t('ui_fleeca_delete'))}</button></span>` : ''}</div>`;
    }).join('');
    return `${rows || `<div class="bk-empty">${esc(App.t('ui_fleeca_orders_empty'))}</div>`}
      <button class="bk-btn bk-btn--line" data-act="neworder" style="margin-top:14px">${ic('plus')}${esc(App.t('ui_fleeca_order_new'))}</button>`;
  }

  const STATUS = { pending: 'bk-chip--open', overdue: 'bk-chip--bad', paid: '', declined: 'bk-chip--bad', recalled: 'bk-chip--off' };
  const statusChip = (s) => { const c = Object.prototype.hasOwnProperty.call(STATUS, s) ? [App.t('ui_fleeca_status_' + s), STATUS[s]] : [s || '—', 'bk-chip--off']; return `<span class="bk-chip ${c[1]}">${esc(c[0])}</span>`; };
  const isOpen = (s) => s === 'pending' || s === 'overdue';
  const inOneWeek = () => new Date(Date.now() + 7 * 864e5).toISOString().slice(0, 10);
  const invAccount = (iban) => { const a = B.invData && B.invData.accounts.find((x) => same(x.iban, iban)); return a ? a.label : iban; };
  const dueTime = (v) => { const d = toDate(v.due); return d ? d.getTime() : 0; };
  const late = (v) => v.status === 'pending' && dueTime(v) > 0 && dueTime(v) < Date.now();
  const scoreText = (n) => App.t(n >= 700 ? 'ui_fleeca_score_good' : n >= 500 ? 'ui_fleeca_score_mid' : 'ui_fleeca_score_bad');
  const scoreHtml = () => {
    const sc = B.score;
    if (!sc) return '';
    if (sc.missing) return `<span class="bk-sub">${esc(App.t('ui_fleeca_score_missing'))}</span>`;
    return `<div><span class="bk-sub">${esc(App.t('ui_fleeca_account'))}</span><b>${esc(sc.label || sc.iban)}</b></div><div><span class="bk-sub">${esc(App.t('ui_fleeca_credit'))}</span><b>${Number(sc.score) || 0} <i>/ 1000</i></b></div><div><span class="bk-sub">${esc(App.t('ui_fleeca_grade'))}</span><span class="bk-chip ${sc.score >= 700 ? 'bk-chip--good' : sc.score >= 500 ? 'bk-chip--open' : 'bk-chip--bad'}">${esc(sc.grade)}</span></div><p>${esc(scoreText(Number(sc.score) || 0))}</p>`;
  };
  const allRows = () => {
    const q = B.allQ.trim().toLowerCase();
    const list = (B.all || []).filter((v) => !q || [v.toName, v.fromName, v.to, v.from, v.reason].some((x) => x && String(x).toLowerCase().includes(q)));
    if (!B.all) return `<div class="bk-empty">${esc(App.t('ui_fleeca_loading'))}</div>`;
    if (!list.length) return `<div class="bk-empty">${esc(App.t(q ? 'ui_fleeca_no_results' : 'ui_fleeca_all_empty'))}</div>`;
    return `<div class="bk-table"><div class="bk-tr bk-tr--head"><span>${esc(App.t('ui_fleeca_invoice'))}</span><span>${esc(App.t('ui_fleeca_debtor'))}</span><span>${esc(App.t('ui_fleeca_issuer'))}</span><span>${esc(App.t('ui_fleeca_credit'))}</span><span>${esc(App.t('ui_fleeca_state'))}</span><span>${esc(App.t('ui_fleeca_amount'))}</span></div>
      ${list.map((v) => `<div class="bk-tr"><span><b>${esc(v.reason || App.t('ui_fleeca_invoice'))}</b><small>${esc(App.t('ui_fleeca_due_created', { due: dateOnly(v.due), created: dateOnly(v.created) }))}</small></span>
        <span data-l="${esc(App.t('ui_fleeca_debtor'))}"><b>${esc(v.toName || v.to)}</b><small>${esc(v.to)}</small></span><span data-l="${esc(App.t('ui_fleeca_issuer'))}"><b>${esc(v.fromName || v.from)}</b><small>${esc(v.from)}</small></span>
        <span data-l="${esc(App.t('ui_fleeca_credit'))}"><span class="bk-chip ${['A+', 'A', 'B'].includes(v.grade) ? 'bk-chip--good' : ['C', 'D'].includes(v.grade) ? 'bk-chip--open' : 'bk-chip--bad'}">${esc(v.grade)}</span><small>${Number(v.score) || 0} / 1000</small></span>
        <span data-l="${esc(App.t('ui_fleeca_state'))}">${statusChip(v.status)}${isOpen(v.status) ? `<small>${esc(App.t(Number(v.days) === 1 ? 'ui_fleeca_days_open_one' : 'ui_fleeca_days_open_other', { n: Number(v.days) || 0 }))}</small>` : ''}</span><span class="bk-tr__amt">${money(v.amount)}</span></div>`).join('')}</div>`;
  };

  function tabInvoices(acc) {
    const D = B.invData;
    loadInvoices(false);
    if (!D) return `<div class="bk-empty">${esc(App.t('ui_fleeca_inv_loading'))}</div>`;
    const extra = D.accounts.filter((a) => !B.data.accounts.some((x) => same(x.iban, a.iban)));
    if (B.invIban && !extra.some((a) => same(a.iban, B.invIban))) B.invIban = null;
    const ctx = B.invIban || acc.iban;
    const open = D.received.filter((v) => isOpen(v.status) && same(v.to, ctx)).length;
    const tabs = invTabs().map((t) => (t[0] === 'in' ? ['in', App.t('ui_fleeca_inv_received'), open] : t)).concat(D.all ? [['all', App.t('ui_fleeca_inv_all')]] : []);
    if (!tabs.some((t) => t[0] === B.inv) && tabs.length) B.inv = tabs[0][0];
    const head = `${extra.length ? `<div class="bk-invaccs"><span class="bk-sub">${esc(App.t('ui_fleeca_inv_for'))}</span><div class="bk-seg"><button class="${B.invIban ? '' : 'is-on'}" data-invacc="">${esc(accountName(acc.iban))}</button>${extra.map((a) => `<button class="${same(a.iban, B.invIban) ? 'is-on' : ''}" data-invacc="${esc(a.iban)}">${esc(a.label)}</button>`).join('')}</div></div>` : ''}<div class="bk-invhead"><div class="bk-seg">${tabs.map((t) => `<button class="${B.inv === t[0] ? 'is-on' : ''}" data-inv="${t[0]}">${esc(t[1])}${t[2] ? `<i>${t[2]}</i>` : ''}</button>`).join('')}</div>
      ${B.inv === 'in' || B.inv === 'out' ? `<select class="bk-range" data-days>${[7, 14, 30].map((n) => `<option value="${n}" ${B.invDays === n ? 'selected' : ''}>${esc(App.t('ui_fleeca_last_days', { n }))}</option>`).join('')}</select>` : ''}</div>`;

    if (B.inv === 'all' && D.all) {
      if (!B.all) loadAll();
      return `${head}<label class="bk-search">${ic('search')}<input placeholder="${esc(App.t('ui_fleeca_search_placeholder'))}" maxlength="60" value="${esc(B.allQ)}" data-allq></label><div data-alllist>${allRows()}</div>`;
    }

    if (B.inv === 'new') {
      const d = B.draft;
      if (d.fromFor !== ctx || !d.from || !D.accounts.some((a) => same(a.iban, d.from))) d.from = (D.accounts.find((a) => same(a.iban, ctx)) || D.accounts[0] || {}).iban || '';
      d.fromFor = ctx;
      if (!d.due) d.due = inOneWeek();
      if (!D.accounts.length) return `${head}<div class="bk-empty">${esc(App.t('ui_fleeca_inv_no_account'))}</div>`;
      return `${head}<div class="bk-form bk-form--wide">
        <label class="bk-field"><span>${esc(App.t('ui_fleeca_from_account'))}</span><select data-d="from">${D.accounts.map((a) => `<option value="${esc(a.iban)}" ${same(a.iban, d.from) ? 'selected' : ''}>${esc(a.label)} (${esc(a.iban)})</option>`).join('')}</select></label>
        <label class="bk-field"><span>${esc(App.t('ui_fleeca_due_on'))}</span><input type="date" data-d="due" value="${esc(d.due)}"></label>
        <div class="bk-field bk-field--full"><span>${esc(App.t(F().accountNumber ? 'ui_fleeca_inv_to_account' : 'ui_fleeca_inv_to_server'))}</span><div class="bk-inline"><input data-d="to" maxlength="64" autocomplete="off" placeholder="${esc(App.t('ui_fleeca_example_id'))}" value="${esc(d.to || '')}"><button class="bk-btn bk-btn--grey" data-act="nearby">${ic('people')}${esc(App.t('ui_fleeca_nearby'))}</button></div></div>
        <label class="bk-field"><span>${esc(App.t('ui_fleeca_amount'))}</span><input data-d="amount" inputmode="numeric" maxlength="10" autocomplete="off" placeholder="0" value="${esc(d.amount || '')}"></label>
        <label class="bk-field"><span>${esc(App.t('ui_fleeca_subject'))}</span><input data-d="reason" maxlength="100" autocomplete="off" placeholder="${esc(App.t('ui_fleeca_subject_placeholder'))}" value="${esc(d.reason || '')}"></label>
        <div class="bk-score bk-field--full" data-score ${B.score ? '' : 'hidden'}>${scoreHtml()}</div>
        <div class="bk-field--full"><button class="bk-btn" data-act="sendinvoice">${ic('receipt')}${esc(App.t('ui_fleeca_inv_send'))}</button></div></div>`;
    }

    const incoming = B.inv !== 'out';
    const list = (incoming ? D.received : D.sent).filter((v) => same(incoming ? v.to : v.from, ctx)).sort((a, b) => {
      const o = isOpen(b.status) - isOpen(a.status);
      if (o) return o;
      return isOpen(a.status) ? dueTime(a) - dueTime(b) : dueTime(b) - dueTime(a);
    });
    const rows = list.map((v) => `<div class="bk-row${incoming && isOpen(v.status) ? ' is-due' : ''}"><span class="bk-row__ic">${ic('receipt')}</span><div class="bk-row__main"><b>${esc(incoming ? (v.fromName || v.from) : (v.toName || v.to))}</b><span class="bk-sub">${esc(v.reason || App.t('ui_fleeca_invoice'))} · ${esc(App.t('ui_fleeca_due_date', { date: dateOnly(v.due) }))} · ${esc(App.t(incoming ? 'ui_fleeca_to_name' : 'ui_fleeca_from_name', { name: invAccount(incoming ? v.to : v.from) }))}</span></div>
      ${statusChip(late(v) ? 'overdue' : v.status)}<span class="bk-amt">${money(v.amount)}</span>
      <span class="bk-row__acts">${incoming && v.status === 'pending' ? `<button class="bk-btn bk-btn--sm" data-act="pay" data-id="${Number(v.id)}">${esc(App.t('ui_fleeca_pay'))}</button>${v.noDecline ? '' : `<button class="bk-btn bk-btn--sm bk-btn--grey" data-act="decline" data-id="${Number(v.id)}">${esc(App.t('ui_fleeca_decline'))}</button>`}` : ''}${!incoming && v.canRecall ? `<button class="bk-btn bk-btn--sm bk-btn--grey bk-btn--auto" data-act="recall" data-id="${Number(v.id)}">${esc(App.t('ui_fleeca_recall'))}</button>` : ''}</span></div>`).join('');
    return `${head}${rows || `<div class="bk-empty">${esc(App.t(incoming ? 'ui_fleeca_inv_in_empty' : 'ui_fleeca_inv_out_empty'))}</div>`}
      ${incoming ? '' : `<button class="bk-btn bk-btn--line" data-inv="new" style="margin-top:14px">${ic('receipt')}${esc(App.t('ui_fleeca_inv_write'))}</button>`}`;
  }

  function lookupScore() {
    const iban = String(B.draft.to || '').trim();
    const paint = () => { const box = document.querySelector('.bk [data-score]'); if (box) { box.hidden = !B.score; box.innerHTML = scoreHtml(); } };
    if (!F().score || iban.length < 3) { B.score = null; paint(); return; }
    rpc('score', { token: B.token, iban }).then((res) => {
      if (String(B.draft.to || '').trim() !== iban) return;
      B.score = res.ok ? res.data : { missing: true };
      paint();
    });
  }

  function nearbySheet() {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(App.t('ui_common_cancel'))}</button><b>${esc(App.t('ui_fleeca_nearby'))}</b><span></span></div>
      <div class="sh-pad"><div data-list><p class="sh-text">${esc(App.t('ui_fleeca_searching'))}</p></div></div>`,
    (box, close) => {
      const out = box.querySelector('[data-list]');
      App.post('nearby').then((ids) => rpc('nearby', { token: B.token, ids: Array.isArray(ids) ? ids : [] })).then((res) => {
        const list = res && res.ok && Array.isArray(res.data) ? res.data : [];
        out.innerHTML = list.length ? list.map((p, i) => `<button class="bk-person" data-i="${i}"><span class="bk-row__ic">${ic('person')}</span><b>${esc(p.name)}</b><span class="bk-sub">${esc(App.t('ui_fleeca_distance', { distance: App.num(p.distance) }))}</span></button>`).join('') : `<p class="sh-text">${esc(App.t('ui_fleeca_nearby_empty'))}</p>`;
        out.addEventListener('click', (e) => {
          const b = e.target.closest('[data-i]');
          if (!b) return;
          B.draft.to = list[Number(b.dataset.i)].iban;
          close();
          render();
          lookupScore();
        });
      });
    });
  }

  function orderSheet(acc) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(App.t('ui_common_cancel'))}</button><b>${esc(App.t('ui_fleeca_order_new'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(App.t('ui_fleeca_from_account_name', { name: acc.label }))}</p>
      <input class="sh-in sh-in--box" placeholder="${esc(App.t('ui_fleeca_recipient_iban'))}" maxlength="24" data-f="to">
      <input class="sh-in sh-in--box" placeholder="${esc(App.t('ui_fleeca_amount'))}" inputmode="numeric" maxlength="10" style="margin-top:10px" data-f="amount">
      <input class="sh-in sh-in--box" placeholder="${esc(App.t('ui_fleeca_order_label_placeholder'))}" maxlength="100" style="margin-top:10px" data-f="label">
      <select class="sh-in sh-in--box" style="margin-top:10px" data-f="days"><option value="1">${esc(App.t('ui_fleeca_daily'))}</option><option value="7">${esc(everyDays(7))}</option><option value="14">${esc(everyDays(14))}</option><option value="30" selected>${esc(everyDays(30))}</option></select>
      <p class="bk-err" data-err></p><button class="bk-btn bk-btn--block" data-ok>${esc(App.t('ui_fleeca_create'))}</button></div>`,
    (box, close) => {
      box.querySelector('[data-ok]').addEventListener('click', () => {
        const v = (f) => box.querySelector(`[data-f="${f}"]`).value.trim();
        const amount = parseInt(v('amount'), 10);
        if (!v('to') || !(amount > 0)) { box.querySelector('[data-err]').textContent = App.t('ui_fleeca_err_recipient_amount'); return; }
        close();
        act('createOrder', { from: acc.iban, to: v('to'), amount, label: v('label') || undefined, days: parseInt(v('days'), 10) }, () => toast(App.t('ui_fleeca_toast_order_created')));
      });
    });
  }

  function mainView() {
    const D = B.data;
    const acc = D.accounts.find((a) => same(a.iban, B.iban)) || D.accounts[0];
    if (!acc) return h(`<div class="bk"><div class="bk-state">${esc(App.t('ui_fleeca_no_account'))}</div></div>`);
    const now = new Date();
    let sumIn = 0, sumOut = 0;
    D.transactions.forEach((t) => {
      const d = toDate(t.time);
      if (!d || d.getMonth() !== now.getMonth() || d.getFullYear() !== now.getFullYear()) return;
      if (same(t.to, acc.iban)) sumIn += Number(t.amount) || 0;
      if (same(t.from, acc.iban)) sumOut += Number(t.amount) || 0;
    });
    const known = dueFor(acc.iban);
    const open = known != null ? known : B.invData ? B.invData.received.filter((v) => isOpen(v.status) && same(v.to, acc.iban)).length : D.invoices.filter((v) => v.status === 'pending' && same(v.to, acc.iban)).length;
    const tabs = (F().transactions ? [['tx', App.t('ui_fleeca_tab_tx')]] : []).concat([['send', App.t('ui_fleeca_transfer')]], F().orders ? [['orders', App.t('ui_fleeca_tab_orders')]] : [], invTabs().length ? [['inv', App.t('ui_fleeca_tab_invoices'), open]] : []);
    if (!tabs.some((t) => t[0] === B.tab)) B.tab = tabs[0][0];
    const due = B.due && B.due.count ? B.due : null;
    const ctx = B.invIban || acc.iban;
    const showDue = due && !(B.tab === 'inv' && B.inv === 'in' && dueFor(ctx) === due.count);
    const lateText = due && due.overdue ? App.t(due.overdue === due.count ? (due.count === 1 ? 'ui_fleeca_due_late_it' : 'ui_fleeca_due_late_all') : (due.overdue === 1 ? 'ui_fleeca_due_late_some_one' : 'ui_fleeca_due_late_some_other'), { n: due.overdue }) : '';
    const dueBar = showDue ? `<button class="bk-due${due.overdue ? ' is-late' : ''}" data-act="due"><span class="bk-due__ic">${ic('receipt')}</span><span class="bk-due__main"><b>${esc(App.t(due.count === 1 ? 'ui_fleeca_due_title_one' : 'ui_fleeca_due_title_other', { n: due.count }))}</b><span class="bk-sub">${esc((due.total != null ? App.t('ui_fleeca_due_total', { amount: money(due.total) }) : App.t('ui_fleeca_due_unpaid')) + lateText)}.</span></span><span class="bk-due__go">${esc(App.t('ui_fleeca_view'))}</span></button>` : '';
    const body = { tx: tabTx, send: tabSend, orders: tabOrders, inv: tabInvoices }[B.tab] || tabSend;
    const first = String(D.name || '').split(' ')[0];

    const el = h(`<div class="bk">
      <header class="bk-top">${LOGO}<div style="flex:1"></div><span class="bk-hello">${esc(first ? App.t('ui_fleeca_hello_name', { name: first }) : App.t('ui_fleeca_hello'))}</span>${F().pin ? `<button class="bk-ghost" data-act="pin" title="${esc(App.t('ui_fleeca_change_pin'))}">${ic('key')}<span>${esc(App.t('ui_fleeca_change_pin'))}</span></button>` : ''}<button class="bk-ghost" data-act="logout" title="${esc(App.t('ui_fleeca_logout'))}">${ic('logout')}<span>${esc(App.t('ui_fleeca_logout'))}</span></button></header>
      <div class="bk-hero"><div class="bk-accs">${D.accounts.map((a) => `<button class="bk-acc ${same(a.iban, acc.iban) ? 'is-on' : ''}" data-acc="${esc(a.iban)}"><span class="bk-acc__ic">${ic(TYPE_ICON[a.type] || 'bank')}</span><span class="bk-acc__name">${esc(a.label || App.t('ui_fleeca_account'))}</span><span class="bk-acc__iban">${esc(a.number || '')}</span><span class="bk-acc__bal">${money(a.balance)}</span>${dueFor(a.iban) ? `<i class="bk-acc__due" title="${esc(App.t('ui_fleeca_open_invoices'))}">${dueFor(a.iban) > 99 ? '99+' : dueFor(a.iban)}</i>` : ''}</button>`).join('')}</div></div>
      <div class="bk-body">
        <div class="bk-sum bk-card"><div><div class="bk-sub">${esc(App.t('ui_fleeca_balance', { name: acc.label || '' }))}</div><div class="bk-big">${money(acc.balance)}</div></div>
          <div class="bk-kpi"><span class="bk-sub">${esc(App.t('ui_fleeca_in_month'))}</span><b class="bk-pos">+ ${money(sumIn)}</b></div><div class="bk-kpi"><span class="bk-sub">${esc(App.t('ui_fleeca_out_month'))}</span><b class="bk-neg">− ${money(sumOut)}</b></div></div>
        ${dueBar}
        <div class="bk-tabs">${tabs.map((t) => `<button class="${B.tab === t[0] ? 'is-on' : ''}" data-tab="${t[0]}">${esc(t[1])}${t[2] ? `<i>${t[2]}</i>` : ''}</button>`).join('')}</div>
        <div class="bk-card bk-panel">${body(acc)}</div>
      </div>
    </div>`);

    el.addEventListener('input', (e) => {
      const field = e.target.closest('[data-d]');
      if (field) { B.draft[field.dataset.d] = field.value; return; }
      if (e.target.matches('[data-allq]')) { B.allQ = e.target.value; const box = el.querySelector('[data-alllist]'); if (box) box.innerHTML = allRows(); }
    });
    el.addEventListener('change', (e) => {
      if (e.target.matches('[data-d="to"]')) lookupScore();
      else if (e.target.matches('[data-days]')) { B.invDays = Number(e.target.value) || 30; loadInvoices(true); }
    });
    el.addEventListener('click', (e) => {
      const a = e.target.closest('[data-acc]');
      if (a) { B.iban = a.dataset.acc; B.invIban = null; render(); return; }
      const ia = e.target.closest('[data-invacc]');
      if (ia) { B.invIban = ia.dataset.invacc || null; render(); return; }
      const t = e.target.closest('[data-tab]');
      if (t) { B.tab = t.dataset.tab; render(); return; }
      const seg = e.target.closest('[data-inv]');
      if (seg) { B.inv = seg.dataset.inv; render(); return; }
      const x = e.target.closest('[data-act]');
      if (!x) return;
      const id = Number(x.dataset.id);
      switch (x.dataset.act) {
        case 'logout':
          rpc('logout', { token: B.token });
          reset();
          render();
          break;
        case 'pin': changePinSheet(); break;
        case 'due': openDue(); break;
        case 'send': {
          const v = (f) => el.querySelector(`[data-f="${f}"]`).value.trim();
          const amount = parseInt(v('amount'), 10), to = v('to'), reason = v('reason');
          if (!to || !(amount > 0)) { toast(App.t('ui_fleeca_err_recipient_amount')); return; }
          x.disabled = true;
          recipient(to).then((name) => {
            x.disabled = false;
            if (!x.isConnected) return;
            confirmSheet(App.t('ui_fleeca_confirm_transfer_title'), App.t('ui_fleeca_confirm_transfer_text', { amount: esc(money(amount)), from: esc(acc.label), to: name }), App.t('ui_fleeca_transfer_now'),
              () => act('transfer', { from: acc.iban, to, amount, reason: reason || undefined }, () => { B.tab = 'tx'; toast(App.t('ui_fleeca_toast_transfer_done')); }));
          });
          break;
        }
        case 'pay': {
          const inv = ((B.invData && B.invData.received) || D.invoices).find((v) => Number(v.id) === id);
          if (!inv) return;
          confirmSheet(App.t('ui_fleeca_pay_title'), App.t('ui_fleeca_pay_text', { amount: esc(money(inv.amount)), name: `<b>${esc(inv.fromName || inv.from)}</b>`, account: esc(B.invData ? invAccount(inv.to) : accountName(inv.to)) }), App.t('ui_fleeca_pay'),
            () => act('payInvoice', { id }, () => toast(App.t('ui_fleeca_toast_paid'))));
          break;
        }
        case 'decline':
          confirmSheet(App.t('ui_fleeca_decline_title'), esc(App.t('ui_fleeca_decline_text')), App.t('ui_fleeca_decline'), () => act('declineInvoice', { id }, () => toast(App.t('ui_fleeca_toast_declined'))));
          break;
        case 'toggle': act('toggleOrder', { id }); break;
        case 'delorder':
          confirmSheet(App.t('ui_fleeca_order_delete_title'), esc(App.t('ui_fleeca_order_delete_text')), App.t('ui_fleeca_delete'), () => act('deleteOrder', { id }, () => toast(App.t('ui_fleeca_toast_order_deleted'))));
          break;
        case 'neworder': orderSheet(acc); break;
        case 'recall':
          confirmSheet(App.t('ui_fleeca_recall_title'), esc(App.t('ui_fleeca_recall_text')), App.t('ui_fleeca_recall'), () => act('recallInvoice', { id }, () => toast(App.t('ui_fleeca_toast_recalled'))));
          break;
        case 'nearby': nearbySheet(); break;
        case 'sendinvoice': {
          const d = B.draft, amount = parseInt(d.amount, 10), to = String(d.to || '').trim();
          if (!d.from) { toast(App.t('ui_fleeca_err_pick_account')); return; }
          if (!to) { toast(App.t('ui_fleeca_err_recipient')); return; }
          if (!(amount > 0)) { toast(App.t('ui_fleeca_err_amount')); return; }
          if (!d.due) { toast(App.t('ui_fleeca_err_due')); return; }
          act('sendInvoice', { from: d.from, to, amount, reason: String(d.reason || '').trim() || undefined, due: d.due }, () => {
            B.draft = { from: d.from, fromFor: d.from };
            B.score = null;
            B.inv = 'out';
            if (B.data && B.data.accounts.some((a) => same(a.iban, d.from))) { B.iban = d.from; B.invIban = null; } else B.invIban = d.from;
            toast(App.t('ui_fleeca_toast_inv_sent'));
          });
          break;
        }
        default: break;
      }
    });
    return el;
  }

  function view() {
    if (!B.token && B.booting) return h(`<div class="bk"><header class="bk-top">${LOGO}</header><div class="bk-state">${esc(App.t('ui_fleeca_accounts_loading'))}</div></div>`);
    if (!B.token) return loginView();
    if (!B.data) {
      if (!B.loading && !B.failed) refresh();
      const el = h(`<div class="bk"><header class="bk-top">${LOGO}</header><div class="bk-state">${B.failed ? `<div style="text-align:center">${esc(App.t('ui_fleeca_unreachable'))}<br><button class="bk-btn" style="margin-top:14px" data-act="retry">${esc(App.t('ui_common_retry'))}</button></div>` : esc(App.t('ui_fleeca_accounts_loading'))}</div></div>`);
      el.addEventListener('click', (e) => { if (e.target.closest('[data-act="retry"]')) { B.failed = false; refresh(); render(); } });
      return el;
    }
    if (Date.now() - (B.at || 0) > 15000 && !B.loading) refresh();
    return mainView();
  }

  const boot = () => rpc('session').then((res) => {
    B.booting = false;
    if (res && res.ok && res.token) { loggedIn(res.token); return; }
    checkDue();
    render();
  });

  const ping = () => {
    checkDue();
    if (!B.token) return;
    if (B.invData) loadInvoices(true);
    if (!typing() && !sheetOpen()) refresh();
  };

  App.on((data, app) => { if ((app === APP || app === 'bank') && data && data.refresh) ping(); });
  window.addEventListener('message', (e) => {
    if (!e.data || e.data.tablet !== 'shown') return;
    B.failed = false;
    if (B.token) refresh(); else if (!typing() && !sheetOpen()) boot();
  });
  setInterval(() => { if (visible() && Date.now() - B.dueAt > 9000) checkDue(); }, 10000);

  document.body.classList.toggle('theme-dark', App.theme === 'dark');
  App.tone(true, '#0f5c30');
  App.ready.then(() => { render(); boot(); });
})();
