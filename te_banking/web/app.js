/* Bank window and ATM keypad of te_banking. Every action goes to the server through the NUI callback "action"
   and comes back as { ok, error?, ... }; the server checks everything again. Texts come from locales/<lang>.json
   (keys "ui.*"), shared with the Lua side. */
(function () {
  'use strict';

  var RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'te_banking';
  var texts = {};
  var state = {
    data: null, account: null, tab: 'overview',
    history: { rows: [], more: false, filter: 'all', search: '', account: '' },
    chartRows: [], invoices: [], invoiceFilter: 'open', orders: [], members: [], garnish: null
  };
  var $ = function (id) { return document.getElementById(id); };

  /* ------------------------------------------------------------ texts */
  function t(key) {
    var v = texts['ui.' + key];
    if (v === undefined) return key;
    for (var i = 1; i < arguments.length; i++) v = v.replace('%s', String(arguments[i]));
    return v;
  }
  function applyTexts(root) {
    var els = (root || document).querySelectorAll('[data-t]');
    for (var i = 0; i < els.length; i++) els[i].textContent = t(els[i].getAttribute('data-t'));
    var attrs = (root || document).querySelectorAll('[data-t-attr]');
    for (var j = 0; j < attrs.length; j++) {
      var parts = attrs[j].getAttribute('data-t-attr').split(':');
      attrs[j].setAttribute(parts[0], t(parts[1]));
    }
  }
  function loadLocale(lang) {
    var load = function (code) {
      return fetch('../locales/' + code + '.json').then(function (r) { return r.json(); }).catch(function () { return {}; });
    };
    return Promise.all([load('en'), lang && lang !== 'en' ? load(lang) : Promise.resolve({})]).then(function (res) {
      texts = Object.assign({}, res[0], res[1]);
      document.documentElement.lang = lang || 'en';
      applyTexts();
      // the overview may arrive before the texts: built parts would keep raw keys
      if (state.data) render();
    });
  }

  /* ------------------------------------------------------------ helpers */
  function h(tag, attrs, children) {
    var el = document.createElement(tag);
    if (attrs) for (var k in attrs) {
      if (!Object.prototype.hasOwnProperty.call(attrs, k) || attrs[k] === undefined || attrs[k] === null || attrs[k] === false) continue;
      if (k === 'text') el.textContent = attrs[k];
      else if (k === 'on') for (var ev in attrs.on) el.addEventListener(ev, attrs.on[ev]);
      else if (k === 'value') el.value = attrs[k];
      else el.setAttribute(k, attrs[k] === true ? '' : attrs[k]);
    }
    (children || []).forEach(function (c) {
      if (c === null || c === undefined || c === false) return;
      el.appendChild(typeof c === 'string' || typeof c === 'number' ? document.createTextNode(String(c)) : c);
    });
    return el;
  }
  function icon(name) { return h('span', { 'data-icon': name }); }
  function money(n) { return TEUI.fmt.money(n || 0, { decimals: 0 }); }
  function date(epoch, withTime) {
    var o = withTime ? { year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' } : undefined;
    return TEUI.fmt.date(epoch * 1000, o);
  }
  /* a day of the server ("YYYY-MM-DD"), shown as that day in every time zone */
  function day(text) {
    var p = text.split('-');
    return TEUI.fmt.date(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]), 12).getTime());
  }
  function post(name, payload) {
    return fetch('https://' + RESOURCE + '/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(payload || {})
    }).then(function (r) { return r.json(); }).catch(function () { return { ok: false, error: 'failed' }; });
  }
  function act(name, payload) { return post('action', { name: name, payload: payload || {} }); }
  /* Sends an action once: until its answer the button is off, and a second click (also on a button drawn anew
     meanwhile) is dropped, so nothing is charged or booked twice. done(res) runs before the button is on again. */
  var pending = {};
  function actOnce(e, name, payload, done) {
    if (pending[name]) return;
    pending[name] = true;
    var btn = e.currentTarget;
    btn.disabled = true;
    act(name, payload).then(done).finally(function () { delete pending[name]; btn.disabled = false; });
  }
  function clearFields() {
    for (var i = 0; i < arguments.length; i++) { var el = document.getElementById(arguments[i]); if (el) el.value = ''; }
  }
  function mount(root) { if (window.TEIcons) TEIcons.mount(root); }

  function toast(kind, text) {
    var box = $('bk-toasts');
    var el = h('div', { class: 'te-toast te-toast--' + kind }, [
      h('span', { class: 'te-toast__icon', 'data-icon': kind === 'ok' ? 'success' : kind === 'error' ? 'close' : 'info' }),
      h('div', null, [h('div', { class: 'te-toast__text', text: text })])
    ]);
    box.appendChild(el);
    mount(el);
    setTimeout(function () { el.remove(); }, 4000);
  }
  function result(res, okText) {
    if (res && res.ok) { if (okText) toast('ok', okText); return true; }
    toast('error', t('err_' + ((res && res.error) || 'failed')));
    return false;
  }

  /* ------------------------------------------------------------ modal */
  var modalClose = null;
  /* fields: [{ name, label, type, value, placeholder }]; resolves with the values or null */
  function dialog(opts) {
    return new Promise(function (resolve) {
      var scrim = $('bk-modal');
      var inputs = {};
      var body = (opts.fields || []).map(function (f) {
        var input = h('input', { type: f.type || 'text', id: 'm-' + f.name, value: f.value, placeholder: f.placeholder,
          inputmode: f.numeric ? 'numeric' : undefined, maxlength: f.max });
        inputs[f.name] = input;
        return h('div', null, [h('label', { class: 'te-label', for: 'm-' + f.name, text: f.label }),
          h('div', { class: 'te-field' + (f.numeric ? ' te-field--num' : '') }, [input])]);
      });
      function done(values) {
        scrim.hidden = true;
        scrim.innerHTML = '';
        if (unsub) unsub();
        modalClose = null;
        resolve(values);
      }
      var confirmBtn = h('button', { type: 'button', class: 'te-btn ' + (opts.danger ? 'te-btn--danger' : 'te-btn--primary'),
        text: opts.confirm || t('confirm'), on: { click: function () {
          var v = {};
          for (var k in inputs) v[k] = inputs[k].value;
          done(v);
        } } });
      var modal = h('div', { class: 'te-modal', role: 'dialog', 'aria-modal': 'true' }, [
        h('div', { class: 'te-modal__head' }, [h('div', { class: 'te-h3', text: opts.title }),
          opts.desc ? h('div', { class: 'te-modal__desc', text: opts.desc }) : null]),
        body.length ? h('div', { class: 'te-modal__body' }, body) : null,
        h('div', { class: 'te-modal__foot' }, [
          h('button', { type: 'button', class: 'te-btn te-btn--secondary', text: t('cancel'), on: { click: function () { done(null); } } }),
          confirmBtn])
      ]);
      scrim.innerHTML = '';
      scrim.appendChild(modal);
      scrim.hidden = false;
      var unsub = TEUI.esc(function () { done(null); });
      modalClose = function () { done(null); };
      var first = modal.querySelector('input');
      (first || confirmBtn).focus();
    });
  }
  function confirmDialog(title, desc, danger) {
    return dialog({ title: title, desc: desc, danger: danger }).then(function (v) { return v !== null; });
  }

  /* ------------------------------------------------------------ data */
  /* an account the player only sends invoices from comes without balance and score */
  function visible(a) { return a.rights.view; }
  function selected() {
    var list = (state.data && state.data.accounts) || [];
    for (var i = 0; i < list.length; i++) if (list[i].id === state.account) return list[i];
    return list[0] || null;
  }
  function refresh() {
    return act('overview').then(function (res) {
      if (!res || !res.ok) { state.data = null; render(); return; }
      state.data = res;
      if (!selected() || selected().id !== state.account) state.account = selected() ? selected().id : null;
      return loadChart().then(render);
    });
  }
  /* Money moved without an action of this window (a transfer from somebody else, a shop): balances and bookings are
     read again. A form the player is filling in stays as it is, so only its surroundings are drawn. */
  var reloading = false, reloadAgain = false;
  function reload() {
    if ($('bank').hidden || !state.data) return;
    if (reloading) { reloadAgain = true; return; }
    reloading = true;
    act('overview').then(function (res) {
      if (!res || !res.ok) return;
      state.data = res;
      if (selected() && selected().id !== state.account) state.account = selected().id;
      return loadChart().then(function () {
        var hst = state.history;
        var search = document.activeElement && document.activeElement.tagName === 'INPUT';
        if (state.tab === 'overview') render();
        else if (state.tab === 'history' && !search && !hst.paged) return loadHistory(false);
        else { renderHead(); renderAccounts(); updateBalances(); mount($('bank')); }
      });
    }).finally(function () {
      reloading = false;
      if (reloadAgain) { reloadAgain = false; reload(); }
    });
  }
  function loadChart() {
    if (!state.account) { state.chartRows = []; return Promise.resolve(); }
    return act('history', { account: state.account }).then(function (res) {
      state.chartRows = res && res.ok ? res.rows : [];
    });
  }
  function accountOptions(right, selectedId) {
    return state.data.accounts.filter(function (a) { return !right || a.rights[right]; }).map(function (a) {
      return h('option', { value: a.id, selected: a.id === selectedId }, [accountText(a)]);
    });
  }
  function accountText(a) { return a.label + (visible(a) ? ' · ' + money(a.balance) : ''); }
  /* the balances in the account choice of an open form; what the player chose and typed stays */
  function updateBalances() {
    ['tr-from', 'inv-from', 'or-from'].forEach(function (id) {
      var select = $(id);
      if (!select) return;
      for (var i = 0; i < select.options.length; i++) {
        state.data.accounts.forEach(function (a) { if (String(a.id) === select.options[i].value) select.options[i].text = accountText(a); });
      }
    });
  }
  function selectField(id, options) {
    return h('div', { class: 'te-field te-field--select' }, [h('select', { id: id, class: 'bk-select' }, options)]);
  }

  /* ------------------------------------------------------------ render */
  function renderHead() {
    var d = state.data;
    $('bk-title').textContent = d ? d.bankName : '';
    $('bk-holder').textContent = d ? d.name || '' : '';
    $('bk-cash').textContent = d ? money(d.cash) : '';
    var count = $('bk-open-count');
    count.hidden = !d || !d.openInvoices;
    count.textContent = d ? d.openInvoices : '';
    $('bk-tab-garnish').hidden = !(d && d.garnish);
  }

  function renderAccounts() {
    var box = $('bk-accounts');
    box.innerHTML = '';
    if (!state.data) return;
    state.data.accounts.forEach(function (a) {
      var item = h('div', { class: 'te-item' + (a.id === state.account ? ' is-selected' : ''), role: 'option',
        'aria-selected': a.id === state.account ? 'true' : 'false', tabindex: '0',
        on: { click: function () { state.account = a.id; loadChart().then(render); } } }, [
        h('span', { class: 'te-item__icon', 'data-icon': a.kind === 'business' ? 'brief' : a.kind === 'shared' ? 'people' : 'person' }),
        h('div', { class: 'te-item__main' }, [h('div', { class: 'te-item__title', text: a.label }),
          h('div', { class: 'te-item__sub bk-account' }, [h('span', { class: 'te-num te-truncate', text: a.iban }),
            visible(a) ? h('span', { class: 'te-item__figure te-num', text: money(a.balance) }) : null])])
      ]);
      box.appendChild(item);
    });
    var recent = $('bk-recent');
    recent.innerHTML = '';
    state.chartRows.slice(0, 5).forEach(function (r) {
      var incoming = r.to_account === state.account;
      recent.appendChild(h('div', { class: 'te-item' }, [
        h('div', { class: 'te-item__main' }, [h('div', { class: 'te-item__title te-truncate', text: r.reason || t('kind_' + r.kind) }),
          h('div', { class: 'te-item__sub te-num', text: date(r.created_at, true) })]),
        h('span', { class: 'te-item__figure te-num' + (incoming ? '' : ' te-amount--neg'), text: (incoming ? '+' : '−') + money(r.amount) })
      ]));
    });
  }

  function renderTabs() {
    var tabs = document.querySelectorAll('#bk-tabs .te-tab');
    for (var i = 0; i < tabs.length; i++) {
      var on = tabs[i].getAttribute('data-tab') === state.tab;
      tabs[i].setAttribute('aria-selected', on ? 'true' : 'false');
      tabs[i].tabIndex = on ? 0 : -1;
    }
  }

  var VIEWS = {};

  function render() {
    renderHead();
    renderAccounts();
    renderTabs();
    var box = $('bk-content');
    box.innerHTML = '';
    if (!state.data || !selected()) {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('bank'), h('div', { class: 'te-empty__title', text: t('no_account') }),
        h('div', { class: 'te-empty__text', text: t('no_account_text') })]));
    } else {
      (VIEWS[state.tab] || VIEWS.overview)(box, selected());
    }
    mount(document.getElementById('bank'));
    TEUI.mesh.refresh();
  }

  /* ---- overview ---- */
  function chart(account, rows) {
    var points = rows.slice().reverse().map(function (r) {
      return r.to_account === account.id ? r.to_balance : r.from_balance;
    }).filter(function (v) { return typeof v === 'number'; });
    points.push(account.balance);
    var W = 600, H = 160, max = Math.max.apply(null, points.concat([1])), min = Math.min.apply(null, points.concat([0]));
    var span = max - min || 1;
    var step = points.length > 1 ? W / (points.length - 1) : W;
    var coords = points.map(function (v, i) { return (i * step).toFixed(1) + ',' + (H - ((v - min) / span) * (H - 10) - 5).toFixed(1); });
    var ns = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 ' + W + ' ' + H);
    svg.setAttribute('preserveAspectRatio', 'none');
    var line = document.createElementNS(ns, 'polyline');
    line.setAttribute('class', 'te-chart-line');
    line.setAttribute('points', coords.length > 1 ? coords.join(' ') : '0,' + H / 2 + ' ' + W + ',' + H / 2);
    svg.appendChild(line);
    return h('div', { class: 'te-chart bk-chart' }, [svg]);
  }

  VIEWS.overview = function (box, a) {
    if (!visible(a)) {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('receipt'), h('div', { class: 'te-empty__title', text: a.label }),
        h('div', { class: 'te-empty__text', text: t('invoice_only') })]));
      return;
    }
    var incoming = 0, outgoing = 0;
    state.chartRows.forEach(function (r) {
      if (r.to_account === a.id) incoming += r.amount; else outgoing += r.amount;
    });
    var copy = h('button', { type: 'button', class: 'te-btn te-btn--ghost te-btn--icon te-btn--sm', 'aria-label': t('copy'),
      on: { click: function () { copyText(a.iban); toast('info', t('copied')); } } }, [icon('receipt')]);
    box.appendChild(h('div', { class: 'te-figure', 'data-te-mesh': true }, [
      h('span', { class: 'te-label', text: t('kind_account_' + a.kind) }),
      h('div', { class: 'te-figure__amount' }, [h('span', { class: 'te-num', text: money(a.balance) })]),
      h('div', { class: 'te-figure__row' }, [
        h('div', { class: 'bk-iban' }, [h('span', { class: 'te-meta', text: 'IBAN' }), h('span', { class: 'te-num', text: a.iban }), copy]),
        h('div', null, [h('span', { class: 'te-meta', text: t('score') + ' ' }),
          h('span', { class: 'te-badge te-badge--accent', text: a.grade }), h('span', { class: 'te-num', text: ' ' + a.score })])
      ])
    ]));
    // the three sums cover only the loaded bookings: without saying so the net reads like a second account balance
    box.appendChild(h('div', { class: 'bk-period te-meta', text: t('net_period', state.chartRows.length) }));
    box.appendChild(h('div', { class: 'te-stats' }, [
      h('div', { class: 'te-stat' }, [h('div', { class: 'te-stat__key' }, [icon('trend'), h('span', { class: 'te-label', text: t('incoming') })]),
        h('div', { class: 'te-stat__value te-num', text: money(incoming) })]),
      h('div', { class: 'te-stat' }, [h('div', { class: 'te-stat__key' }, [icon('receipt'), h('span', { class: 'te-label', text: t('outgoing') })]),
        h('div', { class: 'te-stat__value te-num te-amount--neg', text: money(outgoing) })]),
      h('div', { class: 'te-stat' }, [h('div', { class: 'te-stat__key' }, [icon('wallet'), h('span', { class: 'te-label', text: t('net') })]),
        h('div', { class: 'te-stat__value te-num' + (incoming - outgoing < 0 ? ' te-amount--neg' : ''), text: money(incoming - outgoing) })])
    ]));
    box.appendChild(chart(a, state.chartRows));
    var actions = h('div', { class: 'bk-actions' });
    if (a.rights.deposit) actions.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--primary',
      on: { click: function () { money_action('deposit', a); } } }, [icon('down'), t('deposit')]));
    if (a.rights.withdraw) actions.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--secondary',
      on: { click: function () { money_action('withdraw', a); } } }, [icon('up'), t('withdraw')]));
    box.appendChild(actions);
  };

  function money_action(kind, a) {
    dialog({ title: t(kind), desc: kind === 'deposit' ? t('cash_available', money(state.data.cash)) : t('balance_available', money(a.balance)),
      fields: [{ name: 'amount', label: t('amount'), numeric: true }] }).then(function (v) {
      if (!v) return;
      act(kind, { account: a.id, amount: Number(v.amount) }).then(function (res) {
        if (result(res, t(kind + '_done'))) refresh();
      });
    });
  }

  function copyText(text) {
    var ta = h('textarea', { style: 'position:fixed;opacity:0' });
    ta.value = text;
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); } catch (e) { /* clipboard not available */ }
    ta.remove();
  }

  /* ---- history ---- */
  function loadHistory(append) {
    var hst = state.history;
    var payload = { filter: hst.filter, search: hst.search, account: hst.account ? Number(hst.account) : undefined };
    if (append && hst.rows.length) payload.before = hst.rows[hst.rows.length - 1].id;
    return act('history', payload).then(function (res) {
      if (!res || !res.ok) return;
      hst.rows = append ? hst.rows.concat(res.rows) : res.rows;
      hst.more = res.more;
      hst.paged = !!append;
      render();
    });
  }

  VIEWS.history = function (box) {
    var hst = state.history;
    var own = {};
    state.data.accounts.forEach(function (a) { own[a.id] = true; });
    var seg = h('div', { class: 'te-segment', role: 'group' }, ['all', 'in', 'out', 'transfer'].map(function (f) {
      return h('button', { type: 'button', class: hst.filter === f ? 'is-active' : '', 'aria-pressed': hst.filter === f ? 'true' : 'false',
        text: t('filter_' + f), on: { click: function () { hst.filter = f; loadHistory(false); } } });
    }));
    var options = [h('option', { value: '', text: t('all_accounts') })].concat(state.data.accounts.filter(visible).map(function (a) {
      return h('option', { value: a.id, selected: String(a.id) === String(hst.account), text: a.label });
    }));
    var select = h('select', { class: 'bk-select', on: { change: function (e) { hst.account = e.target.value; loadHistory(false); } } }, options);
    var search = h('input', { type: 'text', value: hst.search, placeholder: t('search'), on: {
      keydown: function (e) { if (e.key === 'Enter') { hst.search = e.target.value; loadHistory(false); } } } });
    box.appendChild(h('div', { class: 'bk-row' }, [seg, h('div', { class: 'te-field te-field--select' }, [select]),
      h('div', { class: 'te-field bk-search' }, [icon('search'), search]),
      h('button', { type: 'button', class: 'te-btn te-btn--ghost te-btn--sm', on: { click: exportText } }, [icon('receipt'), t('export')])]));
    var sumIn = 0, sumOut = 0;
    hst.rows.forEach(function (r) { if (own[r.to_account]) sumIn += r.amount; if (own[r.from_account]) sumOut += r.amount; });
    box.appendChild(h('div', { class: 'te-stats' }, [
      h('div', { class: 'te-stat' }, [h('div', { class: 'te-stat__key' }, [h('span', { class: 'te-label', text: t('incoming') })]), h('div', { class: 'te-stat__value te-num', text: money(sumIn) })]),
      h('div', { class: 'te-stat' }, [h('div', { class: 'te-stat__key' }, [h('span', { class: 'te-label', text: t('outgoing') })]), h('div', { class: 'te-stat__value te-num te-amount--neg', text: money(sumOut) })])
    ]));
    if (!hst.rows.length) {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('receipt'), h('div', { class: 'te-empty__title', text: t('no_bookings') })]));
      return;
    }
    var body = h('tbody', null, hst.rows.map(function (r) {
      var incoming = own[r.to_account] && !own[r.from_account];
      var other = incoming ? (r.from_iban || r.counterpart || '') : (r.to_iban || r.counterpart || '');
      return h('tr', null, [
        h('td', { class: 'te-num', text: date(r.created_at, true) }),
        h('td', null, [h('div', { class: 'te-table__primary', text: r.reason || t('kind_' + r.kind) }),
          h('div', { class: 'te-table__secondary te-num', text: t('kind_' + r.kind) + (other ? ' · ' + other : '') })]),
        h('td', { class: 'te-num' + (incoming ? '' : ' te-amount--neg'), style: 'text-align:right', text: (incoming ? '+' : '−') + money(r.amount) })
      ]);
    }));
    box.appendChild(h('div', { class: 'te-table-wrap' }, [h('table', { class: 'te-table' }, [
      h('thead', null, [h('tr', null, [h('th', { text: t('date') }), h('th', { text: t('purpose') }), h('th', { style: 'text-align:right', text: t('amount') })])]),
      body])]));
    if (hst.more) box.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--secondary', text: t('more'),
      on: { click: function () { loadHistory(true); } } }));
  };

  function exportText() {
    var lines = state.history.rows.map(function (r) {
      return [date(r.created_at, true), t('kind_' + r.kind), r.reason || '', r.from_iban || '-', r.to_iban || '-', money(r.amount)].join('\t');
    });
    copyText(lines.join('\n'));
    toast('info', t('exported'));
  }

  /* ---- transfer ---- */
  function ibanField(id, onLookup) {
    var input = h('input', { type: 'text', id: id, maxlength: 34, class: 'te-num', on: { change: function () { if (onLookup) onLookup(input.value); } } });
    var pickBtn = h('button', { type: 'button', class: 'te-btn te-btn--secondary te-btn--icon', 'aria-label': t('pick'),
      on: { click: function () {
        post('pick').then(function (res) {
          if (res && res.ok) { input.value = res.iban; if (onLookup) onLookup(res.iban); }
          else if (res && res.error !== 'cancelled') result(res);
        });
      } } }, [icon('person')]);
    return h('div', { class: 'bk-row' }, [h('div', { class: 'te-field' }, [input]), pickBtn]);
  }
  function field(label, id, attrs) {
    attrs = attrs || {};
    attrs.id = id;
    return [h('label', { class: 'te-label', for: id, text: label }),
      h('div', { class: 'te-field' + (attrs.inputmode ? ' te-field--num' : '') }, [h('input', attrs)])];
  }
  function val(id) { var el = document.getElementById(id); return el ? el.value : ''; }

  VIEWS.transfer = function (box, a) {
    var form = h('div', { class: 'bk-form' }, [].concat(
      [h('label', { class: 'te-label', for: 'tr-from', text: t('from_account') }), selectField('tr-from', accountOptions('withdraw', a.id)),
        h('label', { class: 'te-label', for: 'tr-iban', text: t('recipient_iban') }), ibanField('tr-iban')],
      field(t('amount'), 'tr-amount', { type: 'text', inputmode: 'numeric' }),
      field(t('purpose'), 'tr-reason', { type: 'text', maxlength: 100 }),
      [h('button', { type: 'button', class: 'te-btn te-btn--primary', on: { click: function (e) {
        actOnce(e, 'transfer', { account: Number(val('tr-from')), iban: val('tr-iban'), amount: Number(val('tr-amount')), reason: val('tr-reason') },
          function (res) { if (result(res, t('transfer_done'))) { clearFields('tr-iban', 'tr-amount', 'tr-reason'); refresh(); } });
      } } }, [icon('transfer'), t('send')])]));
    box.appendChild(form);
  };

  /* ---- invoices ---- */
  function loadInvoices() {
    return act('invoices', { status: state.invoiceFilter }).then(function (res) {
      state.invoices = res && res.ok ? res.invoices : [];
      render();
    });
  }
  function statusBadge(inv) {
    if (inv.status === 'open' && inv.overdue) return h('span', { class: 'te-badge te-badge--bad', text: t('status_overdue') });
    var kinds = { open: 'warn', paid: 'ok', declined: 'bad', recalled: 'info' };
    return h('span', { class: 'te-badge te-badge--' + (kinds[inv.status] || 'info'), text: t('status_' + inv.status) });
  }
  function invoiceAction(name, inv, confirmKey) {
    var go = function () { act(name, { id: inv.id }).then(function (res) { if (result(res, t(name + '_done'))) { refresh(); loadInvoices(); } }); };
    if (!confirmKey) return go();
    confirmDialog(t(confirmKey), t('invoice_line', inv.id, money(inv.open_amount)), name !== 'invoicePay').then(function (yes) { if (yes) go(); });
  }

  VIEWS.invoices = function (box, a) {
    var seg = h('div', { class: 'te-segment', role: 'group' }, ['open', 'paid', 'declined', 'recalled'].map(function (f) {
      return h('button', { type: 'button', class: state.invoiceFilter === f ? 'is-active' : '', 'aria-pressed': state.invoiceFilter === f ? 'true' : 'false',
        text: t('status_' + f), on: { click: function () { state.invoiceFilter = f; loadInvoices(); } } });
    }));
    box.appendChild(seg);
    if (!state.invoices.length) {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('receipt'), h('div', { class: 'te-empty__title', text: t('no_invoices') })]));
    } else {
      box.appendChild(h('div', { class: 'te-table-wrap' }, [h('table', { class: 'te-table' }, [
        h('thead', null, [h('tr', null, [h('th', { text: '#' }), h('th', { text: t('purpose') }), h('th', { text: t('due') }),
          h('th', { text: t('status') }), h('th', { style: 'text-align:right', text: t('amount') }), h('th', null)])]),
        h('tbody', null, state.invoices.map(function (inv) {
          var buttons = h('div', { class: 'te-table__actions' });
          if (inv.canPay) buttons.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--primary te-btn--sm', text: t('pay'),
            on: { click: function () { invoiceAction('invoicePay', inv, 'confirm_pay'); } } }));
          if (inv.canDecline) buttons.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--danger te-btn--sm', text: t('decline'),
            on: { click: function () { invoiceAction('invoiceDecline', inv, 'confirm_decline'); } } }));
          if (inv.canRecall) buttons.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--secondary te-btn--sm', text: t('recall'),
            on: { click: function () { invoiceAction('invoiceRecall', inv, 'confirm_recall'); } } }));
          return h('tr', null, [
            h('td', { class: 'te-num', text: inv.id }),
            h('td', null, [h('div', { class: 'te-table__primary', text: inv.reason || '—' }),
              h('div', { class: 'te-table__secondary', text: (inv.incoming ? t('from') + ' ' + inv.issuer_label : t('to') + ' ' + inv.recipient_label) +
                (inv.autoCollect ? ' · ' + t('auto_collect') : '') + ((inv.locked === 1 || inv.locked === true) ? ' · ' + t('locked') : '') })]),
            h('td', { class: 'te-num', text: inv.due_date ? day(inv.due_date) : t('no_due') }),
            h('td', null, [statusBadge(inv)]),
            h('td', { class: 'te-num' + (inv.incoming ? ' te-amount--neg' : ''), style: 'text-align:right', text: money(inv.open_amount) }),
            h('td', null, [buttons])
          ]);
        }))])]));
    }
    var score = h('span', { class: 'te-meta', id: 'inv-score' });
    var lookup = function (iban) {
      score.textContent = '';
      if (!iban) return;
      act('lookup', { iban: iban }).then(function (res) {
        score.textContent = res && res.ok ? t('recipient_score', res.label, res.grade, res.score) : t('err_no_target');
      });
    };
    var due = new Date(Date.now() + 7 * 86400000).toISOString().substr(0, 10);
    box.appendChild(h('div', { class: 'te-divider' }));
    box.appendChild(h('div', { class: 'bk-form' }, [].concat(
      [h('div', { class: 'te-h3', text: t('new_invoice') }),
        h('label', { class: 'te-label', for: 'inv-from', text: t('from_account') }), selectField('inv-from', accountOptions('invoice', a.id)),
        h('label', { class: 'te-label', for: 'inv-iban', text: t('recipient_iban') }), ibanField('inv-iban', lookup), score],
      field(t('amount'), 'inv-amount', { type: 'text', inputmode: 'numeric' }),
      field(t('due'), 'inv-due', { type: 'date', value: due }),
      field(t('reason'), 'inv-reason', { type: 'text', maxlength: 128 }),
      [h('button', { type: 'button', class: 'te-btn te-btn--primary', on: { click: function (e) {
        actOnce(e, 'invoiceCreate', { account: Number(val('inv-from')), iban: val('inv-iban'), amount: Number(val('inv-amount')),
          due: val('inv-due'), reason: val('inv-reason') }, function (res) {
          if (result(res, res && res.autoCollect ? t('invoice_sent_auto') : t('invoice_sent'))) {
            clearFields('inv-iban', 'inv-amount', 'inv-reason');
            loadInvoices();
          }
        });
      } } }, [icon('receipt'), t('send_invoice')])])));
  };

  /* ---- standing orders ---- */
  function loadOrders() {
    return act('orders').then(function (res) { state.orders = res && res.ok ? res.orders : []; render(); });
  }
  var PRESETS = [['daily', 1], ['weekly', 7], ['biweekly', 14], ['monthly', 30], ['bimonthly', 60], ['quarterly', 90]];

  VIEWS.orders = function (box, a) {
    if (!state.orders.length) {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('calendar'), h('div', { class: 'te-empty__title', text: t('no_orders') })]));
    } else {
      box.appendChild(h('div', { class: 'te-list' }, state.orders.map(function (o) {
        var toggle = h('input', { type: 'checkbox', role: 'switch', checked: o.active === 1 || o.active === true, on: { change: function (e) {
          act('orderToggle', { id: o.id, active: e.target.checked }).then(function (res) { result(res); loadOrders(); });
        } } });
        return h('div', { class: 'te-item' }, [
          h('span', { class: 'te-item__icon', 'data-icon': 'calendar' }),
          h('div', { class: 'te-item__main' }, [h('div', { class: 'te-item__title', text: o.label + ' · ' + money(o.amount) }),
            h('div', { class: 'te-item__sub' }, [h('span', { class: 'te-num', text: o.from_iban + ' → ' + (o.to_iban || '—') }),
              h('span', { text: t('every_days', o.interval_days) + ' · ' + t('next_run', date(o.next_at)) })])]),
          h('label', { class: 'te-switch' }, [toggle, h('span', { class: 'te-switch__track' })]),
          h('button', { type: 'button', class: 'te-btn te-btn--ghost te-btn--icon te-btn--sm', 'aria-label': t('delete'), on: { click: function () {
            confirmDialog(t('confirm_delete_order'), o.label, true).then(function (yes) {
              if (yes) act('orderDelete', { id: o.id }).then(function (res) { result(res, t('deleted')); loadOrders(); });
            });
          } } }, [icon('close')])
        ]);
      })));
    }
    var interval = h('input', { type: 'text', id: 'or-interval', inputmode: 'numeric', value: '30' });
    var presets = h('div', { class: 'te-segment', role: 'group' }, PRESETS.map(function (p) {
      return h('button', { type: 'button', text: t('preset_' + p[0]), on: { click: function () { interval.value = String(p[1]); } } });
    }));
    box.appendChild(h('div', { class: 'te-divider' }));
    box.appendChild(h('div', { class: 'bk-form' }, [].concat(
      [h('div', { class: 'te-h3', text: t('new_order') }),
        h('label', { class: 'te-label', for: 'or-from', text: t('from_account') }), selectField('or-from', accountOptions('withdraw', a.id)),
        h('label', { class: 'te-label', for: 'or-iban', text: t('recipient_iban') }), ibanField('or-iban')],
      field(t('amount'), 'or-amount', { type: 'text', inputmode: 'numeric' }),
      field(t('label'), 'or-label', { type: 'text', maxlength: 64 }),
      [h('label', { class: 'te-label', for: 'or-interval', text: t('interval_days') }), presets,
        h('div', { class: 'te-field te-field--num' }, [interval]),
        h('button', { type: 'button', class: 'te-btn te-btn--primary', on: { click: function (e) {
          actOnce(e, 'orderCreate', { account: Number(val('or-from')), iban: val('or-iban'), amount: Number(val('or-amount')),
            label: val('or-label'), interval: Number(interval.value) }, function (res) {
            if (result(res, t('order_created'))) { clearFields('or-iban', 'or-amount', 'or-label'); loadOrders(); }
          });
        } } }, [icon('plus'), t('create')])])));
  };

  /* ---- settings ---- */
  function feeText(fee) { return fee === null || fee === undefined ? t('service_locked') : t('fee', money(fee)); }

  VIEWS.settings = function (box, a) {
    var fees = state.data.fees || {};
    if (a.kind === 'business') {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('brief'), h('div', { class: 'te-empty__title', text: t('business_no_settings') })]));
      return;
    }
    if (a.kind === 'personal') {
      box.appendChild(h('div', { class: 'bk-grid2' }, [
        h('div', { class: 'bk-form' }, [].concat([h('div', { class: 'te-h3', text: t('change_iban') }), h('div', { class: 'te-meta', text: feeText(fees.ibanChange) + ' · ' + t('iban_rules', state.data.ibanMin, state.data.ibanMax) })],
          field(t('new_iban'), 'st-iban', { type: 'text', maxlength: state.data.ibanMax, class: 'te-num' }),
          [h('button', { type: 'button', class: 'te-btn te-btn--secondary', disabled: fees.ibanChange === null || fees.ibanChange === undefined, text: t('change'), on: { click: function (e) {
            actOnce(e, 'setIban', { iban: val('st-iban') }, function (res) { if (result(res, t('iban_changed'))) { clearFields('st-iban'); refresh(); } });
          } } })])),
        h('div', { class: 'bk-form' }, [].concat([h('div', { class: 'te-h3', text: t('change_pin') }), h('div', { class: 'te-meta', text: feeText(fees.pinChange) })],
          field(t('new_pin'), 'st-pin', { type: 'password', inputmode: 'numeric', maxlength: 4 }),
          field(t('repeat_pin'), 'st-pin2', { type: 'password', inputmode: 'numeric', maxlength: 4 }),
          [h('button', { type: 'button', class: 'te-btn te-btn--secondary', disabled: fees.pinChange === null || fees.pinChange === undefined, text: t('change'), on: { click: function (e) {
            // refresh: the fee was taken from the balance shown on the left
            actOnce(e, 'setPin', { pin: val('st-pin'), repeatPin: val('st-pin2') }, function (res) {
              if (result(res, t('pin_changed'))) { clearFields('st-pin', 'st-pin2'); refresh(); }
            });
          } } })])),
        h('div', { class: 'bk-form' }, [h('div', { class: 'te-h3', text: t('card') }), h('div', { class: 'te-meta', text: feeText(fees.card) }),
          h('button', { type: 'button', class: 'te-btn te-btn--secondary', disabled: fees.card === null || fees.card === undefined, text: t('buy_card'), on: { click: function (e) {
            actOnce(e, 'buyCard', {}, function (res) { if (result(res, t('card_bought'))) refresh(); });
          } } })])
      ]));
      return;
    }
    /* shared account */
    var owner = a.rights.owner;
    var list = h('div', { class: 'te-list' }, state.members.map(function (m) {
      return h('div', { class: 'te-item' }, [
        h('span', { class: 'te-item__icon', 'data-icon': m.role === 'owner' ? 'star' : 'person' }),
        h('div', { class: 'te-item__main' }, [h('div', { class: 'te-item__title', text: m.name || m.character_id }),
          h('div', { class: 'te-item__sub', text: t('role_' + m.role) })]),
        owner && m.role !== 'owner' ? h('button', { type: 'button', class: 'te-btn te-btn--ghost te-btn--sm', text: t('remove'), on: { click: function () {
          confirmDialog(t('confirm_remove'), m.name || m.character_id, true).then(function (yes) {
            if (yes) act('sharedRemove', { account: a.id, character: m.character_id }).then(function (res) { result(res); loadMembers(a); });
          });
        } } }) : null
      ]);
    }));
    box.appendChild(h('div', { class: 'te-h3', text: t('members') }));
    box.appendChild(list);
    var row = h('div', { class: 'bk-actions' });
    if (owner) {
      row.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--secondary', on: { click: function () {
        dialog({ title: t('invite'), desc: t('invite_desc'), fields: [{ name: 'id', label: t('server_id'), numeric: true }] }).then(function (v) {
          if (v) act('sharedInvite', { account: a.id, target: Number(v.id) }).then(function (res) { result(res, t('invited')); loadMembers(a); });
        });
      } } }, [icon('plus'), t('invite')]));
      row.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--danger', text: t('dissolve'), on: { click: function () {
        confirmDialog(t('confirm_dissolve'), t('dissolve_desc', money(a.balance)), true).then(function (yes) {
          if (yes) act('sharedDissolve', { account: a.id }).then(function (res) { if (result(res, t('dissolved'))) { state.account = null; refresh(); } });
        });
      } } }));
    } else {
      row.appendChild(h('button', { type: 'button', class: 'te-btn te-btn--danger', text: t('leave'), on: { click: function () {
        confirmDialog(t('confirm_leave'), a.label, true).then(function (yes) {
          if (yes) act('sharedLeave', { account: a.id }).then(function (res) { if (result(res)) { state.account = null; refresh(); } });
        });
      } } }));
    }
    box.appendChild(row);
  };

  function loadMembers(a) {
    return act('sharedMembers', { account: a.id }).then(function (res) { state.members = res && res.ok ? res.members : []; render(); });
  }

  /* ---- garnishment ---- */
  function loadGarnish() {
    return act('garnishList').then(function (res) { state.garnish = res && res.ok ? res : { invoices: [] }; render(); });
  }

  VIEWS.garnish = function (box) {
    var g = state.garnish || { invoices: [] };
    if (!g.invoices.length) {
      box.appendChild(h('div', { class: 'te-empty' }, [icon('handcuffs'), h('div', { class: 'te-empty__title', text: t('no_overdue') })]));
      return;
    }
    box.appendChild(h('div', { class: 'te-table-wrap' }, [h('table', { class: 'te-table' }, [
      h('thead', null, [h('tr', null, [h('th', { text: '#' }), h('th', { text: t('debtor') }), h('th', { text: t('creditor') }),
        h('th', { text: t('due') }), h('th', { style: 'text-align:right', text: t('amount') }), h('th', null)])]),
      h('tbody', null, g.invoices.map(function (inv) {
        return h('tr', null, [
          h('td', { class: 'te-num', text: inv.id }),
          h('td', null, [h('div', { class: 'te-table__primary', text: inv.debtor }),
            h('div', { class: 'te-table__secondary' }, [h('span', { class: 'te-status te-status--' + (inv.online ? 'ok' : 'warn') }, [
              h('span', { class: 'te-status__dot' }), t(inv.online ? 'online' : 'offline')]), inv.queued ? ' · ' + t('queued') : ''])]),
          h('td', { text: inv.creditor }),
          h('td', { class: 'te-num', text: day(inv.due_date) }),
          h('td', { class: 'te-num', style: 'text-align:right', text: money(inv.open_amount) }),
          h('td', null, [h('button', { type: 'button', class: 'te-btn te-btn--secondary te-btn--sm', text: t('garnish'),
            on: { click: function () { garnishDialog(inv, g.protected); } } })])
        ]);
      }))])]));
  };

  function garnishDialog(inv, protectedDefault) {
    act('garnishBalance', { id: inv.id }).then(function (bal) {
      var balance = bal && bal.ok && bal.online ? money(bal.balance) : t('offline_queued');
      dialog({ title: t('garnish_title', inv.id), desc: t('garnish_desc', inv.debtor, money(inv.open_amount), balance),
        fields: [{ name: 'mode', label: t('garnish_mode'), value: 'full', placeholder: 'full / partial / free' },
          { name: 'protected', label: t('protected_amount'), numeric: true, value: String(protectedDefault || 0) },
          { name: 'wanted', label: t('wanted_amount'), numeric: true, value: '0' }],
        confirm: t('garnish') }).then(function (v) {
        if (!v) return;
        act('garnishExecute', { id: inv.id, mode: v.mode.trim().toLowerCase(), protected: Number(v.protected), wanted: Number(v.wanted) })
          .then(function (res) {
            if (result(res, res && res.queued ? t('garnish_queued') : t('garnish_done', money(res && res.amount)))) loadGarnish();
          });
      });
    });
  }

  /* ------------------------------------------------------------ events */
  function setTab(tab) {
    state.tab = tab;
    var a = selected();
    if (tab === 'history') { state.history.account = ''; loadHistory(false); return; }
    if (tab === 'invoices') return loadInvoices();
    if (tab === 'orders') return loadOrders();
    if (tab === 'garnish') return loadGarnish();
    if (tab === 'settings' && a && a.kind === 'shared') return loadMembers(a);
    render();
  }

  document.getElementById('bk-tabs').addEventListener('click', function (e) {
    var tab = e.target.closest('[data-tab]');
    if (tab) setTab(tab.getAttribute('data-tab'));
  });

  document.addEventListener('click', function (e) {
    var el = e.target.closest('[data-act]');
    if (!el) return;
    var what = el.getAttribute('data-act');
    if (what === 'close') closeBank();
    if (what === 'shared-create') {
      dialog({ title: t('shared_create'), desc: feeText(state.data && state.data.fees.sharedAccount),
        fields: [{ name: 'label', label: t('label'), max: 40 }] }).then(function (v) {
        if (v) act('sharedCreate', { label: v.label }).then(function (res) {
          if (result(res, t('shared_created'))) { state.account = res.id; refresh(); }
        });
      });
    }
  });

  var unsubEsc = null;
  function openBank() {
    hideKeypad();
    // closed from outside during the player picker: the page would stay invisible
    document.body.style.visibility = '';
    $('bank').hidden = false;
    state.tab = 'overview';
    if (!unsubEsc) unsubEsc = TEUI.esc(function () { if (!modalClose) closeBank(); });
    refresh();
  }
  function closeBank() {
    if (unsubEsc) { unsubEsc(); unsubEsc = null; }
    $('bank').hidden = true;
    post('close');
  }

  /* ------------------------------------------------------------ keypad */
  var pin = '';
  var pinPending = false;
  var unsubKeypad = null;
  function showPin() { $('kp-display').textContent = '•'.repeat(pin.length) + '–'.repeat(4 - pin.length); }
  function keypadError(text) { var el = $('kp-error'); el.hidden = !text; el.textContent = text || ''; }
  function openKeypad(msg) {
    pin = '';
    document.body.style.visibility = '';
    showPin();
    keypadError(msg.lockedMinutes > 0 ? t('err_pin_locked_for', msg.lockedMinutes) : '');
    $('bank').hidden = true;
    // only render() of the bank window draws icons otherwise, and that may never have run
    mount($('keypad'));
    $('keypad').hidden = false;
    if (!unsubKeypad) unsubKeypad = TEUI.esc(closeKeypad);
  }
  function hideKeypad() {
    if (unsubKeypad) { unsubKeypad(); unsubKeypad = null; }
    $('keypad').hidden = true;
  }
  function closeKeypad() {
    hideKeypad();
    post('keypadClose');
  }
  function submitPin() {
    if (pin.length !== 4 || pinPending) return;
    pinPending = true;
    post('pin', { pin: pin }).then(function (res) {
      pinPending = false;
      if (res && res.ok) {
        hideKeypad();
      } else {
        pin = '';
        showPin();
        keypadError(res && res.lockedMinutes > 0 ? t('err_pin_locked_for', res.lockedMinutes)
          : t('err_' + ((res && res.error) || 'failed')));
      }
    });
  }
  $('keypad').addEventListener('click', function (e) {
    var key = e.target.closest('[data-key]');
    if (key && pin.length < 4) { pin += key.getAttribute('data-key'); showPin(); return; }
    var kp = e.target.closest('[data-kp]');
    if (!kp) return;
    var what = kp.getAttribute('data-kp');
    if (what === 'clear') { pin = ''; showPin(); }
    if (what === 'back') { pin = pin.slice(0, -1); showPin(); }
    if (what === 'enter') submitPin();
    if (what === 'close') closeKeypad();
  });
  document.addEventListener('keydown', function (e) {
    if ($('keypad').hidden) return;
    if (/^[0-9]$/.test(e.key) && pin.length < 4) { pin += e.key; showPin(); }
    else if (e.key === 'Backspace') { pin = pin.slice(0, -1); showPin(); }
    else if (e.key === 'Enter') submitPin();
  });

  /* ------------------------------------------------------------ messages */
  TEUI.listen();
  window.addEventListener('message', function (e) {
    var d = e.data || {};
    if (d.action === 'locale') loadLocale(d.locale);
    else if (d.action === 'open') openBank();
    else if (d.action === 'changed') reload();
    else if (d.action === 'keypad') openKeypad(d);
    else if (d.action === 'close') {
      $('bank').hidden = true;
      hideKeypad();
      if (unsubEsc) { unsubEsc(); unsubEsc = null; }
      document.body.style.visibility = '';
    }
    else if (d.action === 'hide') document.body.style.visibility = 'hidden';
    else if (d.action === 'show') document.body.style.visibility = '';
  });
  TEUI.ready();
})();
