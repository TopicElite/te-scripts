/* ---------------------------------------------------------------------------
   Buyer: counts what lies in the pockets and in the trunk and buys everything
   at once. There is no single selection, he only takes the whole load.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEH = global.TEH;
  var esc = TEH.esc;

  var root, data, sending;

  function where(r) {
    var parts = [];
    if (r.pocket) parts.push(r.pocket + TEH.t('ui_pre_on_you'));
    if (r.trunk) parts.push(r.trunk + TEH.t('ui_pre_in_the_trunk'));
    return parts.join(' · ') + ' · ' + TEH.money(r.price) + TEH.t('ui_pre_per_piece');
  }

  function render() {
    var wasIn = root.firstChild && root.firstChild.classList && root.firstChild.classList.contains('te-enter--in');
    var rows = data.rows || [];

    var body = rows.length
      ? rows.map(function (r) {
          return '<div class="teh-row"><div class="teh-row__main"><div class="te-row-title">' + esc(r.label) + '</div>' +
            '<div class="te-meta te-num">' + esc(where(r)) + '</div></div>' +
            '<span class="teh-row__sum te-num">' + TEH.money(r.sum) + '</span></div>';
        }).join('') +
        '<div class="teh-sum"><span class="te-label">' + TEH.t('ui_for_everything') + '</span><span class="teh-sum__value te-num">' + TEH.money(data.total) + '</span></div>'
      : '<div class="te-empty"><span data-icon="box"></span><div class="te-empty__title">' + TEH.t('ui_nothing_on_you') + '</div>' +
        '<div class="te-empty__text">' + TEH.t('ui_he_buys_goods_from_humane_labs_what_lies') + '</div></div>';

    root.innerHTML = '<div class="te-panel teh-panel--buyer' + (wasIn ? ' te-enter te-enter--in' : '') + '">' +
      TEH.masthead({ icon: 'coin', title: TEH.t('ui_buyer'), sub: data.trunk ? TEH.t('ui_trunk_counts_too') : TEH.t('ui_only_what_you_carry') }) +
      '<div class="teh-section">' + body + '</div>' +
      '<div class="teh-foot"><span class="te-meta">' + TEH.t('ui_paid_in_') + esc(TEH.accountLabel(data.account)) + '.</span>' +
      '<button type="button" class="te-btn te-btn--ghost" data-close><span>' + TEH.t('ui_close') + '</span></button>' +
      '<button type="button" class="te-btn te-btn--primary" data-sell' + (rows.length && !sending ? '' : ' disabled') + '><span>' + TEH.t('ui_sell_everything') + '</span></button>' +
      '</div></div>';

    TEH.refresh();
  }

  function onClick(ev) {
    if (!ev.target.closest('[data-sell]') || sending) return;

    sending = true;
    render();

    TEH.call('buyer:sell', {}).then(function (answer) {
      sending = false;
      if (TEH.report(answer) && answer.rows) data = answer;
      if (root.firstChild) render();
    });
  }

  TEH.views.buyer = {
    mount: function (el, d) {
      root = el; data = d; sending = false;
      root.addEventListener('click', onClick);
      render();
    },
    update: function (d) { data = d; render(); },
    unmount: function () { root.removeEventListener('click', onClick); }
  };
})(window);
