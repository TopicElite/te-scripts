/* ---------------------------------------------------------------------------
   Shared by all views: calls to Lua, formatting, toasts, texts.
   In a browser (without FiveM) the mocks of mocks.js answer.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEC = global.TEC = { views: {}, mocks: {} };

  TEC.isBrowser = function () { return !global.invokeNative; };

  function resource() {
    return global.GetParentResourceName ? global.GetParentResourceName() : 'te_carsteal';
  }

  /* Call to Lua. Always answers with an object, even when something goes wrong. */
  TEC.call = function (name, data) {
    if (TEC.isBrowser()) {
      return new Promise(function (resolve) {
        setTimeout(function () {
          var mock = TEC.mocks[name];
          resolve(mock ? mock(data || {}) : { ok: true });
        }, 220);
      });
    }

    return fetch('https://' + resource() + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); })
      .catch(function () { return { ok: false, error: TEC.t('ui_no_answer') }; });
  };

  TEC.esc = function (value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  };

  /* Whole numbers and amounts in the number locale and currency of the theme (te_bridge), else the UI language. */
  TEC.num = function (value) {
    return global.TEUI.fmt.number(Math.round(Number(value) || 0), { decimals: 0 });
  };

  TEC.money = function (value) {
    return global.TEUI.fmt.money(Math.round(Number(value) || 0), { decimals: 0 });
  };

  TEC.date = function (unix) {
    if (!unix) return '';
    var d = new Date(unix * 1000);
    function two(v) { return (v < 10 ? '0' : '') + v; }
    return two(d.getDate()) + '.' + two(d.getMonth() + 1) + '.' + d.getFullYear();
  };

  TEC.time = function (unix) {
    if (!unix) return '';
    var d = new Date(unix * 1000);
    function two(v) { return (v < 10 ? '0' : '') + v; }
    return two(d.getHours()) + ':' + two(d.getMinutes());
  };

  /* Texts from the locale files of the resource (client/core/nui.lua sends them with every 'open').
     %s in a text is filled with the arguments in turn; an unknown key shows itself. */
  TEC.texts = {};
  TEC.t = function (key) {
    var text = TEC.texts[key];
    if (typeof text !== 'string') return key;
    var args = Array.prototype.slice.call(arguments, 1);
    return text.replace(/%[sd]/g, function () { return args.length ? String(args.shift()) : ''; });
  };

  TEC.accountLabel = function (account) {
    return TEC.t('ui_account_' + account);
  };

  /* Head of a panel. accent only in the main panel of a faction. */
  TEC.masthead = function (o) {
    var ctx = (o.ctx || []).map(function (c) {
      return '<div class="te-masthead__ctx"><span class="te-label">' + TEC.esc(c.label) +
        '</span><span class="te-masthead__ctx-val' + (c.num ? ' te-num' : '') + '">' +
        TEC.esc(c.value) + '</span></div>';
    }).join('');

    return '<header class="te-masthead"><span class="te-masthead__scale" aria-hidden="true"></span>' +
      '<span class="te-mark' + (o.accent ? ' te-mark--accent' : '') + '" data-icon="' + o.icon + '"></span>' +
      '<div class="te-masthead__titles"><h1 class="te-h3">' + TEC.esc(o.title) + '</h1>' +
      '<span class="te-masthead__sub">' + TEC.esc(o.sub || '') + '</span></div>' +
      '<div class="te-masthead__right">' + ctx +
      '<button class="te-btn te-btn--ghost te-btn--icon" aria-label="Close" data-icon="close" data-close></button>' +
      '</div></header>';
  };

  TEC.status = function (text, level) {
    return '<span class="te-status' + (level ? ' te-status--' + level : '') + '">' +
      '<span class="te-status__dot"></span>' + TEC.esc(text) + '</span>';
  };

  TEC.stepper = function (key, value) {
    return '<div class="te-stepper" data-stepper="' + TEC.esc(key) + '">' +
      '<button type="button" data-icon="minus" data-step="-1" aria-label="Weniger"></button>' +
      '<span class="te-stepper__value">' + value + '</span>' +
      '<button type="button" data-icon="plus" data-step="1" aria-label="Mehr"></button></div>';
  };

  /* Toast at the top right. kind: '', 'warn', 'error' */
  TEC.toast = function (text, kind) {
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
      '<div><div class="te-toast__text">' + TEC.esc(text) + '</div></div>';
    host.appendChild(el);
    global.TEIcons.mount(el);

    requestAnimationFrame(function () { requestAnimationFrame(function () { el.classList.add('te-enter--in'); }); });

    setTimeout(function () {
      el.classList.add('is-leaving');
      el.classList.remove('te-enter--in');
      setTimeout(function () { el.remove(); }, 200);
    }, 4200);
  };

  /* Reports the answer of an action: message on success, error text otherwise. */
  TEC.report = function (answer) {
    if (!answer) return false;
    if (answer.ok === false) { TEC.toast(answer.error || TEC.t('ui_failed'), 'error'); return false; }
    if (answer.message) TEC.toast(answer.message);
    return true;
  };
})(window);
