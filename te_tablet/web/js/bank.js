(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'bank';
  const LOGO = '<span class="bk-logo"><span class="bk-logo__mark"></span>FLEECA</span>';
  const REASON_CODES = ['wrong', 'noaccount', 'locked', 'format', 'busy', 'error', 'unsupported'];
  const reasonText = (r) => T.t('ui_bank_reason_' + (REASON_CODES.includes(r) ? r : 'error'));
  const TX_TYPES = ['transfer', 'deposit', 'withdraw', 'invoice', 'salary', 'standing_order'];
  const txLabel = (type) => (TX_TYPES.includes(type) ? T.t('ui_bank_tx_' + type) : null);
  const TYPE_ICON = { personal: 'person', job: 'case', shared: 'people' };
  // what the banking script behind te_bridge can do (getBankingFeatures); unknown = only what always works
  let FEATURES = null;
  const F = () => FEATURES || {};
  const INV = () => F().invoices || {};
  const invTabs = () => (INV().list ? [['in', T.t('ui_bank_inv_received')]] : []).concat(INV().create ? [['new', T.t('ui_bank_inv_create')]] : []);

  const B = { owner: null, token: null, data: null, loading: false, iban: null, invIban: null, tab: 'tx', inv: 'in', busy: false, invData: null, invAt: 0, invLoading: false, invDays: 30, all: null, allQ: '', draft: {}, score: null };

  const key = (name) => `te_tablet:${st.me.key || 'x'}:bank:${name}`;
  const load = (name) => { try { return global.localStorage.getItem(key(name)); } catch (e) { return null; } };
  const store = (name, value) => { try { if (value == null) global.localStorage.removeItem(key(name)); else global.localStorage.setItem(key(name), value); } catch (e) { B.volatile = true; } };

  const money = T.money;
  const toDate = (v) => {
    if (v == null) return null;
    const d = typeof v === 'number' ? new Date(v) : new Date(String(v).replace(' ', 'T'));
    return isNaN(d.getTime()) ? null : d;
  };
  const dateTime = (v) => { const d = toDate(v); return d ? T.date(d, { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : ''; };
  const dateOnly = (v) => { const d = toDate(v); return (d && T.date(d, { day: '2-digit', month: '2-digit', year: 'numeric' })) || '—'; };
  const same = (a, b) => String(a || '').toUpperCase() === String(b || '').toUpperCase();
  const active = () => st.open && st.app === APP;
  const rerender = () => { if (active()) T.render(); };
  const sheet = (html, onMount) => T.modal(html, onMount, 'bk-sheet');

  const reset = () => { B.token = null; B.data = null; B.loading = false; B.failed = false; B.at = 0; B.iban = null; B.invIban = null; B.tab = 'tx'; B.inv = 'in'; B.invData = null; B.invAt = 0; B.invLoading = false; B.all = null; B.allQ = ''; B.draft = {}; B.score = null; };
  const sync = () => {
    if (B.owner === st.me.key) return;
    reset();
    B.owner = st.me.key;
    B.token = load('token');
    B.due = null;
    B.dueAt = 0;
  };

  const dueFor = (iban) => {
    const by = B.due && B.due.byIban;
    if (!by) return null;
    const k = Object.keys(by).find((x) => same(x, iban));
    return k ? Number(by[k]) || 0 : 0;
  };

  const checkDue = () => {
    if (!T.appById(APP)) return;
    sync();
    const owner = st.me.key;
    B.dueAt = Date.now();
    T.rpc(APP, 'open', B.token ? { token: B.token } : {}).then((res) => {
      if (!res.ok || owner !== st.me.key || !res.data) return;
      const before = B.due, next = res.data;
      if (next.features) FEATURES = next.features;
      B.due = next;
      T.badge(APP, next.count);
      if (before && next.count > before.count && st.app !== APP) {
        const n = next.count - before.count;
        T.toast('Fleeca', T.t(n === 1 ? 'ui_bank_toast_new_invoice_one' : 'ui_bank_toast_new_invoice_other', { n }), 'receipt', openDue);
      }
      if (active() && JSON.stringify(before) !== JSON.stringify(next) && !typing() && !document.querySelector('#screen > .bk-sheet')) T.render();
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
    if (st.app !== APP) T.go(APP); else T.render();
  };

  const refresh = () => {
    if (!B.token || B.loading) return;
    B.loading = true;
    T.rpc(APP, 'data', { token: B.token }).then((res) => {
      B.loading = false;
      if (res.ok) {
        B.data = res.data;
        if (res.data.features) FEATURES = res.data.features;
        B.at = Date.now();
        if (!B.data.accounts.some((a) => same(a.iban, B.iban))) B.iban = B.data.accounts.length ? B.data.accounts[0].iban : null;
      } else if (res.reason === 'session') {
        store('token', null);
        reset();
        B.owner = st.me.key;
      } else {
        B.failed = true;
      }
      rerender();
    });
  };

  const act = (name, args, done) => {
    if (B.busy) return;
    B.busy = true;
    T.rpc(APP, 'action', { token: B.token, name, args }).then((res) => {
      B.busy = false;
      if (res.reason === 'session') { store('token', null); reset(); B.owner = st.me.key; rerender(); return; }
      if (res.ok) { if (done) done(); refresh(); if (B.invData) loadInvoices(true); if (B.all) loadAll(); checkDue(); }
      else T.toast('Fleeca', res.message || reasonText(res.reason), 'bank');
    });
  };

  const typing = () => { const f = document.activeElement; return !!(f && f.matches && f.matches('.bk input, .bk select, .bk textarea')); };
  const loadInvoices = (force) => {
    if (!B.token || B.invLoading || (!force && B.invData && Date.now() - B.invAt < 15000)) return;
    B.invLoading = true;
    T.rpc(APP, 'invoices', { token: B.token, days: B.invDays }).then((res) => {
      B.invLoading = false;
      B.invAt = Date.now();
      if (res.ok) { B.invData = res.data; if (!res.data.all && B.inv === 'all') B.inv = 'in'; }
      else if (!B.invData) B.invData = { accounts: [], received: [], sent: [], all: false };
      if (active() && B.tab === 'inv' && !typing() && !document.querySelector('#screen > .bk-sheet')) T.render();
    });
  };
  const loadAll = () => T.rpc(APP, 'invoicesAll', { token: B.token }).then((res) => {
    B.all = res.ok ? res.data : [];
    if (active() && B.tab === 'inv' && B.inv === 'all' && !typing()) T.render();
  });

  const loggedIn = (token, iban) => {
    B.token = token;
    store('token', token);
    if (iban) store('iban', iban);
    B.data = null;
    B.failed = false;
    refresh();
    checkDue();
    rerender();
  };

  function newPinSheet(pin) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_bank_newpin_title'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_bank_newpin_text'))}</p>
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(T.t('ui_bank_pin_new'))}" data-f="a">
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(T.t('ui_bank_pin_repeat'))}" style="margin-top:10px" data-f="b">
      <p class="bk-err" data-err></p>
      <button class="bk-btn bk-btn--block" data-ok>${esc(T.t('ui_bank_save'))}</button></div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]');
      root.querySelector('[data-ok]').addEventListener('click', () => {
        const a = root.querySelector('[data-f="a"]').value, b = root.querySelector('[data-f="b"]').value;
        if (!/^\d{4}$/.test(a) || a === '1234') { err.textContent = reasonText('format'); return; }
        if (a !== b) { err.textContent = T.t('ui_bank_err_pin_mismatch'); return; }
        T.rpc(APP, 'setPin', { pin, newPin: a }).then((res) => {
          if (!res.ok) { err.textContent = reasonText(res.reason); return; }
          close();
          loggedIn(res.token, res.iban);
          T.toast('Fleeca', T.t('ui_bank_toast_pin_saved'), 'key');
        });
      });
    });
  }

  const dueLogin = (n) => {
    const one = Number(n) === 1;
    const what = `<b>${esc(T.t(one ? 'ui_bank_login_due_what_one' : 'ui_bank_login_due_what_other', { n: Number(n) || 0 }))}</b>`;
    return T.t(one ? 'ui_bank_login_due_one' : 'ui_bank_login_due_other', { what });
  };

  function loginView() {
    const usePin = !FEATURES || FEATURES.pin;
    const el = T.h(`<div class="bk bk--login"><div class="bk-login">
      ${LOGO}<div class="bk-login__title">${esc(T.t('ui_bank_login_title'))}</div>
      ${B.due && B.due.count ? `<div class="bk-due bk-due--login">${ic('receipt')}<span>${dueLogin(B.due.count)}</span></div>` : ''}
      ${usePin ? `<label class="bk-field"><span>${esc(T.t('ui_bank_pin'))}</span><input data-f="pin" type="password" inputmode="numeric" maxlength="4" placeholder="••••" autocomplete="off"></label>` : ''}
      <p class="bk-err" data-err></p>
      <button class="bk-btn bk-btn--block" data-act="login">${esc(T.t('ui_bank_login'))}</button>
      <p class="bk-fine">${esc(T.t(usePin ? 'ui_bank_login_fine_pin' : 'ui_bank_login_fine'))}</p>
    </div></div>`);
    const err = el.querySelector('[data-err]');
    const submit = () => {
      const field = el.querySelector('[data-f="pin"]');
      const pin = field ? field.value : '';
      if (usePin && !/^\d{4}$/.test(pin)) { err.textContent = T.t('ui_bank_err_pin_enter'); return; }
      if (B.busy) return;
      B.busy = true;
      err.textContent = '';
      T.rpc(APP, 'login', { pin }).then((res) => {
        B.busy = false;
        if (res.ok) { loggedIn(res.token, res.iban); return; }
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
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_bank_pin_change'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_bank_pin_change_text'))}${fee ? ' ' + esc(T.t('ui_bank_pin_change_fee', { amount: money(fee) })) : ''}</p>
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(T.t('ui_bank_pin_current'))}" data-f="old">
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(T.t('ui_bank_pin_new'))}" style="margin-top:10px" data-f="a">
      <input class="sh-in sh-in--box sh-in--pin" type="password" inputmode="numeric" maxlength="4" placeholder="${esc(T.t('ui_bank_pin_new_repeat'))}" style="margin-top:10px" data-f="b">
      <p class="bk-err" data-err></p>
      <button class="bk-btn bk-btn--block" data-ok>${esc(T.t('ui_bank_pin_change'))}</button></div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]');
      root.querySelector('[data-ok]').addEventListener('click', () => {
        const old = root.querySelector('[data-f="old"]').value, a = root.querySelector('[data-f="a"]').value, b = root.querySelector('[data-f="b"]').value;
        if (!/^\d{4}$/.test(old)) { err.textContent = T.t('ui_bank_err_pin_current'); return; }
        if (!/^\d{4}$/.test(a) || a === '1234') { err.textContent = reasonText('format'); return; }
        if (a !== b) { err.textContent = T.t('ui_bank_err_pin_mismatch'); return; }
        T.rpc(APP, 'changePin', { token: B.token, pin: old, newPin: a }).then((res) => {
          if (!res.ok) { err.textContent = res.reason === 'wrong' ? T.t('ui_bank_err_pin_current_wrong') : (res.message || reasonText(res.reason)); return; }
          B.token = res.token;
          store('token', res.token);
          close();
          refresh();
          T.toast('Fleeca', T.t('ui_bank_toast_pin_changed'), 'key');
        });
      });
    });
  }

  // Name of the recipient for the confirmation, only for somebody standing next to the player: the same people "Nearby"
  // names. Any other number stays a number, so nobody can look up names by trying ids.
  function recipient(to) {
    const id = (/^#\s*(\d+)$/.exec(to) || [])[1];
    return T.post('nearby').then((ids) => T.rpc(APP, 'nearby', { token: B.token, ids: Array.isArray(ids) ? ids : [] })).then((res) => {
      const list = res && res.ok && Array.isArray(res.data) ? res.data : [];
      const hit = list.find((p) => (id ? Number(p.id) === Number(id) : same(p.iban, to.replace(/\s/g, ''))));
      return hit ? `<b>${esc(hit.name)}</b> (${esc(to)})` : `<b>${esc(to)}</b>`;
    }).catch(() => `<b>${esc(to)}</b>`);
  }

  function confirmSheet(title, text, label, onOk) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(title)}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${text}</p><button class="bk-btn bk-btn--block" data-ok>${esc(label)}</button></div>`,
    (root, close) => { root.querySelector('[data-ok]').addEventListener('click', () => { close(); onOk(); }); });
  }

  const accountName = (iban) => { const a = B.data.accounts.find((x) => same(x.iban, iban)); return a ? a.label : iban; };

  function tabTx(acc) {
    const list = B.data.transactions.filter((t) => same(t.from, acc.iban) || same(t.to, acc.iban)).slice(0, 60);
    if (!list.length) return `<div class="bk-empty">${esc(T.t('ui_bank_tx_empty'))}</div>`;
    return list.map((t) => {
      const out = same(t.from, acc.iban);
      const other = out ? t.to : t.from;
      return `<div class="bk-row"><span class="bk-row__ic">${ic(out ? 'transfer' : 'receipt')}</span><div class="bk-row__main"><b>${esc(t.reason || txLabel(t.type) || T.t('ui_bank_tx_booking'))}</b><span class="bk-sub">${esc(dateTime(t.time))}${other ? ' · ' + esc(other) : ''}</span></div><span class="${out ? 'bk-neg' : 'bk-pos'}">${out ? '−' : '+'} ${esc(money(t.amount))}</span></div>`;
    }).join('');
  }

  function tabSend(acc) {
    return `<div class="bk-form">
      <label class="bk-field bk-field--full"><span>${esc(T.t(F().accountNumber ? 'ui_bank_send_to_account' : 'ui_bank_send_to_id'))}</span><input data-f="to" maxlength="64" autocomplete="off"></label>
      <label class="bk-field"><span>${esc(T.t('ui_bank_amount_usd'))}</span><input data-f="amount" inputmode="numeric" maxlength="10" autocomplete="off"></label>
      <label class="bk-field"><span>${esc(T.t('ui_bank_from_account'))}</span><input value="${esc(acc.label)}" disabled></label>
      <label class="bk-field bk-field--full"><span>${esc(T.t('ui_bank_send_reason'))}</span><input data-f="reason" maxlength="100" autocomplete="off"></label>
      <div class="bk-field--full"><button class="bk-btn" data-act="send">${ic('transfer')}${esc(T.t('ui_bank_send'))}</button></div></div>`;
  }

  function tabOrders(acc) {
    const list = B.data.orders.filter((o) => same(o.from, acc.iban) || same(o.to, acc.iban));
    const rows = list.map((o) => {
      const out = same(o.from, acc.iban);
      return `<div class="bk-row"><span class="bk-row__ic">${ic('repeat')}</span><div class="bk-row__main"><b>${esc(o.label || T.t('ui_bank_tx_standing_order'))}</b><span class="bk-sub">${esc(T.t(out ? 'ui_bank_to' : 'ui_bank_from', { who: out ? o.to : o.from }))} · ${esc(T.t('ui_bank_order_every', { n: Number(o.days) || 30 }))} · ${esc(T.t('ui_bank_order_next', { date: dateOnly(o.next) }))}</span></div>
        <span class="bk-chip ${o.active ? 'bk-chip--open' : 'bk-chip--off'}">${esc(T.t(o.active ? 'ui_bank_order_active' : 'ui_bank_order_paused'))}</span><span class="bk-amt ${out ? 'bk-neg' : 'bk-pos'}">${out ? '−' : '+'} ${esc(money(o.amount))}</span>
        ${out ? `<span class="bk-row__acts"><button class="bk-btn bk-btn--sm bk-btn--grey" data-act="toggle" data-id="${Number(o.id)}">${esc(T.t(o.active ? 'ui_bank_order_pause' : 'ui_bank_order_resume'))}</button><button class="bk-btn bk-btn--sm bk-btn--grey" data-act="delorder" data-id="${Number(o.id)}">${esc(T.t('ui_bank_delete'))}</button></span>` : ''}</div>`;
    }).join('');
    return `${rows || `<div class="bk-empty">${esc(T.t('ui_bank_orders_empty'))}</div>`}
      <button class="bk-btn bk-btn--line" data-act="neworder" style="margin-top:14px">${ic('plus')}${esc(T.t('ui_bank_order_new'))}</button>`;
  }

  const STATUS = { pending: 'bk-chip--open', overdue: 'bk-chip--bad', paid: '', declined: 'bk-chip--bad', recalled: 'bk-chip--off' };
  const statusChip = (s) => { const known = Object.prototype.hasOwnProperty.call(STATUS, s); const c = known ? [T.t('ui_bank_status_' + s), STATUS[s]] : [s || '—', 'bk-chip--off']; return `<span class="bk-chip ${c[1]}">${esc(c[0])}</span>`; };
  const isOpen = (s) => s === 'pending' || s === 'overdue';
  const inOneWeek = () => new Date(Date.now() + 7 * 864e5).toISOString().slice(0, 10);
  const invAccount = (iban) => { const a = B.invData && B.invData.accounts.find((x) => same(x.iban, iban)); return a ? a.label : iban; };
  const dueTime = (v) => { const d = toDate(v.due); return d ? d.getTime() : 0; };
  const late = (v) => v.status === 'pending' && dueTime(v) > 0 && dueTime(v) < Date.now();
  const scoreText = (n) => T.t(n >= 700 ? 'ui_bank_score_good' : n >= 500 ? 'ui_bank_score_mid' : 'ui_bank_score_bad');
  const scoreHtml = () => {
    const sc = B.score;
    if (!sc) return '';
    if (sc.missing) return `<span class="bk-sub">${esc(T.t('ui_bank_score_missing'))}</span>`;
    return `<div><span class="bk-sub">${esc(T.t('ui_bank_account'))}</span><b>${esc(sc.label || sc.iban)}</b></div><div><span class="bk-sub">${esc(T.t('ui_bank_score'))}</span><b>${Number(sc.score) || 0} <i>/ 1000</i></b></div><div><span class="bk-sub">${esc(T.t('ui_bank_grade'))}</span><span class="bk-chip ${sc.score >= 700 ? 'bk-chip--good' : sc.score >= 500 ? 'bk-chip--open' : 'bk-chip--bad'}">${esc(sc.grade)}</span></div><p>${esc(scoreText(Number(sc.score) || 0))}</p>`;
  };
  const allRows = () => {
    const q = B.allQ.trim().toLowerCase();
    const list = (B.all || []).filter((v) => !q || [v.toName, v.fromName, v.to, v.from, v.reason].some((x) => x && String(x).toLowerCase().includes(q)));
    if (!B.all) return `<div class="bk-empty">${esc(T.t('ui_bank_loading'))}</div>`;
    if (!list.length) return `<div class="bk-empty">${esc(T.t(q ? 'ui_bank_no_results' : 'ui_bank_all_empty'))}</div>`;
    return `<div class="bk-table"><div class="bk-tr bk-tr--head"><span>${esc(T.t('ui_bank_invoice'))}</span><span>${esc(T.t('ui_bank_debtor'))}</span><span>${esc(T.t('ui_bank_issuer'))}</span><span>${esc(T.t('ui_bank_score'))}</span><span>${esc(T.t('ui_bank_state'))}</span><span>${esc(T.t('ui_bank_amount_usd'))}</span></div>
      ${list.map((v) => `<div class="bk-tr"><span><b>${esc(v.reason || T.t('ui_bank_invoice'))}</b><small>${esc(T.t('ui_bank_inv_due_created', { due: dateOnly(v.due), created: dateOnly(v.created) }))}</small></span>
        <span><b>${esc(v.toName || v.to)}</b><small>${esc(v.to)}</small></span><span><b>${esc(v.fromName || v.from)}</b><small>${esc(v.from)}</small></span>
        <span><span class="bk-chip ${['A+', 'A', 'B'].includes(v.grade) ? 'bk-chip--good' : ['C', 'D'].includes(v.grade) ? 'bk-chip--open' : 'bk-chip--bad'}">${esc(v.grade)}</span><small>${Number(v.score) || 0} / 1000</small></span>
        <span>${statusChip(v.status)}${isOpen(v.status) ? `<small>${esc(T.t(Number(v.days) === 1 ? 'ui_bank_days_open_one' : 'ui_bank_days_open_other', { n: Number(v.days) || 0 }))}</small>` : ''}</span><span class="bk-tr__amt">${esc(money(v.amount))}</span></div>`).join('')}</div>`;
  };

  function tabInvoices(acc) {
    const D = B.invData;
    loadInvoices(false);
    if (!D) return `<div class="bk-empty">${esc(T.t('ui_bank_inv_loading'))}</div>`;
    const extra = D.accounts.filter((a) => !B.data.accounts.some((x) => same(x.iban, a.iban)));
    if (B.invIban && !extra.some((a) => same(a.iban, B.invIban))) B.invIban = null;
    const ctx = B.invIban || acc.iban;
    const open = D.received.filter((v) => isOpen(v.status) && same(v.to, ctx)).length;
    const tabs = invTabs().map((t) => (t[0] === 'in' ? ['in', T.t('ui_bank_inv_received'), open] : t)).concat(D.all ? [['all', T.t('ui_bank_inv_all')]] : []);
    if (!tabs.some((t) => t[0] === B.inv) && tabs.length) B.inv = tabs[0][0];
    const head = `${extra.length ? `<div class="bk-invaccs"><span class="bk-sub">${esc(T.t('ui_bank_inv_for'))}</span><div class="bk-seg"><button class="${B.invIban ? '' : 'is-on'}" data-invacc="">${esc(accountName(acc.iban))}</button>${extra.map((a) => `<button class="${same(a.iban, B.invIban) ? 'is-on' : ''}" data-invacc="${esc(a.iban)}">${esc(a.label)}</button>`).join('')}</div></div>` : ''}<div class="bk-invhead"><div class="bk-seg">${tabs.map((t) => `<button class="${B.inv === t[0] ? 'is-on' : ''}" data-inv="${t[0]}">${esc(t[1])}${t[2] ? `<i>${t[2]}</i>` : ''}</button>`).join('')}</div>
      ${B.inv === 'in' || B.inv === 'out' ? `<select class="bk-range" data-days>${[7, 14, 30].map((n) => `<option value="${n}" ${B.invDays === n ? 'selected' : ''}>${esc(T.t('ui_bank_last_days', { n }))}</option>`).join('')}</select>` : ''}</div>`;

    if (B.inv === 'all' && D.all) {
      if (!B.all) loadAll();
      return `${head}<label class="bk-search">${ic('search')}<input placeholder="${esc(T.t('ui_bank_all_search'))}" maxlength="60" value="${esc(B.allQ)}" data-allq></label><div data-alllist>${allRows()}</div>`;
    }

    if (B.inv === 'new') {
      const d = B.draft;
      if (d.fromFor !== ctx || !d.from || !D.accounts.some((a) => same(a.iban, d.from))) d.from = (D.accounts.find((a) => same(a.iban, ctx)) || D.accounts[0] || {}).iban || '';
      d.fromFor = ctx;
      if (!d.due) d.due = inOneWeek();
      if (!D.accounts.length) return `${head}<div class="bk-empty">${esc(T.t('ui_bank_inv_no_account'))}</div>`;
      return `${head}<div class="bk-form bk-form--wide">
        <label class="bk-field"><span>${esc(T.t('ui_bank_from_account'))}</span><select data-d="from">${D.accounts.map((a) => `<option value="${esc(a.iban)}" ${same(a.iban, d.from) ? 'selected' : ''}>${esc(a.label)} (${esc(a.iban)})</option>`).join('')}</select></label>
        <label class="bk-field"><span>${esc(T.t('ui_bank_inv_due_on'))}</span><input type="date" data-d="due" value="${esc(d.due)}"></label>
        <div class="bk-field bk-field--full"><span>${esc(T.t(F().accountNumber ? 'ui_bank_inv_to_account' : 'ui_bank_inv_to_id'))}</span><div class="bk-inline"><input data-d="to" maxlength="64" autocomplete="off" placeholder="${esc(T.t('ui_bank_inv_to_ph'))}" value="${esc(d.to || '')}"><button class="bk-btn bk-btn--grey" data-act="nearby">${ic('people')}${esc(T.t('ui_bank_nearby'))}</button></div></div>
        <label class="bk-field"><span>${esc(T.t('ui_bank_amount_usd'))}</span><input data-d="amount" inputmode="numeric" maxlength="10" autocomplete="off" placeholder="0" value="${esc(d.amount || '')}"></label>
        <label class="bk-field"><span>${esc(T.t('ui_bank_inv_subject'))}</span><input data-d="reason" maxlength="100" autocomplete="off" placeholder="${esc(T.t('ui_bank_inv_subject_ph'))}" value="${esc(d.reason || '')}"></label>
        <div class="bk-score bk-field--full" data-score ${B.score ? '' : 'hidden'}>${scoreHtml()}</div>
        <div class="bk-field--full"><button class="bk-btn" data-act="sendinvoice">${ic('receipt')}${esc(T.t('ui_bank_inv_send'))}</button></div></div>`;
    }

    const incoming = B.inv !== 'out';
    const list = (incoming ? D.received : D.sent).filter((v) => same(incoming ? v.to : v.from, ctx)).sort((a, b) => {
      const o = isOpen(b.status) - isOpen(a.status);
      if (o) return o;
      return isOpen(a.status) ? dueTime(a) - dueTime(b) : dueTime(b) - dueTime(a);
    });
    const rows = list.map((v) => `<div class="bk-row${incoming && isOpen(v.status) ? ' is-due' : ''}"><span class="bk-row__ic">${ic('receipt')}</span><div class="bk-row__main"><b>${esc(incoming ? (v.fromName || v.from) : (v.toName || v.to))}</b><span class="bk-sub">${esc(v.reason || T.t('ui_bank_invoice'))} · ${esc(T.t('ui_bank_inv_due', { date: dateOnly(v.due) }))} · ${esc(T.t(incoming ? 'ui_bank_to' : 'ui_bank_from', { who: invAccount(incoming ? v.to : v.from) }))}</span></div>
      ${statusChip(late(v) ? 'overdue' : v.status)}<span class="bk-amt">${esc(money(v.amount))}</span>
      <span class="bk-row__acts">${incoming && v.status === 'pending' ? `<button class="bk-btn bk-btn--sm" data-act="pay" data-id="${Number(v.id)}">${esc(T.t('ui_bank_pay'))}</button>${v.noDecline ? '' : `<button class="bk-btn bk-btn--sm bk-btn--grey" data-act="decline" data-id="${Number(v.id)}">${esc(T.t('ui_bank_decline'))}</button>`}` : ''}${!incoming && v.canRecall ? `<button class="bk-btn bk-btn--sm bk-btn--grey bk-btn--auto" data-act="recall" data-id="${Number(v.id)}">${esc(T.t('ui_bank_recall'))}</button>` : ''}</span></div>`).join('');
    return `${head}${rows || `<div class="bk-empty">${esc(T.t(incoming ? 'ui_bank_inv_in_empty' : 'ui_bank_inv_out_empty'))}</div>`}
      ${incoming ? '' : `<button class="bk-btn bk-btn--line" data-inv="new" style="margin-top:14px">${ic('receipt')}${esc(T.t('ui_bank_inv_write'))}</button>`}`;
  }

  function nearbySheet(el) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_bank_nearby'))}</b><span></span></div>
      <div class="sh-pad"><div data-list><p class="sh-text">${esc(T.t('ui_bank_searching'))}</p></div></div>`,
    (root, close) => {
      const box = root.querySelector('[data-list]');
      T.post('nearby').then((ids) => T.rpc(APP, 'nearby', { token: B.token, ids: Array.isArray(ids) ? ids : [] })).then((res) => {
        const list = res && res.ok && Array.isArray(res.data) ? res.data : [];
        box.innerHTML = list.length ? list.map((p, i) => `<button class="bk-person" data-i="${i}"><span class="bk-row__ic">${ic('person')}</span><b>${esc(p.name)}</b><span class="bk-sub">${esc(T.t('ui_bank_distance', { m: T.num(p.distance) }))}</span></button>`).join('') : `<p class="sh-text">${esc(T.t('ui_bank_nearby_empty'))}</p>`;
        box.addEventListener('click', (e) => {
          const b = e.target.closest('[data-i]');
          if (!b) return;
          const p = list[Number(b.dataset.i)];
          B.draft.to = p.iban;
          close();
          T.render();
          lookupScore();
        });
      });
    });
  }

  function lookupScore() {
    const iban = String(B.draft.to || '').trim();
    const paint = () => { const box = document.querySelector('.bk [data-score]'); if (box) { box.hidden = !B.score; box.innerHTML = scoreHtml(); } };
    if (!F().score || iban.length < 3) { B.score = null; paint(); return; }
    T.rpc(APP, 'score', { token: B.token, iban }).then((res) => {
      if (String(B.draft.to || '').trim() !== iban) return;
      B.score = res.ok ? res.data : { missing: true };
      paint();
    });
  }

  function orderSheet(acc) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_bank_order_new'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_bank_order_sheet_from', { name: acc.label }))}</p>
      <input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_bank_order_to_ph'))}" maxlength="24" data-f="to">
      <input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_bank_amount_usd'))}" inputmode="numeric" maxlength="10" style="margin-top:10px" data-f="amount">
      <input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_bank_order_label_ph'))}" maxlength="100" style="margin-top:10px" data-f="label">
      <select class="sh-in sh-in--box" style="margin-top:10px" data-f="days"><option value="1">${esc(T.t('ui_bank_order_daily'))}</option>${[7, 14, 30].map((n) => `<option value="${n}"${n === 30 ? ' selected' : ''}>${esc(T.t('ui_bank_order_every', { n }))}</option>`).join('')}</select>
      <p class="bk-err" data-err></p><button class="bk-btn bk-btn--block" data-ok>${esc(T.t('ui_bank_create'))}</button></div>`,
    (root, close) => {
      root.querySelector('[data-ok]').addEventListener('click', () => {
        const v = (f) => root.querySelector(`[data-f="${f}"]`).value.trim();
        const amount = parseInt(v('amount'), 10);
        if (!v('to') || !(amount > 0)) { root.querySelector('[data-err]').textContent = T.t('ui_bank_err_to_amount'); return; }
        close();
        act('createOrder', { from: acc.iban, to: v('to'), amount, label: v('label') || undefined, days: parseInt(v('days'), 10) }, () => T.toast('Fleeca', T.t('ui_bank_toast_order_created'), 'repeat'));
      });
    });
  }

  function mainView() {
    const D = B.data;
    const acc = D.accounts.find((a) => same(a.iban, B.iban)) || D.accounts[0];
    if (!acc) return T.h(`<div class="bk"><div class="bk-state">${esc(T.t('ui_bank_no_account'))}</div></div>`);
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
    const tabs = (F().transactions ? [['tx', T.t('ui_bank_tab_tx')]] : []).concat([['send', T.t('ui_bank_send')]], F().orders ? [['orders', T.t('ui_bank_tab_orders')]] : [], invTabs().length ? [['inv', T.t('ui_bank_tab_invoices'), open]] : []);
    if (!tabs.some((t) => t[0] === B.tab)) B.tab = tabs[0][0];
    const due = B.due && B.due.count ? B.due : null;
    const ctx = B.invIban || acc.iban;
    const showDue = due && !(B.tab === 'inv' && B.inv === 'in' && dueFor(ctx) === due.count);
    const lateText = due && due.overdue ? ', ' + T.t(due.overdue === due.count ? (due.count === 1 ? 'ui_bank_due_late_single' : 'ui_bank_due_late_all') : due.overdue === 1 ? 'ui_bank_due_late_some_one' : 'ui_bank_due_late_some_other', { n: due.overdue }) : '';
    const dueBar = showDue ? `<button class="bk-due${due.overdue ? ' is-late' : ''}" data-act="due"><span class="bk-due__ic">${ic('receipt')}</span><span class="bk-due__main"><b>${esc(T.t(due.count === 1 ? 'ui_bank_due_title_one' : 'ui_bank_due_title_other', { n: due.count }))}</b><span class="bk-sub">${esc(due.total != null ? T.t('ui_bank_due_total', { amount: money(due.total) }) : T.t('ui_bank_due_unpaid'))}${esc(lateText)}.</span></span><span class="bk-due__go">${esc(T.t('ui_bank_view'))}</span></button>` : '';
    const body = { tx: tabTx, send: tabSend, orders: tabOrders, inv: tabInvoices }[B.tab] || tabSend;
    const first = String(D.name || '').split(' ')[0];

    const el = T.h(`<div class="bk">
      <header class="bk-top">${LOGO}<div style="flex:1"></div><span class="bk-hello">${esc(first ? T.t('ui_bank_hello_name', { name: first }) : T.t('ui_bank_hello'))}</span>${F().pin ? `<button class="bk-ghost" data-act="pin">${ic('key')}${esc(T.t('ui_bank_pin_change'))}</button>` : ''}<button class="bk-ghost" data-act="logout">${ic('logout')}${esc(T.t('ui_bank_logout'))}</button></header>
      <div class="bk-hero"><div class="bk-accs">${D.accounts.map((a) => `<button class="bk-acc ${same(a.iban, acc.iban) ? 'is-on' : ''}" data-acc="${esc(a.iban)}"><span class="bk-acc__ic">${ic(TYPE_ICON[a.type] || 'bank')}</span><span class="bk-acc__name">${esc(a.label || T.t('ui_bank_account'))}</span><span class="bk-acc__iban">${esc(a.number || '')}</span><span class="bk-acc__bal">${esc(money(a.balance))}</span>${dueFor(a.iban) ? `<i class="bk-acc__due" title="${esc(T.t('ui_bank_open_invoices'))}">${dueFor(a.iban) > 99 ? '99+' : dueFor(a.iban)}</i>` : ''}</button>`).join('')}</div></div>
      <div class="bk-body">
        <div class="bk-sum bk-card"><div><div class="bk-sub">${esc(T.t('ui_bank_balance_of', { name: acc.label || '' }))}</div><div class="bk-big">${esc(money(acc.balance))}</div></div>
          <div class="bk-kpi"><span class="bk-sub">${esc(T.t('ui_bank_in_month'))}</span><b class="bk-pos">+ ${esc(money(sumIn))}</b></div><div class="bk-kpi"><span class="bk-sub">${esc(T.t('ui_bank_out_month'))}</span><b class="bk-neg">− ${esc(money(sumOut))}</b></div></div>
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
      if (a) { B.iban = a.dataset.acc; B.invIban = null; T.render(); return; }
      const ia = e.target.closest('[data-invacc]');
      if (ia) { B.invIban = ia.dataset.invacc || null; T.render(); return; }
      const t = e.target.closest('[data-tab]');
      if (t) { B.tab = t.dataset.tab; T.render(); return; }
      const seg = e.target.closest('[data-inv]');
      if (seg) { B.inv = seg.dataset.inv; T.render(); return; }
      const x = e.target.closest('[data-act]');
      if (!x) return;
      const id = Number(x.dataset.id);
      switch (x.dataset.act) {
        case 'logout':
          T.rpc(APP, 'logout', { token: B.token });
          store('token', null);
          reset();
          B.owner = st.me.key;
          T.render();
          break;
        case 'pin': changePinSheet(); break;
        case 'due': openDue(); break;
        case 'send': {
          const v = (f) => el.querySelector(`[data-f="${f}"]`).value.trim();
          const amount = parseInt(v('amount'), 10), to = v('to'), reason = v('reason');
          if (!to || !(amount > 0)) { T.toast('Fleeca', T.t('ui_bank_err_to_amount'), 'bank'); return; }
          x.disabled = true;
          recipient(to).then((name) => {
            x.disabled = false;
            if (!x.isConnected) return;
            confirmSheet(T.t('ui_bank_send_confirm_title'), T.t('ui_bank_send_confirm_text', { amount: esc(money(amount)), from: esc(acc.label), to: name }), T.t('ui_bank_send_now'),
              () => act('transfer', { from: acc.iban, to, amount, reason: reason || undefined }, () => { B.tab = 'tx'; T.toast('Fleeca', T.t('ui_bank_toast_sent'), 'transfer'); }));
          });
          break;
        }
        case 'pay': {
          const inv = ((B.invData && B.invData.received) || D.invoices).find((v) => Number(v.id) === id);
          if (!inv) return;
          confirmSheet(T.t('ui_bank_pay_title'), T.t('ui_bank_pay_text', { amount: esc(money(inv.amount)), to: `<b>${esc(inv.fromName || inv.from)}</b>`, account: esc(B.invData ? invAccount(inv.to) : accountName(inv.to)) }), T.t('ui_bank_pay'),
            () => act('payInvoice', { id }, () => T.toast('Fleeca', T.t('ui_bank_toast_paid'), 'receipt')));
          break;
        }
        case 'decline':
          confirmSheet(T.t('ui_bank_decline_title'), esc(T.t('ui_bank_decline_text')), T.t('ui_bank_decline'), () => act('declineInvoice', { id }, () => T.toast('Fleeca', T.t('ui_bank_toast_declined'), 'receipt')));
          break;
        case 'toggle': act('toggleOrder', { id }); break;
        case 'delorder':
          confirmSheet(T.t('ui_bank_order_delete_title'), esc(T.t('ui_bank_order_delete_text')), T.t('ui_bank_delete'), () => act('deleteOrder', { id }, () => T.toast('Fleeca', T.t('ui_bank_toast_order_deleted'), 'repeat')));
          break;
        case 'neworder': orderSheet(acc); break;
        case 'recall':
          confirmSheet(T.t('ui_bank_recall_title'), esc(T.t('ui_bank_recall_text')), T.t('ui_bank_recall'), () => act('recallInvoice', { id }, () => T.toast('Fleeca', T.t('ui_bank_toast_recalled'), 'receipt')));
          break;
        case 'nearby': nearbySheet(el); break;
        case 'sendinvoice': {
          const d = B.draft, amount = parseInt(d.amount, 10), to = String(d.to || '').trim();
          if (!d.from) { T.toast('Fleeca', T.t('ui_bank_err_account'), 'bank'); return; }
          if (!to) { T.toast('Fleeca', T.t('ui_bank_err_to'), 'bank'); return; }
          if (!(amount > 0)) { T.toast('Fleeca', T.t('ui_bank_err_amount'), 'bank'); return; }
          if (!d.due) { T.toast('Fleeca', T.t('ui_bank_err_due'), 'bank'); return; }
          act('sendInvoice', { from: d.from, to, amount, reason: String(d.reason || '').trim() || undefined, due: d.due }, () => {
            B.draft = { from: d.from, fromFor: d.from };
            B.score = null;
            B.inv = 'out';
            if (B.data && B.data.accounts.some((a) => same(a.iban, d.from))) { B.iban = d.from; B.invIban = null; } else B.invIban = d.from;
            T.toast('Fleeca', T.t('ui_bank_toast_inv_sent'), 'receipt');
          });
          break;
        }
        default: break;
      }
    });
    return el;
  }

  T.views.bank = () => {
    sync();
    if (!B.token) return loginView();
    if (!B.data) {
      if (!B.loading && !B.failed) refresh();
      const el = T.h(`<div class="bk"><header class="bk-top">${LOGO}</header><div class="bk-state">${B.failed ? `<div style="text-align:center">${esc(T.t('ui_bank_unreachable'))}<br><button class="bk-btn" style="margin-top:14px" data-act="retry">${esc(T.t('ui_common_retry'))}</button></div>` : esc(T.t('ui_bank_accounts_loading'))}</div></div>`);
      el.addEventListener('click', (e) => { if (e.target.closest('[data-act="retry"]')) { B.failed = false; refresh(); T.render(); } });
      return el;
    }
    if (Date.now() - (B.at || 0) > 15000 && !B.loading) refresh();
    return mainView();
  };

  T.onOpen.push(() => { sync(); B.failed = false; if (B.token && B.data && st.app === APP) refresh(); });
  const pollDue = () => { if (Date.now() - (B.dueAt || 0) > 5000) checkDue(); };
  T.poll.push(pollDue);
  T.tick[APP] = pollDue;
  T.ping[APP] = () => {
    checkDue();
    if (!active() || !B.token) return;
    if (B.invData) loadInvoices(true);
    if (!typing() && !document.querySelector('#screen > .bk-sheet')) refresh();
  };
})(window);
