(function () {
  'use strict';
  var P = window.Phone, S = P.S, scr = document.getElementById('screen');
  var BULBS = ['#e5484d', '#f5c451', '#3fb950', '#4ea1ff', '#f5c451'];

  function lights() {
    var w = 400, n = 11, step = w / n, wire = 'M0 4', bulbs = '';
    for (var i = 0; i < n; i++) {
      var x0 = i * step, x = x0 + step / 2;
      wire += ' Q' + x + ' 22 ' + (x0 + step) + ' 4';
      bulbs += '<g transform="translate(' + x + ' 13)"><rect x="-2.2" y="-1" width="4.4" height="4" rx="1" fill="#2b2f2a"/><ellipse cx="0" cy="8" rx="4.2" ry="6.2" fill="' + BULBS[i % BULBS.length] + '"/><ellipse cx="-1.3" cy="6" rx="1.2" ry="2.2" fill="#fff" opacity=".45"/></g>';
    }
    return '<svg viewBox="0 0 ' + w + ' 34" preserveAspectRatio="none" aria-hidden="true"><path d="' + wire + '" fill="none" stroke="#1f231e" stroke-width="1.6"/>' + bulbs + '</svg>';
  }

  var deco = document.createElement('div');
  deco.className = 'xmas';
  deco.innerHTML = '<div class="xmas__lights">' + lights() + '</div><canvas class="xmas__snow"></canvas>';
  scr.insertBefore(deco, document.getElementById('banner'));
  var canvas = deco.querySelector('canvas'), ctx = canvas.getContext('2d');
  var flakes = [], raf = 0, last = 0, W = 0, H = 0, K = 1.5;

  function size() {
    W = scr.offsetWidth; H = scr.offsetHeight;
    if (!W || !H) return false;
    if (canvas.width !== Math.round(W * K)) { canvas.width = Math.round(W * K); canvas.height = Math.round(H * K); }
    return true;
  }
  function flake(top) {
    return { x: Math.random() * W, y: top ? -6 : Math.random() * H, r: 0.7 + Math.random() * 1.6, v: 14 + Math.random() * 24, a: 0.35 + Math.random() * 0.45, p: Math.random() * Math.PI * 2, d: 4 + Math.random() * 10 };
  }
  function frame(now) {
    raf = requestAnimationFrame(frame);
    if (now - last < 33) return;
    var dt = Math.min(0.1, (now - last) / 1000);
    last = now;
    ctx.setTransform(K, 0, 0, K, 0, 0);
    ctx.clearRect(0, 0, W, H);
    ctx.fillStyle = '#fff';
    for (var i = 0; i < flakes.length; i++) {
      var f = flakes[i];
      f.y += f.v * dt; f.p += dt * 0.8;
      if (f.y > H + 6) flakes[i] = f = flake(true);
      ctx.globalAlpha = f.a;
      ctx.beginPath();
      ctx.arc(f.x + Math.sin(f.p) * f.d, f.y, f.r, 0, Math.PI * 2);
      ctx.fill();
    }
  }
  function start() {
    if (raf || !size()) return;
    if (!flakes.length) for (var i = 0; i < 34; i++) flakes.push(flake(false));
    last = performance.now();
    raf = requestAnimationFrame(frame);
  }
  function stop() { if (raf) { cancelAnimationFrame(raf); raf = 0; } }

  P.festive = function () { return S.data.season === 'xmas' && S.set.festive !== false; };
  function season() {
    var on = P.festive(), calm = !!(S.call && !S.callMin);
    var shown = on && S.open && !calm && (S.locked || (!S.app && !S.sub));
    scr.classList.toggle('is-xmas', on);
    scr.classList.toggle('is-xmas-on', shown);
    if (shown) start(); else stop();
  }
  P.season = season;

  var after = P.afterRender;
  P.afterRender = function () { if (after) after(); season(); };
  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'open') setTimeout(season, 0);
    else if (m.type === 'close') stop();
  });
})();
