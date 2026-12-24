/* ---------------------------------------------------------------------------
   Inspection at the yard: the buyer goes over the vehicle and names his price. Paid only on
   "Hand over".
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEC = global.TEC;
  var esc = TEC.esc;

  var root, data, sending;

  function delta(n) {
    if (!n) return '<span class="tec-check__delta">±0 %</span>';
    return '<span class="tec-check__delta te-num' + (n < 0 ? ' is-neg' : '') + '">' + (n > 0 ? '+' : '−') + Math.abs(n) + ' %</span>';
  }

  function render() {
    var wasIn = root.firstChild && root.firstChild.classList && root.firstChild.classList.contains('te-enter--in');

    var lines = (data.lines || []).map(function (l) {
      return '<div class="tec-check"><span class="tec-check__label">' + esc(l.label) + '</span>' +
        '<span class="tec-check__value te-num">' + esc(l.value) + '</span>' + delta(l.delta) + '</div>';
    }).join('');

    root.innerHTML = '<div class="te-panel tec-panel--yard' + (wasIn ? ' te-enter te-enter--in' : '') + '">' +
      TEC.masthead({ icon: 'wrench', title: TEC.t('ui_inspection'), sub: data.yard || '' }) +
      '<div class="tec-section"><span class="te-label">' + esc(data.colour) + ' · ' + esc(data.plate) + '</span>' +
      '<div class="te-h2">' + esc(data.vehicle) + '</div></div>' +
      '<div class="tec-section">' +
      '<div class="tec-check"><span class="tec-check__label">' + TEC.t('ui_base_price') + '</span><span class="tec-check__value te-num">' + TEC.money(data.base) + '</span>' +
      '<span class="tec-check__delta"></span></div>' + lines +
      '<div class="tec-sum"><span class="te-label">' + TEC.t('ui_offer') + ' · ' + data.percent + ' %</span>' +
      '<span class="tec-sum__value te-num">' + TEC.money(data.pay) + '</span></div>' +
      '<div class="te-meta">' + esc(TEC.accountLabel(data.account)) + ' · ' + TEC.t('ui_rep_gain', data.gain) + '</div></div>' +
      '<div class="tec-foot"><button type="button" class="te-btn te-btn--ghost" data-close><span>' + TEC.t('ui_not_now') + '</span></button>' +
      '<button type="button" class="te-btn te-btn--primary" data-accept' + (sending ? ' disabled' : '') + '><span>' + TEC.t('ui_hand_over') + '</span></button></div>' +
      '</div>';

    TEC.refresh();
  }

  function onClick(ev) {
    if (!ev.target.closest('[data-accept]') || sending) return;

    sending = true;
    render();

    TEC.call('yard:accept', {}).then(function (answer) {
      sending = false;
      if (!TEC.report(answer) && root.firstChild) render();
    });
  }

  TEC.views.yard = {
    mount: function (el, d) {
      root = el; data = d; sending = false;
      root.addEventListener('click', onClick);
      render();
    },
    update: function (d) { data = d; render(); },
    unmount: function () { root.removeEventListener('click', onClick); }
  };
})(window);
