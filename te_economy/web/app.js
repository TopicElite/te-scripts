/* Price catalogue menu. Shows what the server sent and sends back what the admin typed; the server checks rights,
   ranges and comments and answers with the new state. */
(function () {
  'use strict';
  var PAGE = 60;
  var $ = function (id) { return document.getElementById(id); };
  var state = {
    data: null, texts: {}, tab: 'prices', search: { prices: '', categories: '' }, category: '', resource: '', origin: '', shown: PAGE,
    selected: null, busy: false, changes: null,
    fill: false   // the fields take the stored value; false = keep what the admin typed
  };

  /* As a function: a price such as $5 is no replacement pattern then. */
  function put(value) { return function () { return String(value); }; }
  function t(key) {
    var text = state.texts[key] || key;
    for (var i = 1; i < arguments.length; i++) text = text.replace('%s', put(arguments[i]));
    return text;
  }
  // Inside te_staff's menu (docs/bridge-api.md#admin-tools-page) the page has no window of its own: theme comes from
  // the host, Esc and closing go to it. Only the address tells: every NUI page runs in a frame.
  var EMBED = /[?&]embed=te_staff(&|$)/.test(location.search);
  var hostOrigin = '*';
  function toHost(kind) { if (EMBED) window.parent.postMessage({ teAdmin: kind }, hostOrigin); }
  // in a frame of another resource GetParentResourceName is not to be relied on; the address names this one
  var RESOURCE = EMBED ? location.hostname.replace(/^cfx-nui-/, '') : null;

  function post(name, data) {
    return fetch('https://' + (RESOURCE || GetParentResourceName()) + '/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); }).catch(function () { return { ok: false, code: 'generic' }; });
  }
  function num(n) {
    if (n === null || n === undefined) return '–';
    return window.TEUI ? TEUI.fmt.number(n) : String(n);
  }
  function value(entry, n) {
    if (n === null || n === undefined) return '–';
    if (entry && entry.unit === 'usd' && window.TEUI) return TEUI.fmt.money(n, { decimals: Number(n) % 1 === 0 ? 0 : 2 });
    if (entry && entry.unit === 'pct') return num(n) + ' %';
    return num(n);
  }
  function when(iso) {
    if (!iso) return '';
    var d = new Date(iso);
    return window.TEUI ? TEUI.fmt.date(d, { dateStyle: 'short', timeStyle: 'short' }) : d.toISOString();
  }
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }

  function applyTexts() {
    document.querySelectorAll('[data-t]').forEach(function (e) { e.textContent = t(e.getAttribute('data-t')); });
    document.querySelectorAll('[data-t-placeholder]').forEach(function (e) { e.placeholder = t(e.getAttribute('data-t-placeholder')); });
    document.querySelectorAll('[data-t-label]').forEach(function (e) { e.setAttribute('aria-label', t(e.getAttribute('data-t-label'))); });
  }

  function options(select, list, current) {
    select.innerHTML = '';
    var all = el('option', null, t('ui.filter.all'));
    all.value = '';
    select.appendChild(all);
    list.forEach(function (o) {
      var opt = el('option', null, o.label);
      opt.value = o.value;
      select.appendChild(opt);
    });
    select.value = current;
    if (select.value !== current) select.value = '';
  }

  function fillFilters() {
    var cats = {}, res = {};
    state.data.entries.forEach(function (e) { cats[e.category] = true; if (e.resource) res[e.resource] = true; });
    options($('ec-category'), Object.keys(cats).sort().map(function (c) { return { value: c, label: c }; }), state.category);
    options($('ec-resource'), Object.keys(res).sort().map(function (r) { return { value: r, label: r }; }), state.resource);
    options($('ec-origin'), [{ value: 'own', label: t('ui.filter.own') }, { value: 'seed', label: t('ui.filter.seed') }], state.origin);
    state.category = $('ec-category').value;
    state.resource = $('ec-resource').value;
    state.origin = $('ec-origin').value;
  }

  function visible() { return EconomyMenuModel.rows(state.data, state.tab, state); }

  function select(kind, item) {
    state.selected = { kind: kind, item: item };
    state.changes = null;
    state.fill = true;
    $('ec-ed-comment').value = '';
    showError('');
    renderList();
    renderEditor();
    if (kind === 'revision') {
      post('revision', { revision: item.revision }).then(function (a) {
        if (state.selected && state.selected.item === item) { state.changes = (a && a.changes) || []; renderEditor(); }
      });
    }
  }

  function entryRow(e) {
    var row = el('button', 'ec-row');
    row.type = 'button';
    if (state.selected && state.selected.kind === 'entry' && state.selected.item.key === e.key) row.classList.add('is-active');
    var main = el('div', 'ec-row__main');
    main.appendChild(el('div', 'ec-row__key', e.key));
    main.appendChild(el('div', 'te-meta te-truncate', (e.label || '') + ' · ' + (e.resource || '') + ' · ' + e.category));
    var badge = el('span', 'te-badge ' + (e.own ? 'te-badge--accent' : ''), t(e.own ? 'ui.badge.own' : 'ui.badge.seed'));
    var price = el('div', 'ec-row__value te-num', value(e, e.price));
    row.appendChild(main); row.appendChild(badge); row.appendChild(price);
    row.addEventListener('click', function () { select('entry', e); });
    return row;
  }

  function categoryRow(c) {
    var row = el('button', 'ec-row');
    row.type = 'button';
    if (state.selected && state.selected.kind === 'category' && state.selected.item.key === c.key) row.classList.add('is-active');
    var main = el('div', 'ec-row__main');
    main.appendChild(el('div', 'ec-row__key', c.key));
    main.appendChild(el('div', 'te-meta', t('ui.range', num(c.min), num(c.max))));
    row.appendChild(main);
    row.appendChild(el('span'));
    row.appendChild(el('div', 'ec-row__value te-num', '× ' + num(c.multiplier)));
    row.addEventListener('click', function () { select('category', c); });
    return row;
  }

  function revisionRow(r) {
    var row = el('button', 'ec-row');
    row.type = 'button';
    if (state.selected && state.selected.kind === 'revision' && state.selected.item.revision === r.revision) row.classList.add('is-active');
    var main = el('div', 'ec-row__main');
    main.appendChild(el('div', 'ec-row__key', r.comment));
    main.appendChild(el('div', 'te-meta', r.author + ' · ' + when(r.at) +
      (r.rollback_of != null ? ' · ' + t('ui.rollback_of', r.rollback_of) : '')));
    row.appendChild(main);
    row.appendChild(el('span'));
    row.appendChild(el('div', 'ec-row__value te-num', '#' + r.revision));
    row.addEventListener('click', function () { select('revision', r); });
    return row;
  }

  function renderList() {
    var list = $('ec-list');
    list.innerHTML = '';
    var items = visible();
    var make = state.tab === 'categories' ? categoryRow : state.tab === 'revisions' ? revisionRow : entryRow;
    items.slice(0, state.shown).forEach(function (i) { list.appendChild(make(i)); });
    $('ec-empty').classList.toggle('te-hidden', items.length > 0);
    $('ec-toolbar').classList.toggle('te-hidden', state.tab === 'revisions');
    ['ec-category', 'ec-resource', 'ec-origin'].forEach(function (id) {
      $(id).parentNode.classList.toggle('te-hidden', state.tab !== 'prices');
    });
    if (window.TEIcons) TEIcons.mount(list);
  }

  function fact(label, text) {
    var row = el('div', 'ec-fact');
    row.appendChild(el('span', 'te-meta', label));
    row.appendChild(el('span', 'te-num', text));
    return row;
  }

  function renderEditor() {
    var sel = state.selected;
    $('ec-none').classList.toggle('te-hidden', !!sel);
    $('ec-none').textContent = t(state.tab === 'revisions' ? 'ui.select_revision' : 'ui.select_entry');
    $('ec-editor').classList.toggle('te-hidden', !sel);
    if (!sel) return showError('');
    var facts = $('ec-ed-facts');
    facts.innerHTML = '';
    var input = $('ec-ed-value');
    $('ec-ed-changes').classList.toggle('te-hidden', sel.kind !== 'revision');
    $('ec-ed-value-wrap').classList.toggle('te-hidden', sel.kind === 'revision');
    $('ec-ed-reset').classList.add('te-hidden');
    $('ec-ed-range').textContent = '';
    if (sel.kind === 'entry') {
      var e = sel.item;
      $('ec-ed-kind').textContent = t('ui.kind.item') + ' · ' + t('ui.unit.' + e.unit);
      $('ec-ed-key').textContent = e.key;
      $('ec-ed-label').textContent = (e.label || '') + ' · ' + (e.resource || '');
      facts.appendChild(fact(t('ui.col.value'), value(e, e.value)));
      facts.appendChild(fact(t('ui.col.seed'), value(e, e.seed)));
      facts.appendChild(fact(t('ui.col.price'), value(e, e.price)));
      $('ec-ed-value-label').textContent = t('ui.value');
      if (state.fill) input.value = e.value != null ? e.value : '';
      input.step = 'any';
      if (e.min != null || e.max != null) $('ec-ed-range').textContent = t('ui.range', value(e, e.min), value(e, e.max));
      $('ec-ed-reset').classList.toggle('te-hidden', !(e.own && e.seed != null));
      $('ec-ed-save-text').textContent = t('ui.save');
    } else if (sel.kind === 'category') {
      var c = sel.item;
      $('ec-ed-kind').textContent = t('ui.kind.category');
      $('ec-ed-key').textContent = c.key;
      $('ec-ed-label').textContent = c.label || '';
      facts.appendChild(fact(t('ui.col.multiplier'), '× ' + num(c.multiplier)));
      $('ec-ed-value-label').textContent = t('ui.multiplier');
      if (state.fill) input.value = c.multiplier;
      input.step = '0.01';
      $('ec-ed-range').textContent = t('ui.range', num(c.min), num(c.max));
      $('ec-ed-save-text').textContent = t('ui.save');
    } else {
      var r = sel.item;
      $('ec-ed-kind').textContent = t('ui.revision') + ' #' + r.revision;
      $('ec-ed-key').textContent = r.comment;
      $('ec-ed-label').textContent = r.author + ' · ' + when(r.at);
      $('ec-ed-range').textContent = t('ui.rollback_hint');
      $('ec-ed-save-text').textContent = t('ui.rollback');
      var box = $('ec-ed-changes');
      box.innerHTML = '';
      box.appendChild(el('div', 'te-label te-label--caps', t('ui.changes')));
      if (state.changes && state.changes.length === 0) box.appendChild(el('div', 'te-meta', t('ui.no_changes')));
      (state.changes || []).forEach(function (ch) {
        var line = el('div', 'ec-change');
        line.appendChild(el('span', 'te-truncate', (ch.kind === 'multiplier' ? '× ' : '') + ch.key));
        line.appendChild(el('span', 'te-num', (ch.old != null ? num(ch.old) : t('ui.removed')) + ' → ' +
          (ch.new != null ? num(ch.new) : t('ui.removed'))));
        box.appendChild(line);
      });
    }
    state.fill = false;
    $('ec-ed-save').disabled = state.busy;
    $('ec-ed-reset').disabled = state.busy;
    if (window.TEIcons) TEIcons.mount($('ec-editor'));
  }

  function renderHead() {
    $('ec-sub').textContent = t('ui.revision') + ' ' + state.data.revision + ' · ' + state.data.entries.length + ' ' + t('ui.entries');
    $('ec-count-prices').textContent = state.data.entries.length;
    $('ec-count-categories').textContent = state.data.categories.length;
    document.querySelectorAll('[data-tab]').forEach(function (b) {
      b.setAttribute('aria-selected', b.getAttribute('data-tab') === state.tab ? 'true' : 'false');
    });
  }

  function load(data) {
    state.data = data;
    if (state.selected) {
      var sel = state.selected, found = null;
      if (sel.kind === 'entry') found = data.entries.filter(function (e) { return e.key === sel.item.key; })[0];
      if (sel.kind === 'category') found = data.categories.filter(function (c) { return c.key === sel.item.key; })[0];
      state.selected = found ? { kind: sel.kind, item: found } : null;
    }
    fillFilters();
    renderHead();
    renderList();
    renderEditor();
  }

  function fail(answer) {
    var code = (answer && answer.code) || 'generic';
    var text = t('error.' + code);
    if (code === 'value_range' && (answer.min != null || answer.max != null)) text += ' (' + num(answer.min) + ' – ' + num(answer.max) + ')';
    showError(text);
  }

  function showError(text) { $('ec-ed-error').textContent = text; }

  /* The new state from the server, with what was typed left alone: after "someone else changed it" the admin sees the
     current value above the field and can save again. */
  function reload() {
    return post('refresh').then(function (answer) {
      if (answer && answer.ok && answer.data) load(answer.data);
    });
  }

  function send(name, body) {
    if (state.busy) return;
    state.busy = true;
    showError('');
    renderEditor();
    // The state this window shows: the server refuses when someone changed this value since.
    body.base = state.data.revision;
    post(name, body).then(function (answer) {
      state.busy = false;
      if (answer && answer.ok) {
        $('ec-ed-comment').value = '';
        state.fill = true;
        if (state.selected && state.selected.kind === 'revision') state.selected = null;
        load(answer.data);
        $('ec-sub').textContent = t('ui.saved', answer.revision) + ' · ' + state.data.entries.length + ' ' + t('ui.entries');
      } else {
        renderEditor();
        fail(answer);
        if (answer && answer.code === 'conflict') reload();
      }
    });
  }

  function save() {
    var sel = state.selected;
    if (!sel) return;
    var comment = $('ec-ed-comment').value;
    if (sel.kind === 'entry') send('setPrice', { key: sel.item.key, value: $('ec-ed-value').value, comment: comment });
    else if (sel.kind === 'category') send('setMultiplier', { key: sel.item.key, value: $('ec-ed-value').value, comment: comment });
    else {
      ask(t('ui.confirm_rollback', sel.item.revision), t('ui.rollback_hint'), t('ui.rollback'), function () {
        send('rollback', { revision: sel.item.revision, comment: comment });
      });
    }
  }

  function reset() {
    var sel = state.selected;
    if (!sel || sel.kind !== 'entry') return;
    var comment = $('ec-ed-comment').value;
    ask(t('ui.confirm_reset'), t('ui.confirm_reset_text', sel.item.key, value(sel.item, sel.item.value), value(sel.item, sel.item.seed)),
      t('ui.reset'), function () { send('resetPrice', { key: sel.item.key, comment: comment }); });
  }

  /* Writes that throw values away are asked for in a dialog in the middle of the window: its button never lies where
     the first click was, so a double click cannot confirm. */
  var confirmed = null, unEscConfirm = null;
  function ask(title, text, action, run) {
    if (state.busy) return;
    if (EconomyMenuModel.commentMissing($('ec-ed-comment').value)) return showError(t('error.comment_missing'));
    showError('');
    confirmed = run;
    $('ec-confirm-title').textContent = title;
    $('ec-confirm-text').textContent = text;
    $('ec-confirm-yes').textContent = action;
    $('ec-confirm').classList.remove('te-hidden');
    $('ec-confirm-no').focus();
    if (!unEscConfirm) unEscConfirm = TEUI.esc(function () { answerConfirm(false); });
  }
  function answerConfirm(yes) {
    var run = confirmed;
    confirmed = null;
    $('ec-confirm').classList.add('te-hidden');
    if (unEscConfirm) { unEscConfirm(); unEscConfirm = null; }
    if (yes && run) run();
  }

  function setTab(tab) {
    state.tab = tab; state.selected = null; state.shown = PAGE;
    $('ec-search').value = state.search[tab] || '';
    renderHead(); renderList(); renderEditor();
  }

  function close() {
    if (state.busy) return;
    if (EMBED) { post('embedClose'); toHost('close'); } else post('close');
  }

  var unEsc = null;
  function open(d) {
    state.texts = d.texts || {};
    document.documentElement.lang = d.locale || 'en';
    applyTexts();
    state.selected = null; state.busy = false;
    load(d.data);
    $('stage').classList.remove('te-hidden');
    if (window.TEIcons) TEIcons.mount(document.body);
    if (!unEsc) unEsc = TEUI.esc(close);
  }
  /* The colours of the menu around this page (te_staff's colour scheme of the team member), laid over the theme:
     TE UI variables with plain values only. */
  function hostTokens(tokens) {
    if (!tokens || typeof tokens !== 'object') return;
    var style = document.documentElement.style;
    Object.keys(tokens).forEach(function (name) {
      var value = tokens[name];
      if (!/^--te-[a-z0-9-]+$/.test(name) || typeof value !== 'string' || value.length > 120) return;
      if (/url\(|[;{}<>]/i.test(value)) return;
      style.setProperty(name, value);
    });
    if (window.TEMesh && typeof TEMesh.retheme === 'function') TEMesh.retheme();
  }
  if (EMBED) {
    document.body.classList.add('is-embedded');
    document.documentElement.classList.add('te-embedded');
    var embedded = false, embedLang = '';
    var embedOpen = function () {
      post('embedOpen', { lang: embedLang }).then(function (a) { if (a && a.ok) { embedded = true; open(a); } });
    };
    window.addEventListener('message', function (ev) {
      var d = ev.data;
      if (ev.source !== window.parent || !d || typeof d.teAdmin !== 'string') return;
      if (d.teAdmin === 'init') {
        hostOrigin = ev.origin;
        if (d.theme && window.TEUI) TEUI.theme(d.theme);
        hostTokens(d.tokens);
        embedLang = d.lang || embedLang;
        embedOpen();
      } else if (d.teAdmin === 'theme' && d.theme && window.TEUI) {
        TEUI.theme(d.theme);
        hostTokens(d.tokens);
      } else if (d.teAdmin === 'locale' && embedded) {
        embedLang = d.lang || embedLang;
        embedOpen();
      } else if (d.teAdmin === 'refresh' && embedded) {
        post('refresh').then(function (a) { if (a && a.ok) load(a.data); });
      }
    });
    toHost('ready');
  }
  window.addEventListener('message', function (ev) {
    var d = ev.data || {};
    if (d.action === 'open') {
      open(d);
    } else if (d.action === 'close') {
      $('stage').classList.add('te-hidden');
      answerConfirm(false);
      state.busy = false;
      if (unEsc) { unEsc(); unEsc = null; }
    }
  });
  if (window.TEUI) TEUI.listen();

  $('ec-close').addEventListener('click', close);
  $('ec-ed-save').addEventListener('click', save);
  $('ec-ed-reset').addEventListener('click', reset);
  $('ec-confirm-no').addEventListener('click', function () { answerConfirm(false); });
  $('ec-confirm-yes').addEventListener('click', function () { answerConfirm(true); });
  document.querySelectorAll('[data-tab]').forEach(function (b) {
    b.addEventListener('click', function () { setTab(b.getAttribute('data-tab')); });
  });
  $('ec-search').addEventListener('input', function (e) { state.search[state.tab] = e.target.value; state.shown = PAGE; renderList(); });
  ['ec-category', 'ec-resource', 'ec-origin'].forEach(function (id) {
    $(id).addEventListener('change', function (e) {
      state[id === 'ec-category' ? 'category' : id === 'ec-resource' ? 'resource' : 'origin'] = e.target.value;
      state.shown = PAGE; renderList();
    });
  });
  $('ec-list').addEventListener('scroll', function (e) {
    var box = e.target;
    if (box.scrollTop + box.clientHeight >= box.scrollHeight - 120 && state.shown < visible().length) {
      state.shown += PAGE; renderList();
    }
  });
  // embedded, te_staff holds the window; the ready signal belongs to this resource's own ui_page only
  if (!EMBED) TEUI.ready();
})();
