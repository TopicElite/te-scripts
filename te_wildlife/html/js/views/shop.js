/* ---------------------------------------------------------------------------
   Game dealer. Three tabs:
     Equipment       tiles with stepper, the basket with the one primary button on the right
     Sell game       tiles with stepper, the payout on the right
     Licenses        the own licenses
   The fence (data.fence) uses the same view, only with the sell tab and
   the payout in dirty money.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEW = global.TEW;
  var esc = TEW.esc;

  var root, data, tab, cart, sell, account, sending;

  function equipmentItem(item) {
    for (var i = 0; i < data.equipment.length; i++) if (data.equipment[i].item === item) return data.equipment[i];
    return null;
  }

  function sellItem(item) {
    var list = data.sellable || [];
    for (var i = 0; i < list.length; i++) if (list[i].item === item) return list[i];
    return null;
  }

  function balance(acc) {
    var list = data.payments || [];
    for (var i = 0; i < list.length; i++) if (list[i].account === acc) return list[i].balance;
    return 0;
  }

  /* ---------------- Equipment ---------------- */

  function cartTotal() {
    var total = 0;
    Object.keys(cart).forEach(function (item) {
      var e = equipmentItem(item);
      if (e) total += e.price * cart[item];
    });
    return total;
  }

  function tile(e) {
    var qty = cart[e.item] || 0;
    var note = e.locked ? (e.needs + TEW.t('ui_pre_needed')) : (TEW.t('ui_at_most_') + e.max + TEW.t('ui_pre_at_once'));
    var foot = e.locked
      ? '<span class="te-meta">' + esc(e.hint || '') + '</span>'
      : '<span class="te-meta te-num">' + (qty > 0 ? TEW.money(e.price * qty) : '') + '</span>' + TEW.stepper(e.item, qty);

    return '<article class="te-tile' + (qty > 0 ? ' is-selected' : '') + (e.locked ? ' is-locked' : '') + '">' +
      '<div class="te-tile__art"><span class="te-tile__price te-num">' + TEW.money(e.price) + '</span>' +
      TEW.itemImage(data.images, e.item, e.locked ? 'lock' : 'box') + '</div>' +
      '<div class="te-tile__body"><span class="te-tile__name">' + esc(e.label) + '</span>' +
      '<span class="te-tile__note">' + esc(note) + '</span>' +
      '<div class="te-tile__foot tew-tile-foot">' + foot + '</div></div></article>';
  }

  function cartAside() {
    var lines = Object.keys(cart).filter(function (k) { return cart[k] > 0; }).map(function (item) {
      var e = equipmentItem(item);
      return '<div class="te-item tew-item--static">' +
        '<span class="te-item__icon">' + TEW.itemImage(data.images, item, 'box') + '</span><div class="te-item__main">' +
        '<div class="te-item__title">' + esc(e.label) + '</div>' +
        '<div class="te-item__sub te-num">' + cart[item] + ' × ' + TEW.money(e.price) + '</div></div>' +
        '<span class="te-item__figure">' + TEW.num(e.price * cart[item]) + '</span></div>';
    }).join('');

    var count = Object.keys(cart).reduce(function (n, k) { return n + (cart[k] > 0 ? 1 : 0); }, 0);
    var total = cartTotal();
    var payments = (data.payments || []).map(function (p) {
      return '<button type="button" data-account="' + esc(p.account) + '" class="' + (p.account === account ? 'is-active' : '') + '">' +
        esc(TEW.accountLabel(p.account)) + '</button>';
    }).join('');

    var short = total > 0 && balance(account) < total;

    return '<aside class="te-sidebar tew-aside" data-te-mesh data-mesh-density="1.6">' +
      '<div class="te-sidebar__head"><span class="te-label">' + TEW.t('ui_basket') + '</span>' +
      '<span class="te-sidebar__count">' + count + TEW.t('ui_pre_items') + '</span></div>' +
      (lines || '<div class="te-empty"><span data-icon="box"></span><div class="te-empty__title">' + TEW.t('ui_nothing_selected_yet') + '</div>' +
        '<div class="te-empty__text">' + TEW.t('ui_the_plus_on_a_tile_puts_equipment_into_t') + '</div></div>') +
      '<div class="te-spacer"></div>' +
      '<div class="tew-aside__foot">' +
      '<div class="tew-line"><span class="te-meta">' + esc(TEW.accountLabel(account)) + '</span>' +
      '<span class="te-meta te-num">' + TEW.money(balance(account)) + '</span></div>' +
      '<div class="tew-sum"><span class="te-label">' + TEW.t('ui_to_pay') + '</span><span class="tew-sum__value te-num">' + TEW.money(total) + '</span></div>' +
      '<div class="te-segment tew-full">' + payments + '</div>' +
      '<button type="button" class="te-btn te-btn--primary te-btn--block" data-buy' + (total <= 0 || short || sending ? ' disabled' : '') + '>' +
      '<span>' + (short ? TEW.t('ui_not_enough_') + esc(TEW.accountLabel(account)) : TEW.t('ui_buy')) + '</span></button>' +
      '</div></aside>';
  }

  function equipmentView() {
    return '<div class="te-panel__content">' + tabs() +
      '<div class="tew-bar"><span class="te-meta">' + TEW.t(data.equipment.some(function (e) { return e.needs; }) ? 'ui_only_with_a_valid_hunting_license_huntin' : 'ui_hunting_only_with_the_musket') + '</span></div>' +
      '<div class="te-rail"></div>' +
      '<div class="te-tiles">' + data.equipment.map(tile).join('') + '</div></div>' + cartAside();
  }

  /* ---------------- Sell game ---------------- */

  function sellTotal() {
    var total = 0;
    Object.keys(sell).forEach(function (item) {
      var s = sellItem(item);
      if (s) total += s.price * sell[item];
    });
    return total;
  }

  /* Tile like the equipment: amount on the left, counter on the right in the footer, so
     the counter does not move with the width of the amount. */
  function sellTile(s) {
    var qty = sell[s.item] || 0;

    return '<article class="te-tile' + (qty > 0 ? ' is-selected' : '') + '">' +
      '<div class="te-tile__art"><span class="te-tile__price te-num">' + TEW.money(s.price) + '</span>' +
      TEW.itemImage(data.images, s.item, 'paw') + '</div>' +
      '<div class="te-tile__body"><span class="te-tile__name">' + esc(s.label) + '</span>' +
      '<span class="te-tile__note te-num">' + s.count + TEW.t('ui_pre_on_you') + (s.poached ? TEW.t('ui_pre_protected_species') : '') + '</span>' +
      '<div class="te-tile__foot tew-tile-foot">' +
      '<span class="te-meta te-num">' + (qty > 0 ? TEW.money(s.price * qty) : '') + '</span>' + TEW.stepper(s.item, qty) +
      '</div></div></article>';
  }

  /* Right column like the basket: what is sold, then the payout. */
  function sellAside() {
    var chosen = Object.keys(sell).filter(function (k) { return sell[k] > 0; });
    var lines = chosen.map(function (item) {
      var s = sellItem(item);
      return '<div class="te-item tew-item--static">' +
        '<span class="te-item__icon">' + TEW.itemImage(data.images, item, 'paw') + '</span><div class="te-item__main">' +
        '<div class="te-item__title">' + esc(s.label) + '</div>' +
        '<div class="te-item__sub te-num">' + sell[item] + ' × ' + TEW.money(s.price) + '</div></div>' +
        '<span class="te-item__figure">' + TEW.num(s.price * sell[item]) + '</span></div>';
    }).join('');

    var account = data.fence ? 'black' : 'cash';
    var total = sellTotal();

    return '<aside class="te-sidebar tew-aside" data-te-mesh data-mesh-density="1.6">' +
      '<div class="te-sidebar__head"><span class="te-label">' + TEW.t('ui_buying') + '</span>' +
      '<span class="te-sidebar__count">' + chosen.length + TEW.t('ui_pre_items') + '</span></div>' +
      (lines || '<div class="te-empty"><span data-icon="paw"></span><div class="te-empty__title">' + TEW.t('ui_nothing_selected_yet') + '</div>' +
        '<div class="te-empty__text">' + TEW.t('ui_the_plus_on_a_tile_puts_goods_up_for_sal') + '</div></div>') +
      '<div class="te-spacer"></div>' +
      '<div class="tew-aside__foot">' +
      '<div class="tew-line"><span class="te-meta">' + TEW.t('ui_paid_out_in') + '</span>' +
      '<span class="te-meta">' + esc(TEW.accountLabel(account)) + '</span></div>' +
      '<div class="tew-sum"><span class="te-label">' + TEW.t('ui_payout') + '</span><span class="tew-sum__value te-num">' + TEW.money(total) + '</span></div>' +
      '<button type="button" class="te-btn te-btn--primary te-btn--block" data-sell' + (total <= 0 || sending ? ' disabled' : '') + '>' +
      '<span>' + TEW.t('ui_sell') + '</span></button>' +
      '</div></aside>';
  }

  function sellView() {
    var list = data.sellable || [];
    var body = list.length
      ? '<div class="te-tiles">' + list.map(sellTile).join('') + '</div>'
      : '<div class="te-empty"><span data-icon="paw"></span><div class="te-empty__title">' + TEW.t('ui_you_carry_no_game') + '</div>' +
        '<div class="te-empty__text">' + TEW.t('ui_meat_furs_and_hides_from_hunting_show_up') + '</div></div>';

    return '<div class="te-panel__content">' + tabs() +
      '<div class="tew-bar tew-bar--split"><span class="te-meta">' +
      (data.fence
        ? TEW.t('ui_paid_out_in_dirty_money_he_pays_more_for')
        : TEW.t('ui_paid_out_in_cash_the_dealer_does_not_tak')) + '</span>' +
      (list.length ? '<div class="te-spacer"></div><button type="button" class="te-btn te-btn--ghost te-btn--sm" data-sell-all><span>' + TEW.t('ui_select_all') + '</span></button>' : '') +
      '</div><div class="te-rail"></div>' + body + '</div>' + sellAside();
  }

  /* ---------------- Licenses ---------------- */

  function licenseView() {
    var rows = (data.licenses || []).map(function (l) {
      var meta = TEW.licenseMeta(l, esc(l.hint || ''));
      return '<div class="tew-license"><div class="tew-license__main">' +
        '<div class="te-row-title">' + esc(l.label) + '</div><div class="te-meta">' + meta + '</div></div>' +
        TEW.licenseStatus(l) + '</div>';
    }).join('');

    return '<div class="te-panel__content">' + tabs() +
      '<div class="tew-section">' + rows + '</div></div>';
  }

  /* ---------------- Frame ---------------- */

  function tabs() {
    var list;
    if (data.fence) {
      list = [{ id: 'sell', label: TEW.t('ui_sell_goods'), count: (data.sellable || []).length }];
    } else {
      list = [{ id: 'equipment', label: TEW.t('ui_equipment') }];
      if (data.canSell) list.push({ id: 'sell', label: TEW.t('ui_sell_game'), count: (data.sellable || []).length });
      list.push({ id: 'licenses', label: TEW.t('ui_licenses') });
    }

    return '<nav class="te-tabs" role="tablist">' + list.map(function (t) {
      return '<button type="button" class="te-tab' + (t.id === tab ? ' is-active' : '') + '" role="tab" aria-selected="' + (t.id === tab) + '" data-tab="' + t.id + '">' +
        esc(t.label) + (t.count ? '<span class="te-tab__count">' + t.count + '</span>' : '') + '</button>';
    }).join('') + '</nav>';
  }

  function render() {
    var body = tab === 'sell' ? sellView() : tab === 'licenses' ? licenseView() : equipmentView();

    root.innerHTML = '<div class="te-panel tew-panel--shop' + (root.firstChild && root.firstChild.classList && root.firstChild.classList.contains('te-enter--in') ? ' te-enter te-enter--in' : '') + '">' +
      TEW.masthead({
        icon: 'paw', title: data.fence ? TEW.t('ui_fence') : TEW.t('ui_game_dealer'), sub: data.fence ? TEW.t('ui_buys_everything_asks_nothing') : TEW.t('ui_ranger_station'),
        ctx: (data.payments || []).map(function (p) { return { label: TEW.accountLabel(p.account), value: TEW.money(p.balance), num: true }; })
      }) +
      '<div class="te-panel__body">' + body + '</div></div>';

    TEW.refresh();
  }

  function adjust(map, key, step, max) {
    var next = Math.max(0, Math.min(max, (map[key] || 0) + step));
    if (next === 0) delete map[key]; else map[key] = next;
  }

  function onClick(ev) {
    var t = ev.target;

    var tabBtn = t.closest('[data-tab]');
    if (tabBtn) { tab = tabBtn.getAttribute('data-tab'); return render(); }

    var stepBtn = t.closest('[data-step]');
    if (stepBtn) {
      var key = stepBtn.closest('[data-stepper]').getAttribute('data-stepper');
      var step = Number(stepBtn.getAttribute('data-step'));
      if (tab === 'sell') {
        var s = sellItem(key);
        if (s) adjust(sell, key, step, s.count);
      } else {
        var e = equipmentItem(key);
        if (e && !e.locked) adjust(cart, key, step, e.max);
      }
      return render();
    }

    var acc = t.closest('[data-account]');
    if (acc) { account = acc.getAttribute('data-account'); return render(); }

    if (t.closest('[data-sell-all]')) {
      (data.sellable || []).forEach(function (s) { sell[s.item] = s.count; });
      return render();
    }

    if (t.closest('[data-buy]')) return submit('shop:buy', { cart: cart, account: account }, function () { cart = {}; });
    if (t.closest('[data-sell]')) return submit(data.fence ? 'fence:sell' : 'shop:sell', { items: sell }, function () { sell = {}; });
  }

  function submit(name, payload, done) {
    if (sending) return;
    sending = true;
    render();

    TEW.call(name, payload).then(function (answer) {
      sending = false;
      if (TEW.report(answer)) {
        done();
        data = Object.assign(data, answer);
      }
      render();
    });
  }

  TEW.views.shop = {
    mount: function (el, d) {
      root = el; data = d; tab = d.fence ? 'sell' : 'equipment'; cart = {}; sell = {}; sending = false;
      account = (d.payments && d.payments[0] && d.payments[0].account) || 'cash';
      root.addEventListener('click', onClick);
      render();
    },
    update: function (d) { data = d; render(); },
    unmount: function () { root.removeEventListener('click', onClick); }
  };
})(window);
