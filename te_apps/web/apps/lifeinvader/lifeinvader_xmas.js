(function (global) {
  const T = global.Tablet;
  const FLY = 38;
  const JOKES = 7;
  let joke = Math.floor(Math.random() * JOKES), hat = 0;

  const on = () => !!(T.festive && T.festive());

  const HAT = '<svg class="lix-hat" viewBox="0 0 44 34" aria-hidden="true" data-act="xhat"><path d="M6 25C9 13 19 4 31 6c5 1 8 6 7 13l-5-3c-2 6-9 9-27 9Z" fill="#7d0d12"/><path d="M8 22c6-1 14-3 20-7" stroke="#a3161d" stroke-width="3" fill="none" stroke-linecap="round"/><rect x="2" y="22" width="30" height="8" rx="4" fill="#fff"/><circle cx="38" cy="20" r="4.6" fill="#fff"/></svg>';

  const DEER = (x) => `<g transform="translate(${x} 0)"><path d="M0 13c3-3 11-3 15-1l3-4 2 1-2 4c1 1 1 3 0 4H2C0 17-1 15 0 13Z" fill="#fff"/><path d="M17 8l-1-5M17 5l-3-2M18 8l3-5M20 5l2-2" stroke="#fff" stroke-width="1.1" fill="none" stroke-linecap="round"/><path d="M2 17l-2 5M5 17l1 5M12 17l-1 5M15 17l2 5" stroke="#fff" stroke-width="1.3" stroke-linecap="round"/></g>`;
  const SLEIGH = `<svg viewBox="0 0 150 26" aria-hidden="true">${DEER(0)}${DEER(26)}<circle class="lix-nose" cx="${26 + 20.5}" cy="11.5" r="1.9" fill="#ff3b3b"/><path d="M48 13Q62 15 76 15" stroke="#fff" stroke-width=".8" fill="none" opacity=".8"/><path d="M80 8h34c3 0 4 3 3 6l-2 6H84c-3 0-5-2-5-5Z" fill="#fff"/><path d="M76 23h44c4 0 5-3 6-5" stroke="#fff" stroke-width="1.6" fill="none" stroke-linecap="round"/><circle cx="96" cy="5" r="4.5" fill="#fff"/><path d="M92 2c2-4 7-4 9-1l3 2-1 1c-3-1-7-1-11-2Z" fill="#fff"/><path d="M104 9l7-6 4 4-3 3Z" fill="#fff" opacity=".9"/></svg>`;

  const SANTA = '<svg viewBox="0 0 120 120" aria-hidden="true"><path d="M20 54C24 24 50 8 78 14c14 3 23 15 22 30l-8-4c-2 8-6 14-72 14Z" fill="#c81e26"/><circle cx="100" cy="46" r="8" fill="#fff"/><rect x="14" y="46" width="84" height="14" rx="7" fill="#fff"/><ellipse cx="56" cy="74" rx="27" ry="19" fill="#f2c4a0"/><circle cx="46" cy="70" r="2.8" fill="#2b2f2a"/><circle cx="66" cy="70" r="2.8" fill="#2b2f2a"/><circle cx="39" cy="78" r="4.5" fill="#f09a8a" opacity=".6"/><circle cx="73" cy="78" r="4.5" fill="#f09a8a" opacity=".6"/><path d="M27 78c2 26 18 40 29 40s27-14 29-40c-8 9-18 8-29 8s-21 1-29-8Z" fill="#fff"/><path d="M56 84c-6-6-16-4-19 2 8 2 14 2 19-2Zm0 0c6-6 16-4 19 2-8 2-14 2-19-2Z" fill="#fff" stroke="#e6e6e6" stroke-width=".6"/><circle cx="56" cy="79" r="4.2" fill="#e88a7a"/></svg>';

  const TREE = '<svg class="lix-tree" viewBox="0 0 48 56" aria-hidden="true" data-act="xtree"><path class="lix-star" d="M24 1l2.4 5 5.4.6-4 3.7 1.1 5.3L24 13l-4.9 2.6 1.1-5.3-4-3.7 5.4-.6Z" fill="#f5c451"/><path d="M24 12 9 30h7L5 44h38L32 30h7Z" fill="#2f9e5b"/><path d="M24 12 16 30h3L11 44h13Z" fill="#000" opacity=".12"/><rect x="20" y="44" width="8" height="8" rx="1.5" fill="#7a4a2a"/><circle cx="19" cy="25" r="2" fill="#e5484d"/><circle cx="29" cy="31" r="2" fill="#f5c451"/><circle cx="16" cy="38" r="2" fill="#4ea1ff"/><circle cx="31" cy="40" r="2" fill="#e5484d"/><circle cx="24" cy="35" r="1.6" fill="#fff"/></svg>';

  const countdown = () => {
    const now = new Date(), m = now.getMonth(), d = now.getDate();
    if (m === 0) return T.t('ui_li_xmas_new_year');
    if (m === 11 && (d === 25 || d === 26)) return T.t('ui_li_xmas_merry');
    if (m === 11 && d > 26) return T.t('ui_li_xmas_nye');
    const today = new Date(now.getFullYear(), m, d), eve = new Date(now.getFullYear(), 11, 24);
    const left = Math.round((eve - today) / 864e5);
    if (left === 0) return T.t('ui_li_xmas_eve_today');
    if (left === 1) return T.t('ui_li_xmas_eve_tomorrow');
    return T.t('ui_li_xmas_eve_days', { n: left });
  };

  const screen = () => document.getElementById('screen');
  const local = (x, y) => {
    const scr = screen(), r = scr.getBoundingClientRect(), k = r.width / (scr.offsetWidth || 1);
    return [(x - r.left) / k, (y - r.top) / k];
  };

  const burst = (x, y, set) => {
    const scr = screen();
    if (!scr) return;
    const [lx, ly] = local(x, y);
    const box = document.createElement('div');
    box.className = 'lix-burst';
    box.style.left = `${lx}px`;
    box.style.top = `${ly}px`;
    for (let i = 0; i < 16; i++) {
      const s = document.createElement('span');
      const a = Math.random() * Math.PI * 2, d = 50 + Math.random() * 90;
      s.textContent = set[i % set.length];
      s.style.setProperty('--x', `${Math.cos(a) * d}px`);
      s.style.setProperty('--y', `${Math.sin(a) * d - 40}px`);
      s.style.setProperty('--r', `${Math.round(Math.random() * 120 - 60)}deg`);
      s.style.animationDelay = `${Math.round(Math.random() * 90)}ms`;
      box.appendChild(s);
    }
    scr.appendChild(box);
    setTimeout(() => box.remove(), 1700);
  };

  const peek = () => {
    const scr = screen();
    if (!scr || scr.querySelector('.lix-peek')) return;
    const el = document.createElement('div');
    el.className = 'lix-peek';
    el.innerHTML = `<div class="lix-peek__say">${T.esc(T.t('ui_li_xmas_peek_1'))}<br>${T.esc(T.t('ui_li_xmas_peek_2'))}</div><button class="lix-peek__santa" type="button">${SANTA}</button>`;
    el.querySelector('button').addEventListener('click', (e) => {
      burst(e.clientX, e.clientY, ['🎁', '🎁', '⭐', '❄️']);
      T.toast('Life Invader', T.t('ui_li_xmas_santa_gift'), 'globe');
    });
    scr.appendChild(el);
    setTimeout(() => el.remove(), 6500);
  };

  T.liXmas = {
    on,
    logo: () => (on() ? HAT : ''),
    header: () => (on() ? `<button type="button" class="lix-sleigh" data-act="xsleigh" title="Ho ho ho" style="animation-delay:-${((Date.now() / 1000) % FLY).toFixed(2)}s"><span>${SLEIGH}</span></button>` : ''),
    card: () => (on() ? `<div class="li-card li-side lix-card">${TREE}<div><b>${countdown()}</b><span class="li-sub">${T.t('ui_li_xmas_card')}</span></div></div>` : ''),
    search: (q) => {
      if (on() && /^(weihnachtsmann|santa|nikolaus|santa claus|ho ho ho)$/i.test(String(q || '').trim())) peek();
    },
    act: (name, e) => {
      if (name === 'xsleigh') {
        burst(e.clientX, e.clientY, ['🎁', '⭐', '❄️', '🔔']);
        T.toast('Life Invader', T.t('ui_li_xmas_sleigh'), 'globe');
        return true;
      }
      if (name === 'xhat') {
        const node = e.target.closest('.lix-hat');
        if (node) { node.classList.remove('is-wiggle'); void node.getBoundingClientRect(); node.classList.add('is-wiggle'); }
        hat += 1;
        if (hat % 3 === 0) burst(e.clientX, e.clientY + 30, ['❄️', '❄️', '❅', '❆']);
        return true;
      }
      if (name === 'xtree') {
        const node = e.target.closest('.lix-tree');
        if (node) { node.classList.remove('is-lit'); void node.getBoundingClientRect(); node.classList.add('is-lit'); }
        T.toast('Life Invader', T.t(`ui_li_xmas_joke_${(joke % JOKES) + 1}`), 'globe');
        joke += 1;
        return true;
      }
      return false;
    },
  };
})(window);
