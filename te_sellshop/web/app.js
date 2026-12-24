/* Sell window. Shows what the server sent and sends back only the chosen amounts; the server decides the rest. */
(function () {
  'use strict';
  var PAGE = 40;
  var $ = function (id) { return document.getElementById(id); };
  var state = { shop: null, texts: {}, amounts: {}, filter: '', shown: PAGE, busy: false };

  function t(key) { return state.texts[key] || key; }
  function money(n) { return window.TEUI ? TEUI.fmt.money(n, { decimals: 0 }) : String(n); }
  function post(name, data) {
    return fetch('https://' + GetParentResourceName() + '/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); }).catch(function () { return { ok: false }; });
  }

  function applyTexts() {
    document.querySelectorAll('[data-t]').forEach(function (el) { el.textContent = t(el.getAttribute('data-t')); });
    document.querySelectorAll('[data-t-placeholder]').forEach(function (el) { el.placeholder = t(el.getAttribute('data-t-placeholder')); });
    document.querySelectorAll('[data-t-label]').forEach(function (el) { el.setAttribute('aria-label', t(el.getAttribute('data-t-label'))); });
  }

  function maxFor(item) {
    var max = item.owned;
    if (item.left != null) max = Math.min(max, item.left);
    return Math.max(0, max);
  }

  function visibleItems() {
    var f = state.filter.toLowerCase();
    return state.shop.items.filter(function (i) { return !f || i.label.toLowerCase().indexOf(f) !== -1; });
  }

  function setAmount(item, value) {
    var n = Math.floor(Number(value));
    if (!isFinite(n) || n < 0) n = 0;
    state.amounts[item.item] = Math.min(n, maxFor(item));
    renderSummary();
    var row = document.querySelector('[data-item="' + item.item + '"]');
    if (row) {
      row.querySelector('input').value = state.amounts[item.item];
      row.querySelector('.ss-sub').textContent = money(state.amounts[item.item] * item.price);
    }
  }

  function row(item) {
    var el = document.createElement('div');
    el.className = 'ss-row' + (item.owned > 0 ? '' : ' is-empty');
    el.setAttribute('role', 'listitem');
    el.setAttribute('data-item', item.item);
    var art = document.createElement('div');
    art.className = 'ss-art';
    if (item.image) {
      var img = document.createElement('img');
      img.alt = '';
      img.src = item.image;
      img.onerror = function () { art.innerHTML = '<span data-icon="box"></span>'; if (window.TEIcons) TEIcons.mount(art); };
      art.appendChild(img);
    } else {
      art.innerHTML = '<span data-icon="box"></span>';
    }
    var main = document.createElement('div');
    var name = document.createElement('div');
    name.className = 'ss-name';
    name.textContent = item.label;
    var meta = document.createElement('div');
    meta.className = 'te-meta';
    meta.textContent = t('ui.price') + ' ' + money(item.price) + ' · ' +
      (item.owned > 0 ? t('ui.owned') + ': ' + item.owned : t(item.onlyWithMetadata ? 'ui.only_metadata' : 'ui.not_owned')) +
      (item.left != null ? ' · ' + t('ui.limit_left') + ': ' + item.left : '');
    main.appendChild(name);
    main.appendChild(meta);
    var qty = document.createElement('div');
    qty.className = 'ss-qty';
    var disabled = maxFor(item) === 0 ? ' disabled' : '';
    qty.innerHTML = '<div class="te-stepper"><button type="button" data-step="-1"' + disabled + '><span data-icon="minus"></span></button>' +
      '<input type="number" min="0" inputmode="numeric"' + disabled + '>' +
      '<button type="button" data-step="1"' + disabled + '><span data-icon="plus"></span></button></div>' +
      '<button type="button" class="te-btn te-btn--secondary te-btn--sm" data-max' + disabled + '></button>';
    qty.querySelector('[data-max]').textContent = t('ui.max');
    qty.querySelector('[data-step="-1"]').setAttribute('aria-label', t('ui.less'));
    qty.querySelector('[data-step="1"]').setAttribute('aria-label', t('ui.more'));
    var input = qty.querySelector('input');
    input.value = state.amounts[item.item] || 0;
    input.addEventListener('input', function () { setAmount(item, input.value); });
    qty.querySelectorAll('[data-step]').forEach(function (b) {
      b.addEventListener('click', function () { setAmount(item, (state.amounts[item.item] || 0) + Number(b.getAttribute('data-step'))); });
    });
    qty.querySelector('[data-max]').addEventListener('click', function () { setAmount(item, maxFor(item)); });
    var sub = document.createElement('div');
    sub.className = 'ss-sub te-num';
    sub.textContent = money((state.amounts[item.item] || 0) * item.price);
    el.appendChild(art); el.appendChild(main); el.appendChild(qty); el.appendChild(sub);
    return el;
  }

  /* Long lists grow page by page while scrolling instead of building every row at once. */
  function renderList() {
    var list = $('ss-list');
    list.innerHTML = '';
    var items = visibleItems();
    items.slice(0, state.shown).forEach(function (i) { list.appendChild(row(i)); });
    $('ss-empty').classList.toggle('te-hidden', items.length > 0);
    if (window.TEIcons) TEIcons.mount(list);
  }

  function renderSummary() {
    var pieces = 0, total = 0, chosen = $('ss-chosen');
    chosen.innerHTML = '';
    state.shop.items.forEach(function (i) {
      var n = state.amounts[i.item] || 0;
      if (n <= 0) return;
      pieces += n; total += n * i.price;
      var li = document.createElement('li');
      var a = document.createElement('span'); a.textContent = n + ' × ' + i.label;
      var b = document.createElement('span'); b.className = 'te-num'; b.textContent = money(n * i.price);
      li.appendChild(a); li.appendChild(b); chosen.appendChild(li);
    });
    $('ss-pieces').textContent = pieces;
    $('ss-total').textContent = money(total);
    $('ss-none').classList.toggle('te-hidden', pieces > 0);
    $('ss-sell').disabled = pieces === 0 || state.busy;
  }

  function render() {
    $('ss-title').textContent = state.shop.label;
    $('ss-sub').textContent = state.shop.items.length + ' · ' + t('ui.account.' + state.shop.account);
    $('ss-account').textContent = t('ui.account.' + state.shop.account);
    var limit = $('ss-limit');
    limit.classList.toggle('te-hidden', state.shop.left == null);
    if (state.shop.left != null) limit.textContent = t('ui.limit_left') + ': ' + state.shop.left;
    renderList();
    renderSummary();
  }

  function load(shop) {
    state.shop = shop; state.amounts = {}; state.shown = PAGE;
    render();
  }

  function close() { if (!state.busy) post('close'); }

  function sell() {
    if (state.busy) return;
    var basket = [], shown = {};
    state.shop.items.forEach(function (i) {
      var n = state.amounts[i.item] || 0;
      if (n > 0) { basket.push({ item: i.item, amount: n }); shown[i.item] = i.price; }
    });
    if (!basket.length) return;
    state.busy = true;
    renderSummary();
    post('sell', { basket: basket, shown: shown }).then(function (answer) {
      state.busy = false;
      if (answer && answer.shop) load(answer.shop); else renderSummary();
    });
  }

  var unEsc = null;
  window.addEventListener('message', function (ev) {
    var d = ev.data || {};
    if (d.action === 'open') {
      state.texts = d.texts || {};
      document.documentElement.lang = d.locale || 'en';
      applyTexts();
      $('ss-search').value = ''; state.filter = '';
      load(d.shop);
      $('stage').classList.remove('te-hidden');
      if (window.TEIcons) TEIcons.mount(document.body);
      if (!unEsc) unEsc = TEUI.esc(close);
    } else if (d.action === 'close') {
      $('stage').classList.add('te-hidden');
      state.busy = false;
      if (unEsc) { unEsc(); unEsc = null; }
    } else if (d.action === 'suspend') {
      $('stage').classList.add('te-hidden');
    } else if (d.action === 'resume') {
      $('stage').classList.remove('te-hidden');
    }
  });
  if (window.TEUI) TEUI.listen();

  $('ss-close').addEventListener('click', close);
  $('ss-sell').addEventListener('click', sell);
  $('ss-search').addEventListener('input', function (e) { state.filter = e.target.value; state.shown = PAGE; renderList(); });
  $('ss-list').addEventListener('scroll', function (e) {
    var el = e.target;
    if (el.scrollTop + el.clientHeight >= el.scrollHeight - 120 && state.shown < visibleItems().length) {
      state.shown += PAGE; renderList();
    }
  });
  if (window.TEUI) TEUI.ready();
})();
