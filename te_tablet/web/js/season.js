(function (global) {
  const T = global.Tablet, st = T.st;
  const BULBS = ['#e5484d', '#f5c451', '#3fb950', '#4ea1ff', '#f5c451'];

  T.festive = () => st.season === 'xmas' && st.set.festive !== false;

  const lights = () => {
    const w = 1200, n = 26, step = w / n;
    let wire = `M0 4`;
    let bulbs = '';
    for (let i = 0; i < n; i++) {
      const x0 = i * step, x1 = x0 + step;
      wire += ` Q${x0 + step / 2} 22 ${x1} 4`;
      const x = x0 + step / 2, y = 13;
      const c = BULBS[i % BULBS.length];
      bulbs += `<g transform="translate(${x} ${y})"><rect x="-2.2" y="-1" width="4.4" height="4" rx="1" fill="#2b2f2a"/><ellipse cx="0" cy="8" rx="4.2" ry="6.2" fill="${c}"/><ellipse cx="-1.3" cy="6" rx="1.2" ry="2.2" fill="#fff" opacity=".45"/></g>`;
    }
    return `<svg viewBox="0 0 ${w} 34" preserveAspectRatio="none" aria-hidden="true"><path d="${wire}" fill="none" stroke="#1f231e" stroke-width="1.6"/>${bulbs}</svg>`;
  };

  const scr = document.getElementById('screen');
  const deco = document.createElement('div');
  deco.className = 'xmas';
  deco.innerHTML = `<div class="xmas__lights">${lights()}</div><canvas class="xmas__snow"></canvas>`;
  scr.appendChild(deco);
  const canvas = deco.querySelector('canvas'), ctx = canvas.getContext('2d');

  let flakes = [], raf = 0, last = 0, W = 0, H = 0;
  const K = 1.5;
  const size = () => {
    W = scr.offsetWidth; H = scr.offsetHeight;
    if (!W || !H) return false;
    if (canvas.width !== Math.round(W * K)) { canvas.width = Math.round(W * K); canvas.height = Math.round(H * K); }
    return true;
  };
  const flake = (top) => ({
    x: Math.random() * W,
    y: top ? -6 : Math.random() * H,
    r: 0.8 + Math.random() * 1.9,
    v: 14 + Math.random() * 26,
    a: 0.35 + Math.random() * 0.45,
    p: Math.random() * Math.PI * 2,
    d: 6 + Math.random() * 14,
  });
  const frame = (now) => {
    raf = requestAnimationFrame(frame);
    if (now - last < 33) return;
    const dt = Math.min(0.1, (now - last) / 1000);
    last = now;
    ctx.setTransform(K, 0, 0, K, 0, 0);
    ctx.clearRect(0, 0, W, H);
    ctx.fillStyle = '#fff';
    for (const f of flakes) {
      f.y += f.v * dt;
      f.p += dt * 0.8;
      if (f.y > H + 6) Object.assign(f, flake(true));
      ctx.globalAlpha = f.a;
      ctx.beginPath();
      ctx.arc(f.x + Math.sin(f.p) * f.d, f.y, f.r, 0, Math.PI * 2);
      ctx.fill();
    }
  };
  const start = () => {
    if (raf || !size()) return;
    if (!flakes.length) flakes = Array.from({ length: 70 }, () => flake(false));
    last = performance.now();
    raf = requestAnimationFrame(frame);
  };
  const stop = () => {
    if (!raf) return;
    cancelAnimationFrame(raf);
    raf = 0;
  };

  T.season = () => {
    const on = T.festive();
    scr.classList.toggle('is-xmas', on);
    const visible = on && st.open && (scr.classList.contains('is-locked') || !scr.classList.contains('is-app'));
    if (visible) start(); else stop();
  };

  new MutationObserver(T.season).observe(scr, { attributes: true, attributeFilter: ['class'] });
  new MutationObserver(T.season).observe(document.body, { attributes: true, attributeFilter: ['class'] });
})(window);
