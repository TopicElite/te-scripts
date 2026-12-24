/* Workbench window of te_crafting. Shows what the server sent and asks it for every action; it never decides
   what may be crafted. In a browser without FiveM a small sample stands in for the server. */
(function (global) {
  'use strict';

  var TEUI = global.TEUI;
  var TEIcons = global.TEIcons;
  var $ = function (id) { return document.getElementById(id); };

  var texts = {};
  var view = null;          // data of the open workbench
  var queue = { orders: [], limits: { active: 0, total: 0 } };
  var received = 0;         // Date.now() when the queue arrived; remaining counts down from there
  var pick = { category: null, recipe: null, variant: null, runs: 1, search: '' };
  var timer = null;
  var busy = false;
  var unEsc = null;

  function resource() { return global.GetParentResourceName ? global.GetParentResourceName() : 'te_crafting'; }
  function isBrowser() { return !global.invokeNative; }

  function post(name, data) {
    if (isBrowser()) return Promise.resolve({ ok: true, data: view });
    return fetch('https://' + resource() + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); }).catch(function () { return { ok: false }; });
  }

  /* Text by key; %s / %d are filled in order, like string.format on the Lua side. */
  function t(key) {
    var args = Array.prototype.slice.call(arguments, 1);
    var text = texts[key] || key;
    return text.replace(/%[sd]/g, function () { return args.length ? String(args.shift()) : ''; });
  }

  var esc = function (value) {
    return String(value == null ? '' : value).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  };
  var num = function (n) { return TEUI.fmt.number(Math.round(Number(n) || 0), { decimals: 0 }); };

  function clock(seconds) {
    seconds = Math.max(0, Math.floor(seconds));
    var h = Math.floor(seconds / 3600), m = Math.floor((seconds % 3600) / 60), s = seconds % 60;
    var pad = function (v) { return (v < 10 ? '0' : '') + v; };
    return (h > 0 ? h + ':' + pad(m) : pad(m)) + ':' + pad(s);
  }

  var picture = global.ItemPicture.html;

  // Capture: the error of an <img> does not bubble. One listener covers every picture of the window.
  document.addEventListener('error', function (e) {
    var img = e.target;
    if (!img || img.tagName !== 'IMG' || !img.hasAttribute('data-picture')) return;
    var box = img.parentNode;
    global.ItemPicture.failed(img.getAttribute('data-picture'));
    img.outerHTML = global.ItemPicture.placeholder();
    if (box) TEIcons.mount(box);
  }, true);

  function applyTexts(root) {
    root.querySelectorAll('[data-t]').forEach(function (el) { el.textContent = t(el.getAttribute('data-t')); });
    root.querySelectorAll('[data-t-attr]').forEach(function (el) {
      el.getAttribute('data-t-attr').split(';').forEach(function (pair) {
        var parts = pair.split(':');
        if (parts.length === 2) el.setAttribute(parts[0], t(parts[1]));
      });
    });
  }

  // ---- data helpers ----

  function recipes() { return (view && view.recipes) || []; }
  function recipe() {
    var list = recipes();
    for (var i = 0; i < list.length; i++) if (list[i].id === pick.recipe) return list[i];
    return null;
  }
  function variant(r) {
    for (var i = 0; i < r.variants.length; i++) if (r.variants[i].id === pick.variant) return r.variants[i];
    return r.variants[0];
  }
  function left(order) {
    if (order.status !== 'running' || order.paused) return order.remaining;
    return order.remaining - (Date.now() - received) / 1000;
  }

  // ---- render ----

  function renderHead() {
    $('tcr-title').textContent = view.bench.label;
    $('tcr-sub').textContent = view.bench.background ? t('ui.background')
      : view.bench.time === 'offline' ? t('ui.offline_hint') : t('ui.paused_hint');
    var active = 0;
    queue.orders.forEach(function (o) { if (o.status !== 'done') active++; });
    $('tcr-slots').textContent = num(active) + ' / ' + num(queue.limits.active);
  }

  function renderTabs() {
    $('tcr-tabs').innerHTML = view.categories.map(function (c) {
      var count = recipes().filter(function (r) { return r.category === c.id; }).length;
      var on = c.id === pick.category;
      return '<button type="button" class="te-tab" role="tab" data-cat="' + esc(c.id) + '" aria-selected="' + on + '"' +
        (on ? '' : ' tabindex="-1"') + '>' + esc(c.label) + '<span class="te-tab__count">' + num(count) + '</span></button>';
    }).join('');
  }

  function renderList() {
    var term = pick.search.toLowerCase();
    var list = recipes().filter(function (r) {
      if (term) return r.label.toLowerCase().indexOf(term) !== -1;
      return r.category === pick.category;
    });
    if (!list.length) {
      $('tcr-recipes').innerHTML = '<div class="te-empty"><div class="te-empty__text">' + esc(t('ui.no_results')) + '</div></div>';
      return;
    }
    $('tcr-recipes').innerHTML = list.map(function (r) {
      var on = r.id === pick.recipe;
      return '<div class="te-item' + (on ? ' is-selected' : '') + '" role="option" tabindex="0" aria-selected="' + on +
        '" data-recipe="' + esc(r.id) + '"><span class="tcr-thumb">' + picture(r.image) + '</span>' +
        '<div class="te-item__main"><div class="te-item__title">' + esc(r.label) + '</div>' +
        '<div class="te-item__sub">' + esc(t('ui.can_make', num(r.maxRuns))) + '</div></div></div>';
    }).join('');
  }

  function renderDetail() {
    var r = recipe();
    if (!r) { $('tcr-detail').innerHTML = ''; return; }
    var v = variant(r);
    var runs = pick.runs;
    var variants = r.variants.length > 1 ? '<div class="tcr-section"><span class="te-label">' + esc(t('ui.variant')) +
      '</span><div class="te-segment">' + r.variants.map(function (x) {
        return '<button type="button" data-variant="' + esc(x.id) + '" class="' + (x.id === v.id ? 'is-active' : '') + '">' +
          esc(x.label) + '</button>';
      }).join('') + '</div></div>' : '';
    var ingredients = r.ingredients.map(function (ing) {
      var need = ing.tool ? 1 : ing.count * runs;
      var missing = ing.have < need;
      return '<div class="te-req' + (missing ? ' te-req--missing' : '') + '"><span class="te-req__icon">' +
        picture(ing.image) + '</span><span>' + esc(ing.label) + (ing.tool ? ' <span class="te-meta">· ' + esc(t('ui.tool')) + '</span>' : '') +
        '</span><span class="te-req__count">' + num(ing.have) + ' / ' + num(need) + '</span></div>';
    }).join('');
    var can = r.maxRuns >= runs && runs >= r.min;
    $('tcr-detail').innerHTML =
      '<div class="tcr-result"><div class="te-tile__art">' + picture(v.image || r.image) + '</div><div>' +
      '<span class="te-label">' + esc(t('ui.result')) + '</span><div class="te-h1">' + esc(v.label) + '</div>' +
      '<div class="te-meta">' + num(v.count) + ' × ' + esc(t('ui.per_run')) + ' · ' + clock(v.duration) +
      (r.chance < 100 ? ' · ' + esc(t('ui.chance')) + ' ' + num(r.chance) + ' %' : '') + '</div></div></div>' +
      variants +
      '<div class="tcr-section"><span class="te-label">' + esc(t('ui.ingredients')) + '</span>' + ingredients + '</div>' +
      '<div class="tcr-order"><span class="te-label">' + esc(t('ui.runs')) + '</span>' +
      '<div class="te-stepper"><button type="button" data-step="-1" aria-label="' + esc(t('ui.less')) + '"><span data-icon="minus"></span></button>' +
      '<span class="te-stepper__value" aria-live="polite">' + num(runs) + '</span>' +
      '<button type="button" data-step="1" aria-label="' + esc(t('ui.more')) + '"><span data-icon="plus"></span></button></div>' +
      '<button type="button" class="te-btn te-btn--ghost te-btn--sm" data-max>' + esc(t('ui.max')) + '</button>' +
      '<span class="te-meta">' + esc(t('ui.total_time')) + ' <span class="te-num">' + clock(v.duration * runs) + '</span> · ' +
      num(v.count * runs) + ' ×</span><span class="te-spacer"></span>' +
      '<button type="button" class="te-btn te-btn--primary" data-craft' + (can && !busy ? '' : ' disabled') + '>' +
      esc(t('ui.craft')) + '</button></div>';
  }

  function renderQueue() {
    var orders = queue.orders || [];
    if (!orders.length) {
      $('tcr-queue').innerHTML = '<div class="te-empty"><div class="te-empty__text">' + esc(t('ui.empty_queue')) + '</div></div>';
      return;
    }
    $('tcr-queue').innerHTML = orders.map(function (o) {
      var here = view && o.bench === view.bench.id;
      var head = '<div class="tcr-job__row"><span class="tcr-thumb">' + picture(o.image) + '</span><div class="te-item__main">' +
        '<div class="te-item__title">' + esc(o.label) + ' ×' + num(o.amount) + '</div>' +
        '<div class="te-item__sub">' + esc(here ? '' : t('ui.elsewhere', o.benchLabel || o.bench)) + '</div></div>';
      if (o.status === 'done') {
        return '<div class="tcr-job">' + head + ((here || o.collectAnywhere) && o.amount > 0
          ? '<button type="button" class="te-btn te-btn--secondary te-btn--sm" data-collect="' + o.id + '">' + esc(t('ui.collect')) + '</button>'
          : '<span class="te-status te-status--ok"><span class="te-status__dot"></span>' + esc(t('ui.done')) + '</span>') + '</div>' +
          (o.failed > 0 ? '<span class="te-meta">' + esc(t('ui.failed_runs', num(o.failed))) + '</span>' : '') + '</div>';
      }
      if (o.status === 'running') {
        var rest = left(o);
        var share = o.total > 0 ? Math.min(100, Math.max(0, (1 - rest / o.total) * 100)) : 100;
        return '<div class="tcr-job">' + head + '</div><div class="te-progress' + (o.paused ? '' : ' te-progress--running') +
          '" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow="' + Math.round(share) + '">' +
          '<div class="te-progress__head"><span class="te-meta">' + esc(o.paused ? t('ui.paused') : t('ui.running')) + '</span>' +
          '<span class="te-progress__time" data-left="' + o.id + '">' + clock(rest) + '</span></div>' +
          '<div class="te-progress__track"><div class="te-progress__fill" data-fill="' + o.id + '" style="width:' + share.toFixed(1) + '%"></div></div></div></div>';
      }
      return '<div class="tcr-job">' + head + '<span class="te-status te-status--info"><span class="te-status__dot"></span>' +
        esc(t('ui.waiting')) + '</span></div></div>';
    }).join('');
  }

  function render() {
    if (!view) return;
    renderHead();
    renderTabs();
    renderList();
    renderDetail();
    renderQueue();
    TEIcons.mount($('app'));
  }

  /* Only the clock changes every second; the rest stays as it is. */
  function tickClock() {
    (queue.orders || []).forEach(function (o) {
      if (o.status !== 'running' || o.paused) return;
      var rest = left(o);
      var label = document.querySelector('[data-left="' + o.id + '"]');
      var fill = document.querySelector('[data-fill="' + o.id + '"]');
      if (label) label.textContent = clock(rest);
      if (fill && o.total > 0) fill.style.width = Math.min(100, Math.max(0, (1 - rest / o.total) * 100)).toFixed(1) + '%';
    });
  }

  // ---- state changes ----

  function choose(recipeId) {
    var r = null;
    recipes().forEach(function (x) { if (x.id === recipeId) r = x; });
    if (!r) return;
    pick.recipe = r.id;
    pick.variant = r.variants[0].id;
    pick.runs = Math.max(r.min, Math.min(r.max, Math.max(1, Math.min(r.maxRuns, 1))));
  }

  function load(data) {
    view = data;
    if (data.queue) setQueue(data.queue);
    var cats = data.categories || [];
    if (!cats.some(function (c) { return c.id === pick.category; })) pick.category = cats.length ? cats[0].id : null;
    if (!recipe()) {
      var first = recipes().filter(function (r) { return r.category === pick.category; })[0];
      if (first) choose(first.id);
    } else {
      var r = recipe();
      pick.runs = Math.max(r.min, Math.min(r.max, pick.runs));
    }
    render();
  }

  function setQueue(state) {
    queue = state || { orders: [], limits: { active: 0, total: 0 } };
    received = Date.now();
  }

  function open(msg) {
    texts = msg.texts || {};
    document.documentElement.lang = msg.locale || 'en';
    applyTexts(document);
    pick = { category: null, recipe: null, variant: null, runs: 1, search: '' };
    $('tcr-search').value = '';
    global.ItemPicture.reset();
    load(msg.data);
    $('app').classList.remove('te-hidden');
    TEUI.mesh.refresh();
    clearInterval(timer);
    timer = setInterval(tickClock, 1000);
    if (unEsc) unEsc();
    unEsc = TEUI.esc(close);
  }

  function hide() {
    $('app').classList.add('te-hidden');
    clearInterval(timer);
    timer = null;
    if (unEsc) { unEsc(); unEsc = null; }
    view = null;
  }

  function close() {
    if (!view) return;
    hide();
    post('close');
  }

  function answer(res) {
    busy = false;
    if (res && res.ok && res.data) load(res.data); else if (view) render();
  }

  // ---- events ----

  document.addEventListener('click', function (e) {
    var el = e.target.closest('button, [data-recipe]');
    if (!el || !view) return;
    if (el.id === 'tcr-close') return close();
    if (el.dataset.cat) { pick.category = el.dataset.cat; pick.search = ''; $('tcr-search').value = '';
      var first = recipes().filter(function (r) { return r.category === pick.category; })[0];
      if (first) choose(first.id);
      return render(); }
    if (el.dataset.recipe) { choose(el.dataset.recipe); return render(); }
    var r = recipe();
    if (el.dataset.variant) { pick.variant = el.dataset.variant; return render(); }
    if (el.dataset.step && r) { pick.runs = Math.max(r.min, Math.min(r.max, pick.runs + Number(el.dataset.step))); return render(); }
    if (el.hasAttribute('data-max') && r) { pick.runs = Math.max(r.min, Math.min(r.max, r.maxRuns)); return render(); }
    if (el.hasAttribute('data-craft') && r && !busy) {
      busy = true;
      renderDetail();
      return post('craft', { recipe: r.id, variant: variant(r).id, runs: pick.runs }).then(answer);
    }
    if (el.dataset.collect && !busy) {
      busy = true;
      return post('collect', { order: Number(el.dataset.collect) }).then(answer);
    }
  });

  document.addEventListener('keydown', function (e) {
    var item = e.target.closest && e.target.closest('[data-recipe]');
    if (item && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); choose(item.dataset.recipe); render(); }
  });

  $('tcr-search').addEventListener('input', function (e) {
    pick.search = e.target.value.trim();
    renderList();
    TEIcons.mount($('tcr-recipes'));
  });

  global.addEventListener('message', function (event) {
    var msg = event.data || {};
    if (msg.action === 'open') open(msg);
    else if (msg.action === 'close') hide();
    else if (msg.action === 'queue') { setQueue(msg.queue); if (view) { renderHead(); renderQueue(); TEIcons.mount($('tcr-queue')); } }
  });

  TEUI.listen();
  TEUI.ready();

  if (isBrowser()) {
    open({
      locale: 'en',
      texts: {},
      data: {
        bench: { id: 'sample', label: 'Snack counter', background: false },
        categories: [{ id: 'food', label: 'Food' }],
        recipes: [{
          id: 'sandwich', category: 'food', label: 'Sandwich', min: 1, max: 10, chance: 100, maxRuns: 3,
          variants: [{ id: 'single', label: 'Sandwich', count: 1, duration: 5 }, { id: 'double', label: 'Two sandwiches', count: 2, duration: 9 }],
          ingredients: [{ item: 'bread', label: 'Bread', count: 1, have: 3 }, { item: 'knife', label: 'Knife', count: 0, tool: true, have: 1 }]
        }],
        queue: { limits: { active: 5, total: 10 }, orders: [
          { id: 1, bench: 'sample', label: 'Sandwich', amount: 2, status: 'running', remaining: 40, total: 60, paused: false },
          { id: 2, bench: 'sample', label: 'Sandwich', amount: 1, status: 'done', failed: 0 }
        ] }
      }
    });
  }
})(window);
