(function (global) {
  'use strict';

  var TEA = global.TEA = { views: {}, mocks: {} };

  TEA.isBrowser = function () { return !global.invokeNative; };

  /* Texts from locales/<lang>.json, handed over by Lua (NUI callback locale); without them the key. */
  TEA.texts = {};
  // An empty text is a valid translation (a word one language needs and the other does not).
  TEA.t = function (key) { return typeof TEA.texts[key] === 'string' ? TEA.texts[key] : key; };

  function resource() {
    return global.GetParentResourceName ? global.GetParentResourceName() : 'te_arena';
  }

  TEA.call = function (name, data) {
    if (TEA.isBrowser()) {
      return new Promise(function (resolve) {
        setTimeout(function () {
          var mock = TEA.mocks[name];
          resolve(mock ? mock(data || {}) : { ok: true });
        }, 150);
      });
    }
    return fetch('https://' + resource() + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); })
      .catch(function () { return null; });
  };

  TEA.esc = function (value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  };

  TEA.clock = function (seconds) {
    var s = Math.max(0, Math.round(seconds));
    var m = Math.floor(s / 60);
    return (m < 10 ? '0' : '') + m + ':' + (s % 60 < 10 ? '0' : '') + (s % 60);
  };

  TEA.teamLabel = function (team) { return team === 'red' ? TEA.t('ui_red') : TEA.t('ui_blue'); };
  TEA.ammoLabel = function (n) { return Number(n) === 0 ? TEA.t('ui_unlimited') : n + TEA.t('ui_pre_shots'); };

  TEA.masthead = function (o) {
    var ctx = (o.ctx || []).map(function (c) {
      return '<div class="te-masthead__ctx"><span class="te-label">' + TEA.esc(c.label) +
        '</span><span class="te-masthead__ctx-val' + (c.num ? ' te-num' : '') + '">' + TEA.esc(c.value) + '</span></div>';
    }).join('');
    var close = o.noClose ? '' :
      '<button class="te-btn te-btn--ghost te-btn--icon" aria-label="' + TEA.t('ui_close') + '" data-icon="close" data-close></button>';
    return '<header class="te-masthead"><span class="te-masthead__scale" aria-hidden="true"></span>' +
      '<span class="te-mark' + (o.accent ? ' te-mark--accent' : '') + '" data-icon="' + (o.icon || 'people') + '"></span>' +
      '<div class="te-masthead__titles"><h1 class="te-h3">' + TEA.esc(o.title) + '</h1>' +
      (o.sub ? '<span class="te-masthead__sub">' + TEA.esc(o.sub) + '</span>' : '') + '</div>' +
      '<div class="te-masthead__right">' + ctx + close + '</div></header>';
  };

  TEA.status = function (text, level) {
    return '<span class="te-status' + (level ? ' te-status--' + level : '') + '">' +
      '<span class="te-status__dot"></span>' + TEA.esc(text) + '</span>';
  };

  TEA.empty = function (icon, title, text) {
    return '<div class="te-empty"><span data-icon="' + icon + '"></span>' +
      '<div class="te-empty__title">' + TEA.esc(title) + '</div>' +
      (text ? '<div class="te-empty__text">' + TEA.esc(text) + '</div>' : '') + '</div>';
  };

  TEA.segment = function (key, values, current, label, fmt) {
    return '<div class="tea-opt"><span class="te-label">' + TEA.esc(label) + '</span><div class="te-segment" data-seg="' + key + '">' +
      values.map(function (v) {
        return '<button type="button" data-val="' + v + '"' + (Number(v) === Number(current) ? ' class="is-active"' : '') + '>' +
          TEA.esc(fmt ? fmt(v) : v) + '</button>';
      }).join('') + '</div></div>';
  };

  TEA.enter = function (el) {
    el.classList.add('te-enter');
    requestAnimationFrame(function () { requestAnimationFrame(function () { el.classList.add('te-enter--in'); }); });
    setTimeout(function () { el.classList.add('te-enter--in'); }, 80);
  };
  TEA.leave = function (el, done) {
    el.classList.add('is-leaving');
    el.classList.remove('te-enter--in');
    setTimeout(function () { el.remove(); if (done) done(); }, 160);
  };

  TEA.toast = function (text, kind) {
    if (!text) return;
    var host = document.querySelector('body > .te-toasts');
    if (!host) {
      host = document.createElement('div');
      host.className = 'te-toasts';
      document.body.appendChild(host);
    }
    var el = document.createElement('div');
    el.className = 'te-toast' + (kind ? ' te-toast--' + kind : '');
    el.innerHTML = '<span class="te-toast__icon" data-icon="' + (kind ? 'alert' : 'success') + '"></span>' +
      '<div><div class="te-toast__title">' + TEA.esc(text) + '</div></div>';
    host.appendChild(el);
    global.TEIcons.mount(el);
    TEA.enter(el);
    setTimeout(function () { TEA.leave(el); }, 4000);
  };

  TEA.modal = function (host, o) {
    return new Promise(function (resolve) {
      var scrim = document.createElement('div');
      scrim.className = 'te-scrim';
      scrim.innerHTML = '<div class="te-modal" role="dialog" aria-modal="true">' +
        '<div class="te-modal__head"><div class="te-h3">' + TEA.esc(o.title) + '</div>' +
        (o.desc ? '<p class="te-modal__desc">' + TEA.esc(o.desc) + '</p>' : '') + '</div>' +
        (o.body ? '<div class="te-modal__body">' + o.body + '</div>' : '') +
        '<div class="te-modal__foot">' +
        '<button class="te-btn te-btn--ghost" data-m="no"><span>' + TEA.esc(o.cancel || TEA.t('ui_cancel')) + '</span></button>' +
        '<button class="te-btn ' + (o.danger ? 'te-btn--danger' : 'te-btn--primary') + '" data-m="yes"><span>' +
        TEA.esc(o.confirm || 'OK') + '</span></button></div></div>';
      host.appendChild(scrim);
      global.TEIcons.mount(scrim);
      var modal = scrim.querySelector('.te-modal');
      TEA.enter(scrim);
      TEA.enter(modal);
      function finish(result) {
        TEA.activeModal = null;
        TEA.leave(modal);
        TEA.leave(scrim);
        resolve(result);
      }
      TEA.activeModal = { close: function () { finish(false); } };
      scrim.addEventListener('click', function (ev) {
        var b = ev.target.closest('[data-m]');
        if (b) finish(b.dataset.m === 'yes' ? (o.read ? o.read(scrim) : true) : false);
      });
      scrim.addEventListener('keydown', function (ev) {
        if (ev.key === 'Enter') finish(o.read ? o.read(scrim) : true);
      });
      var first = scrim.querySelector('input, [data-m="yes"]');
      if (first) setTimeout(function () { first.focus(); }, 30);
    });
  };
})(window);

/* Texts of the configured language: from Lua in the game, the English file in the browser preview. */
(function () {
  var NS = window.TEA;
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
