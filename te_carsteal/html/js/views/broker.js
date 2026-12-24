/* ---------------------------------------------------------------------------
   Order book at the broker.
     left    own reputation and the ladder of tiers
     right   the offers side by side, or the running order with cancelling
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEC = global.TEC;
  var esc = TEC.esc;

  var root, data, sending, confirmCancel;

  function minutes(seconds) {
    var m = Math.max(0, Math.ceil(seconds / 60));
    return m === 1 ? TEC.t('ui_minute') : TEC.t('ui_minutes', m);
  }

  function aside() {
    var r = data.reputation;
    var share = r.nextAt ? Math.min(100, Math.round((r.points - r.from) / (r.nextAt - r.from) * 100)) : 100;

    var ladder = data.tiers.map(function (t, i) {
      var idx = i + 1;
      var cls = idx === r.tier ? ' is-current' : idx < r.tier ? ' is-reached' : '';
      return '<div class="tec-ladder__step' + cls + '"><span>' + esc(t.label) + '</span>' +
        '<span class="te-num">' + (idx <= r.tier ? '<span data-icon="check"></span>' : TEC.num(t.from)) + '</span></div>';
    }).join('');

    return '<aside class="te-sidebar tec-aside" data-te-mesh data-mesh-density="1.6">' +
      '<div class="tec-rep"><span class="te-label">' + TEC.t('ui_your_rep') + '</span>' +
      '<div class="tec-rep__tier">' + esc(r.label) + '</div>' +
      '<div class="te-gauge"><div class="te-gauge__track"><div class="te-gauge__fill te-gauge__fill--ok" style="width:' + share + '%"></div></div></div>' +
      '<div class="te-meta te-num">' + (r.nextAt ? TEC.t('ui_rep_of', TEC.num(r.points), TEC.num(r.nextAt)) : TEC.t('ui_rep_max', TEC.num(r.points))) + '</div></div>' +
      '<div class="tec-ladder">' + ladder + '</div>' +
      '<div class="te-spacer"></div>' +
      '<div class="tec-rep"><dl class="te-kv">' +
      '<dt>' + TEC.t('ui_delivered') + '</dt><dd class="te-num">' + TEC.num(r.delivered) + '</dd>' +
      '<dt>' + TEC.t('ui_failed_orders') + '</dt><dd class="te-num">' + TEC.num(r.failed) + '</dd>' +
      '<dt>' + TEC.t('ui_earned') + '</dt><dd class="te-num">' + TEC.money(r.earned) + '</dd>' +
      '</dl></div></aside>';
  }

  function offer(o) {
    var locked = o.tier > data.reputation.tier;
    var fewCops = data.police < o.police;
    var why = locked ? TEC.t('ui_from_tier', esc(data.tiers[o.tier - 1].label))
      : fewCops ? TEC.t('ui_few_cops') : '';

    return '<article class="tec-offer' + (locked ? ' is-locked' : '') + '">' +
      '<div><span class="te-label">' + esc(data.tiers[o.tier - 1].label) + '</span>' +
      '<div class="tec-offer__name">' + esc(o.label) + '</div></div>' +
      '<dl class="te-kv"><dt>' + TEC.t('ui_paint') + '</dt><dd>' + esc(o.colour) + '</dd>' +
      '<dt>' + TEC.t('ui_tracker') + '</dt><dd>' + (o.rumour ? TEC.status(TEC.t('ui_suspected'), 'warn') : TEC.t('ui_nothing_known')) + '</dd></dl>' +
      '<div class="te-spacer"></div>' +
      '<div><span class="te-label">' + TEC.t('ui_up_to') + '</span><div class="tec-offer__pay te-num">' + TEC.money(o.pay) + '</div></div>' +
      '<button type="button" class="te-btn te-btn--primary te-btn--block" data-take="' + esc(o.id) + '"' +
      (locked || fewCops || sending ? ' disabled' : '') + '><span>' + (why || TEC.t('ui_accept')) + '</span></button>' +
      '</article>';
  }

  function offersView() {
    var list = data.offers || [];
    var body = list.length
      ? '<div class="tec-offers">' + list.map(offer).join('') + '</div>'
      : '<div class="te-empty"><span data-icon="car"></span><div class="te-empty__title">' + TEC.t('ui_empty_title') + '</div>' +
        '<div class="te-empty__text">' + TEC.t('ui_empty_text') + '</div></div>';

    return '<div class="tec-bar"><span class="te-meta">' + TEC.t('ui_paid_note', minutes(data.refreshIn)) + '</span></div><div class="te-rail"></div>' + body;
  }

  function runningView() {
    var o = data.order;
    var stage = o.stage === 'hunt' ? TEC.t('ui_stage_hunt') : TEC.t('ui_stage_taken');
    var button = confirmCancel
      ? '<button type="button" class="te-btn te-btn--danger" data-cancel' + (sending ? ' disabled' : '') + '><span>' + TEC.t('ui_cancel_confirm') + '</span></button>'
      : '<button type="button" class="te-btn te-btn--secondary" data-ask-cancel><span>' + TEC.t('ui_cancel') + '</span></button>';

    return '<div class="tec-running"><div class="tec-running__main">' +
      '<span class="te-label">' + TEC.t('ui_running') + '</span><div class="te-h2">' + esc(o.label) + '</div>' +
      '<div class="te-meta">' + stage + ' · ' + TEC.t('ui_left', minutes(o.left)) + '</div></div>' + button + '</div>' +
      '<div class="tec-bar"><span class="te-meta">' + TEC.t('ui_cancel_note') + '</span></div>';
  }

  function render() {
    var wasIn = root.firstChild && root.firstChild.classList && root.firstChild.classList.contains('te-enter--in');

    root.innerHTML = '<div class="te-panel tec-panel--broker' + (wasIn ? ' te-enter te-enter--in' : '') + '">' +
      TEC.masthead({
        icon: 'car', title: TEC.t('ui_order_book'), sub: data.place || '',
        ctx: [{ label: TEC.t('ui_cops_on_duty'), value: String(data.police), num: true }]
      }) +
      '<div class="te-panel__body">' + aside() +
      '<div class="te-panel__content">' + (data.order ? runningView() : offersView()) + '</div></div>' +
      '</div>';

    TEC.refresh();
  }

  function send(name, payload) {
    if (sending) return;
    sending = true;
    render();

    TEC.call(name, payload).then(function (answer) {
      sending = false;
      confirmCancel = false;
      if (TEC.report(answer) && answer.reputation) data = answer;
      if (root.firstChild) render();
    });
  }

  function onClick(ev) {
    var t = ev.target;

    var take = t.closest('[data-take]');
    if (take && !take.disabled) return send('broker:take', { offer: take.getAttribute('data-take') });

    if (t.closest('[data-ask-cancel]')) { confirmCancel = true; return render(); }
    if (t.closest('[data-cancel]')) return send('broker:cancel', {});
  }

  TEC.views.broker = {
    mount: function (el, d) {
      root = el; data = d; sending = false; confirmCancel = false;
      root.addEventListener('click', onClick);
      render();
    },
    update: function (d) { data = d; render(); },
    unmount: function () { root.removeEventListener('click', onClick); }
  };
})(window);
