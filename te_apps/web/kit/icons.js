(function (global) {
  const S = (d, w) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w || 1.6}" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
  const ICONS = {
    back: S('<path d="M15 5l-7 7 7 7"/>', 1.7),
    close: S('<path d="M6 6l12 12M18 6L6 18"/>', 1.7),
    check: S('<path d="M5 12l5 5 9-11"/>', 1.9),
    lock: S('<rect x="5" y="11" width="14" height="9" rx="1.5"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>'),
    repeat: S('<path d="M4 11V9a3 3 0 0 1 3-3h12l-3-3"/><path d="M20 13v2a3 3 0 0 1-3 3H5l3 3"/>'),
    home: S('<path d="M3 11l9-7 9 7"/><path d="M5 10v10h5v-6h4v6h5V10"/>'),
    person: S('<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 4-6 8-6s8 2 8 6"/>'),
    clock: S('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    image: S('<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/>'),
    grid: S('<rect x="4" y="4" width="6" height="6" rx="1.5"/><rect x="14" y="4" width="6" height="6" rx="1.5"/><rect x="4" y="14" width="6" height="6" rx="1.5"/><rect x="14" y="14" width="6" height="6" rx="1.5"/>'),
    sun: S('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>'),
    info: S('<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/>', 1.8),
    signal: '<svg viewBox="0 0 17 11" fill="currentColor"><rect x="0" y="7" width="3" height="4" rx=".8"/><rect x="4.67" y="4.7" width="3" height="6.3" rx=".8"/><rect x="9.33" y="2.3" width="3" height="8.7" rx=".8"/><rect x="14" y="0" width="3" height="11" rx=".8"/></svg>',
    gear: S('<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.6 1.6 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.6 1.6 0 0 0-1.8-.3 1.6 1.6 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.6 1.6 0 0 0-1-1.5 1.6 1.6 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.6 1.6 0 0 0 .3-1.8 1.6 1.6 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.6 1.6 0 0 0 1.5-1 1.6 1.6 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.6 1.6 0 0 0 1.8.3H9a1.6 1.6 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.6 1.6 0 0 0 1 1.5 1.6 1.6 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.6 1.6 0 0 0-.3 1.8V9a1.6 1.6 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.6 1.6 0 0 0-1.5 1Z"/>', 1.5),
    trophy: S('<path d="M8 4h8v5a4 4 0 0 1-8 0Z"/><path d="M8 6H5v1a3 3 0 0 0 3 3M16 6h3v1a3 3 0 0 1-3 3M12 13v4M8 20h8M10 17h4"/>'),
    wrench: S('<path d="M14.7 6.3a4 4 0 0 0-5.4 5.2L3.5 17.3a1.8 1.8 0 0 0 2.6 2.6l5.8-5.8a4 4 0 0 0 5.2-5.4l-2.5 2.5-2.4-.6-.6-2.4Z"/>'),
    shield: S('<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6Z"/>'),
    globe: S('<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18"/>'),
    bank: S('<path d="M3 9.5L12 4l9 5.5"/><path d="M5 10v8M9.7 10v8M14.3 10v8M19 10v8M3 20h18"/>'),
    receipt: S('<path d="M6 3h12v18l-3-2-3 2-3-2-3 2Z"/><path d="M9 8h6M9 12h6"/>'),
    transfer: S('<path d="M4 8h14l-3-3M20 16H6l3 3"/>'),
    people: S('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c0-3.5 3-5.5 6.5-5.5s6.5 2 6.5 5.5"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18 14.8c2 .7 3.5 2.4 3.5 5.2"/>'),
    key: S('<circle cx="8" cy="15" r="4"/><path d="M11 12l9-9M17 6l3 3M15 8l2 2"/>'),
    logout: S('<path d="M15 4h4v16h-4"/><path d="M10 8l-4 4 4 4M6 12h10"/>'),
    plus: S('<path d="M12 5v14M5 12h14"/>', 1.7),
    trash: S('<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>'),
    car: S('<path d="M3 16v-3l2-5h14l2 5v3Z"/><circle cx="7.5" cy="16.5" r="1.8"/><circle cx="16.5" cy="16.5" r="1.8"/><path d="M5 13h14"/>'),
    bike: S('<circle cx="5.5" cy="16.5" r="3.5"/><circle cx="18.5" cy="16.5" r="3.5"/><path d="M5.5 16.5l4-7h5l4 7M9.5 9.5L8 6H5.5M14.5 9.5l1.5-3h2.5"/>'),
    pin: S('<path d="M12 21s7-6.3 7-11a7 7 0 0 0-14 0c0 4.7 7 11 7 11Z"/><circle cx="12" cy="10" r="2.5"/>'),
    pad: S('<rect x="2.5" y="7.5" width="19" height="10" rx="5"/><path d="M7.5 10.5v4M5.5 12.5h4M15.5 11.5h.01M18 13.5h.01"/>'),
    store: S('<path d="M12 4v10M8 10l4 4 4-4"/><path d="M5 16v3a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-3"/>'),
    tack: S('<g transform="rotate(35 12 12)"><path d="M8 3h8M9.5 3l.5 7-3 4h10l-3-4 .5-7M12 14v7"/></g>'),
    alert: S('<path d="M12 3l10 18H2Z"/><path d="M12 10v5M12 18v.5"/>'),
    search: S('<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>', 1.7),
    star: S('<path d="M12 3.5l2.6 5.3 5.9.8-4.3 4.1 1 5.8L12 17l-5.2 2.7 1-5.8L3.5 9.6l5.9-.8Z"/>'),
    mail: S('<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3.5 6.5l8.5 6.5 8.5-6.5"/>'),
    edit: S('<path d="M16.5 4.5l3 3L8 19l-4 1 1-4Z"/><path d="M14.5 6.5l3 3"/>'),
    up: S('<path d="M6 15l6-6 6 6"/>', 1.8),
    down: S('<path d="M6 9l6 6 6-6"/>', 1.8),
    coin: S('<circle cx="12" cy="12" r="8.5"/><path d="M14.5 9.2c-.5-.8-1.4-1.2-2.5-1.2-1.6 0-2.7.8-2.7 2s1.1 1.7 2.7 2 2.7.8 2.7 2-1.1 2-2.7 2c-1.2 0-2.1-.4-2.6-1.2M12 6.5v11"/>'),
    book: S('<path d="M4 4h6a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4Z"/><path d="M20 4h-4a3 3 0 0 0-3 3v13a2 2 0 0 1 2-2h5Z"/>'),
    megaphone: S('<path d="M4 10v4h3l7 4V6l-7 4Z"/><path d="M17.5 9a4 4 0 0 1 0 6"/>'),
    calendar: S('<rect x="4" y="5.5" width="16" height="14.5" rx="2.5"/><path d="M4 10h16M8.5 3.5v4M15.5 3.5v4"/>'),
    inbox: S('<path d="M3 13l2.5-7.5h13L21 13v6H3Z"/><path d="M3 13h5l1.5 2.5h5L16 13h5"/>'),
    send: S('<path d="M21 3L10 14"/><path d="M21 3l-7 18-4-7-7-4Z"/>'),
    reply: S('<path d="M10 6l-6 6 6 6"/><path d="M4 12h10a6 6 0 0 1 6 6"/>'),
    forward: S('<path d="M14 6l6 6-6 6"/><path d="M20 12H10a6 6 0 0 0-6 6"/>'),
    chat: S('<path d="M4 5h16v11H9l-5 4Z"/>'),
    flag: S('<path d="M5 21V4M5 4h12l-2 4 2 4H5"/>'),
    li: '<svg viewBox="0 0 24 24"><text x="12" y="18.5" text-anchor="middle" font-family="Helvetica Neue,Helvetica,Arial,sans-serif" font-weight="700" font-size="20" letter-spacing="-1.2" fill="currentColor">li</text></svg>',
    heart: S('<path d="M12 20s-8-4.8-8-10.5A4.5 4.5 0 0 1 12 7a4.5 4.5 0 0 1 8 2.5C20 15.2 12 20 12 20Z"/>'),
    feather: S('<path d="M20 4c-8 0-14 5-14 13v3"/><path d="M6 17c6 0 11-3 14-13"/><path d="M10 13h6"/>'),
    bell: S('<path d="M6 16V11a6 6 0 0 1 12 0v5l2 2H4Z"/><path d="M10 20a2 2 0 0 0 4 0"/>'),
    camera: S('<rect x="3.5" y="3.5" width="17" height="17" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17" cy="7" r=".6" fill="currentColor"/>'),
    tag: S('<path d="M3.5 12.5V4.5h8l9 9-8 8Z"/><circle cx="8" cy="9" r="1.4"/>'),
    play: S('<path d="M7 4.5v15l12-7.5Z"/>'),
    case: S('<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V4h6v3M3 12h18"/>'),
  };
  const LOCAL_IMG = /^[\w\/.-]+\.(png|jpe?g|webp|gif)$/i;
  const WEB_IMG = /^https:\/\/[\w.-]+\/[^\s"'<>`\\]*$/i;
  const isImg = (name) => typeof name === 'string' && name.length <= 255 && !name.includes('..') && (LOCAL_IMG.test(name) || WEB_IMG.test(name));
  const attr = (s) => s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  global.document.addEventListener('error', (e) => {
    const el = e.target;
    if (el && el.classList && el.classList.contains('ic-img')) el.outerHTML = ICONS.globe;
  }, true);
  global.TabletIcons = {
    isImg,
    get: (name) => ICONS[name] || (isImg(name) ? `<img class="ic-img" src="${attr(name)}" alt="" draggable="false" referrerpolicy="no-referrer">` : ICONS.globe),
    mount: (root) => root.querySelectorAll('[data-i]').forEach((el) => {
      if (el.dataset.iDone) return;
      el.insertAdjacentHTML('afterbegin', ICONS[el.dataset.i] || '');
      el.dataset.iDone = '1';
    }),
  };
})(window);
