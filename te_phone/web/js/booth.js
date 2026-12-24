(function () {
  'use strict';

  var P = window.Phone, esc = P.esc, Sound = window.PhoneSound, el = document.getElementById('booth');
  var B = { open: false, dial: '', msg: '', call: null, price: 0, base: 0, timer: null };
  function money(n) { return TEUI.fmt.money(n, { locale: T.dateLocale(), decimals: n % 1 ? 2 : 0 }); }

  function send(op, args) { return P.post('booth', { op: op, args: args || {} }); }
  function clock() { var c = B.call; var s = c && c.started ? Math.max(0, Math.floor(c.now - c.started + (Date.now() - B.base) / 1000)) : 0; return Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2); }
  function status() {
    if (B.msg) return B.msg;
    if (!B.call) return B.price === false ? T("The phone booth is out of order right now.") : B.price > 0 ? T("A call costs %s per second.", money(B.price)) : T("Dial a number");
    return B.call.state === 'calling' ? T("Calling …") : (T("Connected ·") + ' ') + clock();
  }
  function render() {
    el.classList.toggle('is-on', B.open);
    if (!B.open) { el.innerHTML = ''; return; }
    var busy = !!B.call;
    el.innerHTML = ('<h3>' + T("Phone booth") + '</h3><div class="booth__sub" id="boothState">') + esc(status()) + '</div><div class="booth__num">' + (esc(P.Tel.fmt(B.dial)) || '&nbsp;') + '</div>' +
      '<div class="booth__keys">' + ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'].map(function (k) { return '<button data-b="key" data-k="' + k + '"' + (busy ? ' disabled' : '') + '>' + k + '</button>'; }).join('') + '</div>' +
      '<div class="booth__acts">' + (busy ? ('<button class="booth__stop" data-b="hangup" style="grid-column:1/3">' + T("Hang up") + '</button>') : ('<button class="booth__leave" data-b="del">' + T("Delete") + '</button><button class="booth__go" data-b="dial">' + T("Call") + '</button>')) +
      (busy ? '' : ('<button class="booth__leave" data-b="close" style="grid-column:1/3">' + T("Leave") + '</button>')) + '</div>';
  }

  el.addEventListener('click', function (e) {
    var b = e.target.closest('[data-b]'); if (!b || b.disabled) return;
    var act = b.dataset.b;
    if (act === 'key') { if (B.dial.length < 15) B.dial += b.dataset.k; B.msg = ''; Sound.once('key', 0.6); }
    else if (act === 'del') B.dial = B.dial.slice(0, -1);
    else if (act === 'close') { send('close'); return; }
    else if (act === 'hangup') { send('hangup'); return; }
    else if (act === 'dial') {
      if (!B.dial) return;
      send('dial', { number: B.dial }).then(function (r) {
        if (r && r.ok) return;
        B.msg = P.Tel.WHY[r && r.why] || T("The call did not go through"); render();
      });
      return;
    }
    render();
  });

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'booth') {
      B.open = !!m.open; B.dial = ''; B.msg = ''; B.call = null; B.price = m.price === false ? false : (m.price || 0);
      clearInterval(B.timer); Sound.stop('ringback');
      if (B.open) B.timer = setInterval(function () { var s = document.getElementById('boothState'); if (s && B.call && B.call.state === 'active') s.textContent = status(); }, 1000);
      render();
    } else if (m.type === 'call' && B.open) {
      var c = m.call || {};
      if (c.ended) { B.call = null; B.msg = T("Call ended") + (c.cost ? ' · ' + money(c.cost) : ''); B.dial = ''; }
      else if (c.booth) { B.call = c; B.base = Date.now(); B.msg = ''; }
      render();
    }
  });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && B.open) send(B.call ? 'hangup' : 'close'); });
})();
