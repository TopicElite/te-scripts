/* ---------------------------------------------------------------------------
   Order card at the right edge. Independent of the panels: it stays while an
   order runs, takes no focus and catches no mouse.
     { action:'card', data }   set the card; data null = hide
     { action:'clock', left }  time left in seconds
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEC = global.TEC;
  var esc = TEC.esc;
  var host = document.getElementById('card');
  var timeNode = null;

  function clock(seconds) {
    var m = Math.floor(seconds / 60);
    var s = seconds % 60;
    return m + ':' + (s < 10 ? '0' : '') + s;
  }

  function setTime(left) {
    if (!timeNode) return;
    timeNode.textContent = clock(left);
    timeNode.classList.toggle('is-short', left <= 300);
  }

  function show(d) {
    if (!d) {
      var old = host.firstChild;
      timeNode = null;
      if (!old) return;
      old.classList.remove('is-in');
      setTimeout(function () { if (old.parentNode) old.remove(); }, 220);
      return;
    }

    var fresh = !host.firstChild;
    var rows = (d.lines || []).map(function (l) {
      return '<div class="tec-card__row' + (l.warn ? ' is-warn' : '') + '"><span>' + esc(l.key) + '</span><span>' + esc(l.value) + '</span></div>';
    }).join('');

    host.innerHTML = '<div class="tec-card' + (fresh ? '' : ' is-in') + '">' +
      '<div class="tec-card__head"><span class="te-label">' + esc(global.TEC.t('ui_card_order')) + ' · ' + esc(d.stage) + '</span>' +
      '<span class="tec-card__time te-num"></span></div>' +
      '<div class="tec-card__title">' + esc(d.title) + '</div>' +
      '<div class="tec-card__sub te-meta">' + esc(d.sub) + '</div>' + rows + '</div>';

    timeNode = host.querySelector('.tec-card__time');
    setTime(d.left || 0);

    if (fresh) {
      var card = host.firstChild;
      requestAnimationFrame(function () { requestAnimationFrame(function () { card.classList.add('is-in'); }); });
    }
  }

  global.addEventListener('message', function (ev) {
    if (ev.data && ev.data.texts) global.TEC.texts = ev.data.texts;
    var msg = ev.data;
    if (!msg) return;
    if (msg.action === 'card') show(msg.data || null);
    if (msg.action === 'clock') setTime(msg.left || 0);
  });

  if (TEC.isBrowser() && new URLSearchParams(global.location.search).get('card') !== null) {
    show(TEC.mocks.card());
  }
})(window);
