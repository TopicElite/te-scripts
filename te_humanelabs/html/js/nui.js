/* ---------------------------------------------------------------------------
   Shared by all views: calls to Lua, formatting, toasts.
   In the browser (without FiveM) the mocks of mocks.js answer.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEH = global.TEH = { views: {}, mocks: {} };

  TEH.isBrowser = function () { return !global.invokeNative; };

  /* Texts from locales/<lang>.json, handed over by Lua (NUI callback locale); without them the key. */
  TEH.texts = {};
  TEH.t = function (key) { return TEH.texts[key] || key; };

  function resource() {
    return global.GetParentResourceName ? global.GetParentResourceName() : 'te_humanelabs';
  }

  /* Call to Lua. Always answers with an object, also when something goes wrong. */
  TEH.call = function (name, data) {
    if (TEH.isBrowser()) {
      return new Promise(function (resolve) {
        setTimeout(function () {
          var mock = TEH.mocks[name];
          resolve(mock ? mock(data || {}) : { ok: true });
        }, 220);
      });
    }

    return fetch('https://' + resource() + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); })
      .catch(function () { return { ok: false, error: TEH.t('ui_no_answer_from_the_game') }; });
  };

  TEH.esc = function (value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  };

  /* Whole numbers in the page language or the theme's number locale: 12500 -> "12,500" / "12.500" */
  TEH.num = function (value) {
    return global.TEUI.fmt.number(Math.round(Number(value) || 0), { decimals: 0 });
  };

  /* Currency of the UI theme, no cents: game prices are whole dollars. */
  TEH.money = function (value) {
    return global.TEUI.fmt.money(Math.round(Number(value) || 0), { decimals: 0 });
  };

  // Order and separators from the locale key ui_date_format (DD, MM, YYYY), ISO when it is missing.
  TEH.date = function (unix) {
    if (!unix) return '';
    var d = new Date(unix * 1000);
    function two(v) { return (v < 10 ? '0' : '') + v; }
    var format = TEH.texts.ui_date_format || 'YYYY-MM-DD';
    return format.replace('YYYY', String(d.getFullYear())).replace('MM', two(d.getMonth() + 1)).replace('DD', two(d.getDate()));
  };

  TEH.time = function (unix) {
    if (!unix) return '';
    var d = new Date(unix * 1000);
    function two(v) { return (v < 10 ? '0' : '') + v; }
    return two(d.getHours()) + ':' + two(d.getMinutes());
  };

  TEH.accountLabel = function (account) {
    return { cash: TEH.t('ui_cash'), money: TEH.t('ui_cash'), bank: TEH.t('ui_bank'), black: TEH.t('ui_dirty_money'), black_money: TEH.t('ui_dirty_money') }[account] || account;
  };

  /* Head zone of a panel. accent only in the main panel of a faction. */
  TEH.masthead = function (o) {
    var ctx = (o.ctx || []).map(function (c) {
      return '<div class="te-masthead__ctx"><span class="te-label">' + TEH.esc(c.label) +
        '</span><span class="te-masthead__ctx-val' + (c.num ? ' te-num' : '') + '">' +
        TEH.esc(c.value) + '</span></div>';
    }).join('');

    return '<header class="te-masthead"><span class="te-masthead__scale" aria-hidden="true"></span>' +
      '<span class="te-mark' + (o.accent ? ' te-mark--accent' : '') + '" data-icon="' + o.icon + '"></span>' +
      '<div class="te-masthead__titles"><h1 class="te-h3">' + TEH.esc(o.title) + '</h1>' +
      '<span class="te-masthead__sub">' + TEH.esc(o.sub || '') + '</span></div>' +
      '<div class="te-masthead__right">' + ctx +
      '<button class="te-btn te-btn--ghost te-btn--icon" aria-label="' + TEH.t('ui_close') + '" data-icon="close" data-close></button>' +
      '</div></header>';
  };

  TEH.status = function (text, level) {
    return '<span class="te-status' + (level ? ' te-status--' + level : '') + '">' +
      '<span class="te-status__dot"></span>' + TEH.esc(text) + '</span>';
  };

  TEH.stepper = function (key, value) {
    return '<div class="te-stepper" data-stepper="' + TEH.esc(key) + '">' +
      '<button type="button" data-icon="minus" data-step="-1" aria-label="' + TEH.t('ui_less') + '"></button>' +
      '<span class="te-stepper__value">' + value + '</span>' +
      '<button type="button" data-icon="plus" data-step="1" aria-label="' + TEH.t('ui_more') + '"></button></div>';
  };

  /* Toast at the top right. kind: '', 'warn', 'error' */
  TEH.toast = function (text, kind) {
    if (!text) return;

    var host = document.querySelector('.te-toasts');
    if (!host) {
      host = document.createElement('div');
      host.className = 'te-toasts';
      document.body.appendChild(host);
    }

    var icon = kind === 'error' || kind === 'warn' ? 'alert' : 'success';
    var el = document.createElement('div');
    el.className = 'te-toast te-enter' + (kind ? ' te-toast--' + kind : '');
    el.innerHTML = '<span class="te-toast__icon" data-icon="' + icon + '"></span>' +
      '<div><div class="te-toast__text">' + TEH.esc(text) + '</div></div>';
    host.appendChild(el);
    global.TEIcons.mount(el);

    requestAnimationFrame(function () { requestAnimationFrame(function () { el.classList.add('te-enter--in'); }); });

    setTimeout(function () {
      el.classList.add('is-leaving');
      el.classList.remove('te-enter--in');
      setTimeout(function () { el.remove(); }, 200);
    }, 4200);
  };

  /* Report the answer of an action: message on success, error text otherwise. */
  TEH.report = function (answer) {
    if (!answer) return false;
    if (answer.ok === false) { TEH.toast(answer.error || TEH.t('ui_that_did_not_work'), 'error'); return false; }
    if (answer.message) TEH.toast(answer.message);
    return true;
  };
})(window);

/* Texts of the configured language: from Lua in the game, the English file in the browser preview. */
(function () {
  var NS = window.TEH;
  // Before the locale call: Lua sends the UI theme while it answers it.
  window.TEUI.listen();
  var load = NS.isBrowser()
    ? fetch('../locales/en.json').then(function (r) { return r.json(); }).catch(function () { return null; })
    : NS.call('locale');
  load.then(function (texts) {
    if (!texts || typeof texts !== 'object') return;
    NS.texts = texts;
    if (texts.ui_lang) document.documentElement.lang = texts.ui_lang;
  }).then(window.TEUI.ready);   // only now: a view built earlier would show the text keys
})();
