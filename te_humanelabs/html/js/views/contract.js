/* ---------------------------------------------------------------------------
   Contact: sells access to Humane Labs. Shows whether something is possible right now,
   the three ways in and the down payment.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEH = global.TEH;
  var esc = TEH.esc;

  var root, data, sending;

  // built on every render: the texts arrive after this file has run
  function waysIn() {
    return [
      { label: TEH.t('ui_quiet_2'), name: TEH.t('ui_keycard'), text: TEH.t('ui_take_it_from_an_employee_on_a_break_swip') },
      { label: TEH.t('ui_risky'), name: TEH.t('ui_ventilation_shaft'), text: TEH.t('ui_open_the_grille_with_the_bolt_cutter_eve') },
      { label: TEH.t('ui_loud'), name: TEH.t('ui_roller_door'), text: TEH.t('ui_drill_the_motor_after_that_everybody_kno') }
    ];
  }

  function statusLine() {
    if (data.status === 'open') return TEH.status(TEH.t('ui_access_available'));
    if (data.status === 'mine') return TEH.status(TEH.t('ui_your_access_is_running'));
    if (data.status === 'cooldown') return TEH.status(TEH.t('ui_locked'), 'alert');
    if (data.status === 'units') return TEH.status(TEH.t('ui_too_quiet'), 'warn');
    return TEH.status(TEH.t('ui_taken'), 'warn');
  }

  function render() {
    var wasIn = root.firstChild && root.firstChild.classList && root.firstChild.classList.contains('te-enter--in');
    var ways = waysIn().map(function (w) {
      return '<div class="teh-way"><span class="te-label">' + esc(w.label) + '</span>' +
        '<div class="teh-way__name">' + esc(w.name) + '</div><div class="te-meta">' + esc(w.text) + '</div></div>';
    }).join('');

    var info = data.status === 'mine' && data.left != null
      ? TEH.t('ui_still_') + Math.ceil(data.left / 60) + TEH.t('ui_pre_minutes_to_break_in')
      : data.note || (TEH.t('ui_after_paying_you_have_') + data.window + TEH.t('ui_pre_minutes_after_that_the_down_payment_is_g'));

    var canBuy = data.status === 'open' && data.balance >= data.fee && !sending;

    root.innerHTML = '<div class="te-panel teh-panel--contract' + (wasIn ? ' te-enter te-enter--in' : '') + '">' +
      TEH.masthead({
        icon: 'shield', title: TEH.t('ui_humane_labs'), sub: TEH.t('ui_access_to_the_research_lab'),
        ctx: [{ label: TEH.accountLabel(data.account), value: TEH.money(data.balance), num: true }]
      }) +
      '<div class="teh-section">' + statusLine() +
      '<p class="teh-lead">' + TEH.t('ui_crates_of_research_goods_lockers_full_of_') +
      TEH.t('ui_the_longer_you_stay_and_the_more_you_tou') + '</p>' +
      '<div class="teh-ways">' + ways + '</div></div>' +
      '<div class="teh-foot"><span class="te-meta">' + esc(info) + '</span>' +
      '<button type="button" class="te-btn te-btn--ghost" data-close><span>' + TEH.t('ui_close') + '</span></button>' +
      (data.status === 'open'
        ? '<button type="button" class="te-btn te-btn--primary" data-buy' + (canBuy ? '' : ' disabled') + '><span>' +
          (data.balance >= data.fee ? TEH.t('ui_buy_') + TEH.money(data.fee) : TEH.t('ui_not_enough_') + esc(TEH.accountLabel(data.account))) +
          '</span></button>'
        : '') +
      '</div></div>';

    TEH.refresh();
  }

  function onClick(ev) {
    if (!ev.target.closest('[data-buy]') || sending) return;

    sending = true;
    render();

    TEH.call('contract:buy', {}).then(function (answer) {
      sending = false;
      if (TEH.report(answer) && answer.status) data = answer;
      if (root.firstChild) render();
    });
  }

  TEH.views.contract = {
    mount: function (el, d) {
      root = el; data = d; sending = false;
      root.addEventListener('click', onClick);
      render();
    },
    update: function (d) { data = d; render(); },
    unmount: function () { root.removeEventListener('click', onClick); }
  };
})(window);
