(function (global) {
  const T = global.Tablet, st = T.st, $ = T.$;
  const lock = $('#lock'), scr = $('#screen');

  const unlock = (instant) => {
    if (instant) { lock.style.transition = 'none'; requestAnimationFrame(() => { lock.style.transition = ''; }); }
    lock.style.transform = '';
    lock.style.opacity = '';
    lock.classList.add('is-open');
    scr.classList.remove('is-locked');
    setTimeout(T.mesh, instant ? 0 : 450);
  };
  const lockNow = () => {
    lock.style.transition = 'none';
    lock.classList.remove('is-open');
    scr.classList.add('is-locked');
    T.mesh();
    requestAnimationFrame(() => { lock.style.transition = ''; });
  };
  const isLocked = () => scr.classList.contains('is-locked');

  const hide = () => {
    if (!st.open) return;
    st.open = false;
    T.flush();
    document.body.classList.remove('is-open');
    T.closeModals();
    st.edit = false;
    st.openFolder = null;
    const app = T.appById(st.app);
    if (app && app.type === 'web') st.app = 'home';
    T.render();
    if (st.set.autolock) lockNow();
  };
  T.close = () => { if (!st.open) return; hide(); T.post('close'); };

  const KEY_CODES = { HOME: 'Home', END: 'End', INSERT: 'Insert', DELETE: 'Delete', PAGEUP: 'PageUp', PAGEDOWN: 'PageDown', TAB: 'Tab', BACK: 'Backspace' };
  T.tabletKey = (ev) => {
    const name = String(st.key || '').toUpperCase();
    if (!st.open || !ev || ev.mod || !name || name === 'ESCAPE') return;
    const fkey = /^F\d{1,2}$/.test(name);
    const want = KEY_CODES[name] || (/^[A-Z]$/.test(name) ? 'Key' + name : /^[0-9]$/.test(name) ? 'Digit' + name : fkey ? name : '');
    const hit = want && typeof ev.code === 'string' && ev.code ? ev.code === want : typeof ev.key === 'string' && ev.key.toUpperCase() === name;
    if (!hit || (ev.typing && !fkey)) return;
    if (ev.down) { st.keyArmed = true; return; }
    if (st.keyArmed) T.close();
  };
  const typing = (el) => {
    if (!el || !el.tagName) return false;
    if (el.isContentEditable) return true;
    if (el.tagName === 'TEXTAREA' || el.tagName === 'SELECT') return true;
    return el.tagName === 'INPUT' && ['checkbox', 'radio', 'range', 'button', 'color'].indexOf(el.type) < 0;
  };
  ['keydown', 'keyup'].forEach((type) => global.addEventListener(type, (e) => {
    if (!e.repeat) T.tabletKey({ down: type === 'keydown', code: e.code, key: e.key, typing: typing(e.target), mod: e.ctrlKey || e.altKey || e.metaKey });
  }));

  const show = (data) => {
    st.apps = Array.isArray(data.apps) ? data.apps : [];
    if ((data.me || {}).key !== st.me.key) { st.badges = {}; st.widgets = {}; st.widgetKeys = {}; }
    st.me = data.me || {};
    st.dockMax = data.dockMax || 6;
    st.defaultDock = data.defaultDock || [];
    st.wallpapers = Array.isArray(data.wallpapers) && data.wallpapers.length ? data.wallpapers : ['accent'];
    st.photoHosts = Array.isArray(data.photoHosts) ? data.photoHosts : ['fivemanage.com'];
    st.mod = data.mod && typeof data.mod === 'object' ? data.mod : {};
    st.version = data.version || '';
    st.season = typeof data.season === 'string' ? data.season : null;
    st.key = typeof data.key === 'string' ? data.key.slice(0, 16) : '';
    st.keyArmed = false;
    st.set = Object.assign({}, T.DEFAULTS, data.saved && data.saved.set);
    if (st.set.wall === 'leaf') st.set.wall = 'accent'; // former id
    st.layout = T.reconcile(data.saved && data.saved.layout, st.defaultDock);
    st.recent = st.recent.filter((id) => T.appById(id));
    st.open = true;
    document.body.classList.add('is-open');
    const start = data.start && T.appById(data.start.app) ? data.start : null;
    if (!start && st.set.homeOnOpen) st.app = 'home';
    if (start) {
      st.app = start.app;
      if (start.board && T.workshopBoard) T.workshopBoard();
      if (start.tuning && T.workshopTuning) T.workshopTuning();
    }
    T.applySettings();
    T.render();
    if (st.set.autolock && !start) lockNow(); else unlock(true);
    T.mesh();
    if (global.TEMesh) global.TEMesh.mount(document);
    T.onOpen.forEach((fn) => fn());
    if (T.tick[st.app]) T.tick[st.app]();
    setTimeout(() => { if (st.open) T.poll.forEach((fn) => fn()); }, 1500);
  };

  const textsReady = (T.RES ? T.post('locale') : fetch('../locales/en.json').then((r) => r.json()).then((texts) => ({ lang: 'en', texts })).catch(() => null))
    .then((r) => {
      if (r && r.theme && global.TEUI) global.TEUI.theme(r.theme);
      T.setTexts(r && r.lang, r && r.texts);
    });
  // App frames are documents of their own; the theme reaches them only through the host.
  const forwardTheme = (theme) => document.querySelectorAll('iframe').forEach((f) => {
    if (f.contentWindow) f.contentWindow.postMessage({ action: 'te:theme', theme, radii: T.frameRadii ? T.frameRadii() : undefined }, '*');
  });

  global.addEventListener('message', (e) => {
    const msg = e.data;
    if (!msg || typeof msg !== 'object') return;
    if (msg.action === 'te:theme') {
      if (global.TEUI) global.TEUI.theme(msg.theme);
      forwardTheme(msg.theme);
    }
    else if (msg.type === 'open' && msg.data) textsReady.then(() => show(msg.data));
    else if (msg.type === 'close') hide();
    else if (msg.type === 'apps' && st.open && Array.isArray(msg.apps)) {
      st.apps = msg.apps;
      st.layout = T.reconcile(st.layout, st.defaultDock);
      st.recent = st.recent.filter((id) => T.appById(id));
      T.render();
    }
    else if (msg.type === 'embed' && T.onEmbed) T.onEmbed(msg);
    else if (msg.type === 'ping' && st.open && T.ping[msg.app]) T.ping[msg.app]();
    else if (msg.type === 'goApp' && st.open && T.appById(msg.app)) {
      T.closeModals();
      if (isLocked()) unlock(true);
      if (st.app !== msg.app) T.go(msg.app);
    }
    else if (msg.type === 'board' && st.open && T.workshopBoard) {
      T.workshopBoard();
      T.closeModals();
      if (isLocked()) unlock(true);
      if (st.app === 'workshop') T.render(); else T.go('workshop');
    }
  });
  // With the texts: 'open' waits for them, a message right behind it would find the tablet still closed.
  if (global.TEUI) textsReady.then(global.TEUI.ready, global.TEUI.ready);

  (function () {
    let y0 = null, dy = 0;
    lock.addEventListener('pointerdown', (e) => { y0 = e.clientY; dy = 0; lock.classList.add('is-dragging'); lock.setPointerCapture(e.pointerId); });
    lock.addEventListener('pointermove', (e) => {
      if (y0 === null) return;
      const k = scr.getBoundingClientRect().height / scr.offsetHeight;
      dy = Math.min(0, (e.clientY - y0) / k);
      lock.style.transform = `translateY(${dy}px)`;
      lock.style.opacity = String(1 + dy / 500);
    });
    const end = () => {
      if (y0 === null) return;
      lock.classList.remove('is-dragging');
      lock.style.opacity = '';
      if (dy < -90 || Math.abs(dy) < 4) unlock(); else lock.style.transform = '';
      y0 = null;
    };
    lock.addEventListener('pointerup', end);
    lock.addEventListener('pointercancel', end);
  })();

  $('#homebar').addEventListener('click', () => {
    if (isLocked()) { unlock(); return; }
    if (st.app === 'home' && !st.edit && !st.openFolder) { T.closeModals(); return; }
    st.edit = false;
    st.openFolder = null;
    T.closeModals();
    T.go('home');
  });
  $('#power').addEventListener('click', () => T.close());
  global.addEventListener('keyup', (e) => { if (e.key === 'Escape') T.close(); });
  global.addEventListener('resize', T.fit);

  global.TabletIcons.mount(document);
  T.clock();
  setInterval(() => { T.clock(); if (st.open && st.set.theme === 'auto') T.applySettings(); }, 10000);
  setInterval(() => { if (st.open && !scr.classList.contains('is-locked') && T.tick[st.app]) T.tick[st.app](); }, 20000);
  setInterval(() => { if (st.open) T.poll.forEach((fn) => fn()); }, 20000);

  if (!T.RES) {
    const KEY = 'te_tablet-preview';
    const read = () => { try { return JSON.parse(global.localStorage.getItem(KEY) || 'null'); } catch (e) { return null; } };
    const mock = () => ({
      apps: [
        { id: 'settings', name: 'Einstellungen', icon: 'gear', type: 'system', color: ['#a3a9ae', '#565b60', '#ffffff'] },
        { id: 'store', name: 'App Store', icon: 'store', type: 'system', color: ['#3ea0ff', '#0a5fd6', '#ffffff'] },
        { id: 'bank', name: 'Online-Banking', icon: 'bank', type: 'system', color: ['#3fbf6f', '#147a3d', '#ffffff'] },
        { id: 'email', name: 'Mail', icon: 'mail', type: 'system', color: ['#4b9bff', '#1660d8', '#ffffff'] },
        { id: 'lifeinvader', name: 'Life Invader', icon: 'li', type: 'system', color: ['#e8414a', '#b81e25', '#ffffff'] },
        { id: 'instapic', name: 'Instapic', icon: 'camera', type: 'system', color: ['#f9a03f', '#d6249f', '#ffffff'] },
        { id: 'pages', name: 'YellowPages', icon: 'book', type: 'system', color: ['#ffd84a', '#f2b600', '#1b1b1b'] },
        { id: 'market', name: 'Marketplace', icon: 'tag', type: 'system', color: ['#4f9bff', '#1668e3', '#ffffff'] },
        { id: 'spark', name: 'Spark', icon: 'heart', type: 'system', color: ['#ff7854', '#fd267a', '#ffffff'] },
        { id: 'darkchat', name: 'DarkChat', icon: 'chat', type: 'system', color: ['#2b2f36', '#0d0f12', '#3ddc84'] },
        { id: 'contacts', name: 'Kontakte', icon: 'person', type: 'system', color: ['#c9ced6', '#8e959f', '#ffffff'] },
        { id: 'garage', name: 'Garage', icon: 'car', type: 'system', color: ['#4aa8ff', '#14457d', '#ffffff'] },
        { id: 'workshop', name: 'Werkstatt', icon: 'wrench', type: 'system', color: ['#ff9a3d', '#d4520a', '#ffffff'] },
        { id: 'games', name: 'Spiele', icon: 'pad', type: 'system', color: ['#9a6bff', '#4a22c4', '#ffffff'] },
        { id: 'gallery', name: 'Fotos', icon: 'image', type: 'system', color: ['#ffd86b', '#ff7a59', '#ffffff'] },
        { id: 'notes', name: 'Notizen', icon: 'edit', type: 'system', color: ['#ffe27a', '#f5b700', '#3b2a00'] },
        { id: 'calendar', name: 'Kalender', icon: 'calendar', type: 'system', color: ['#ffffff', '#e9ecef', '#e5484d'] },
        { id: 'example', name: 'Example', icon: 'trophy', type: 'frame', resource: 'my_resource', page: 'web/index.html', color: ['#f2b84b', '#a5660a', '#ffffff'], info: { category: 'leisure', summary: 'An app of another resource', publisher: 'Example', description: 'A frame app that another resource registers with RegisterApp.' } },
        { id: 'website', name: 'Website', icon: 'globe', type: 'web', url: 'https://example.com/', title: 'Example', color: ['#ff6b3d', '#b23410', '#ffffff'] },
      ],
      me: { key: 'demo', name: 'Max Mustermann', job: 'Los Santos Customs', grade: 'Chef' },
      saved: read(),
      defaultDock: ['bank', 'settings'], dockMax: 6,
      wallpapers: ['accent', 'night', 'sunset', 'forest', 'vinewood', 'mono'], version: '0.1.0', season: 'xmas',
    });
    const day = 86400000, now = Date.now();
    const demo = {
      name: 'Max Mustermann', pinFee: 1000,
      accounts: [{ iban: 'MAX123', type: 'personal', label: 'Privatkonto', balance: 48320 }, { iban: 'J-LSC', type: 'job', label: 'Los Santos Customs (Firma)', balance: 1284600 }, { iban: 'S-WG42', type: 'shared', label: 'WG Vinewood', balance: 6150 }],
      transactions: [
        { id: 6, from: 'J-LSC', to: 'MAX123', amount: 3200, type: 'transfer', reason: 'Gehalt', time: now - 3600000 },
        { id: 5, from: 'MAX123', to: 'JONAS1', amount: 450, type: 'transfer', reason: 'Ersatzteile', time: now - 2 * 3600000 },
        { id: 4, from: 'MAX123', to: 'S-WG42', amount: 1200, type: 'transfer', reason: 'Miete', time: '2026-11-01 00:00:00' },
        { id: 3, from: 'KUNDE7', to: 'J-LSC', amount: 14800, type: 'invoice', reason: 'Tuning Sultan RS', time: now - day },
      ],
      invoices: [
        { id: 11, from: 'J-MEDIC', to: 'MAX123', fromName: 'Pillbox Medical', toName: 'Max Mustermann', amount: 850, reason: 'Behandlung', due: now + 3 * day, status: 'pending', noDecline: false },
        { id: 12, from: 'J-POLICE', to: 'MAX123', fromName: 'LSPD', toName: 'Max Mustermann', amount: 1200, reason: 'Bußgeld', due: now + 5 * day, status: 'pending', noDecline: true },
        { id: 9, from: 'J-LSC', to: 'KUNDE7', fromName: 'Los Santos Customs', toName: 'Aylin Yilmaz', amount: 2300, reason: 'Reparatur', due: null, status: 'paid', noDecline: false },
      ],
      orders: [{ id: 2, from: 'MAX123', to: 'S-WG42', amount: 1200, label: 'Miete', days: 30, next: now + 20 * day, active: true }],
    };
    const demoContacts = [
      { number: '5551842', firstname: 'Aylin', lastname: 'Yilmaz', email: 'a.yilmaz@mail.example', address: 'Mirror Park', favourite: false },
      { number: '5557730', firstname: 'Jonas', lastname: 'Weber', email: '', address: 'Grove Street', favourite: true },
      { number: '5552210', firstname: 'Katrin', lastname: 'Brandt', email: 'k.brandt@mail.example', address: '', favourite: true },
    ];
    const contactsMock = (op, a) => {
      if (op === 'list') return { ok: true, data: { own: '5550142', contacts: JSON.parse(JSON.stringify(demoContacts)) } };
      if (op === 'save') {
        const at = demoContacts.findIndex((c) => c.number === (a.original || a.number));
        const entry = { number: a.number.replace(/\D/g, ''), firstname: a.firstname, lastname: a.lastname, email: a.email, address: a.address, favourite: !!a.favourite, image: a.image || '' };
        if (at >= 0) demoContacts[at] = entry; else demoContacts.push(entry);
        return { ok: true, number: entry.number };
      }
      if (op === 'photos') return { ok: true, data: [] };
      if (op === 'remove') { const at = demoContacts.findIndex((c) => c.number === a.number); if (at >= 0) demoContacts.splice(at, 1); return { ok: true }; }
      return { ok: true };
    };
    const demoVehicles = [
      { plate: 'BL4F21', model: 'sultanrs', kind: 'car', nick: 'Schwarze Witwe', where: 'workshop', place: 'Ride Out Customs', order: 6121, fuel: 62, engine: 71, body: 88, km: 18420, tuv: '2026-12-14 00:00:00', shared: 1 },
      { plate: 'LS77K2', model: 'elegy', kind: 'car', where: 'garage', place: 'Legion Square', garage: 'legion_square', fuel: 40, engine: 100, body: 100, km: 0, tuv: null, shared: 0 },
      { plate: 'SA1BAT', model: 'bati', kind: 'bike', where: 'out', fuel: 90, engine: 96, body: 93, km: 4120, tuv: '2026-10-01 00:00:00', shared: 0 },
      { plate: 'BL9FLT', model: 'flatbed', kind: 'car', where: 'impound', fuel: 55, engine: 44, body: 38, km: 0, tuv: null, shared: 0 },
    ];
    const demoOrders = [
      { id: 6121, plate: 'BL4F21', model: 'sultanrs', nick: 'Schwarze Witwe', shop: 'Ride Out Customs', route: 'bennys', type: 'tuning', state: 'working', rush: true, custody: true, pickup: false, price: 14800, deposit: 5000, billed: 0, mechanic: 'Jonas Weber', created: now - 3 * 3600000,
        steps: [{ label: 'Motor', variant: 'Stufe 3', state: 'done' }, { label: 'Turbo', state: 'done' }, { label: 'Bremsen', variant: 'Sport', state: 'active' }, { label: 'Fahrwerk', state: 'blocked' }, { label: 'Folierung', state: 'pending' }] },
      { id: 6098, plate: 'LS77K2', model: 'elegy', shop: 'Privatwerkstatt', type: 'repair', state: 'done', rush: false, custody: true, pickup: true, price: 2300, deposit: 0, billed: 0, mechanic: null, created: now - day, steps: [{ label: 'Karosserie richten', state: 'done' }] },
      { id: 5931, plate: 'LS4F21', model: 'sultanrs', shop: 'Hayes Autos', route: 'hayes', type: 'tow', state: 'billed', rush: false, custody: false, pickup: false, price: 450, deposit: 0, billed: 450, mechanic: 'Tim Schulz', created: now - 8 * day, steps: [{ label: 'Abschleppen', state: 'done' }] },
    ];
    const mailNow = Math.floor(Date.now() / 1000);
    const demoMail = {
      accounts: { 'm.mustermann@mail.example': 'tablet', 'info@lscustoms.mail.example': 'tablet' },
      shares: { 'info@lscustoms.mail.example': ['m.mustermann@mail.example'] },
      owner: { 'm.mustermann@mail.example': true },
      seq: 20,
      mails: [
        { id: 12, sender: 'k.brandt@mail.example', recipient: 'm.mustermann@mail.example', subject: 'Termin am Freitag', content: 'Hallo Max,\n\npasst dir Freitag um 18 Uhr für die Übergabe?\n\nGruß\nKatrin', read: false, ts: mailNow - 1800, attachments: [] },
        { id: 11, sender: 'service@bank.mail.example', recipient: 'm.mustermann@mail.example', subject: 'Dein Kontoauszug', content: 'Dein Kontoauszug für Oktober liegt bereit.', read: true, ts: mailNow - 90000, attachments: [], buttons: true },
        { id: 10, sender: 'm.mustermann@mail.example', recipient: 'j.weber@mail.example', subject: 'Schichtplan', content: 'Hi Jonas, der neue Plan hängt aus.', read: true, ts: mailNow - 200000, attachments: [] },
        { id: 9, sender: 'kunde@mail.example', recipient: 'info@lscustoms.mail.example', subject: 'Anfrage Lackierung', content: 'Guten Tag, was kostet eine Lackierung in Perlmutt?', read: false, ts: mailNow - 4000, attachments: [] },
      ],
    };
    const mailMock = (op, a) => {
      const tokens = a.tokens && a.tokens.length ? a.tokens : (global.__phoneLogin ? ['tok:m.mustermann@mail.example'] : []);
      const own = tokens.map((t) => t.slice(4)).filter((x) => demoMail.accounts[x]);
      const boxes = own.map((x) => ({ address: x, own: true, token: 'tok:' + x, owner: !!demoMail.owner[x] }));
      Object.keys(demoMail.shares).forEach((box) => { if (!own.includes(box) && demoMail.shares[box].some((g) => own.includes(g))) boxes.push({ address: box, own: false, via: demoMail.shares[box].find((g) => own.includes(g)) }); });
      const has = (x) => boxes.some((b) => b.address === x);
      if (op === 'login') { const addr = a.address.includes('@') ? a.address : a.address + '@mail.example'; return demoMail.accounts[addr] && demoMail.accounts[addr] === a.password ? { ok: true, token: 'tok:' + addr, address: addr } : { ok: false, reason: 'wrong' }; }
      if (op === 'create') { const addr = a.name + '@mail.example'; if (demoMail.accounts[addr]) return { ok: false, reason: 'taken' }; if ((a.password || '').length < 6) return { ok: false, reason: 'password' }; demoMail.accounts[addr] = a.password; demoMail.owner[addr] = true; return { ok: true, token: 'tok:' + addr, address: addr }; }
      if (op === 'contacts') return { ok: true, data: [{ name: 'Katrin Brandt', email: 'k.brandt@mail.example' }, { name: 'Jonas Weber', email: 'j.weber@mail.example' }] };
      if (op === 'news') { const mine = demoMail.mails.filter((m) => !m.gone && !m.read && boxes.some((b) => b.address === m.recipient)); const top = demoMail.mails.reduce((x, m) => Math.max(x, m.id), 0); return { ok: true, data: { logged: boxes.length > 0, unread: mine.length, top, latest: mine.slice(0, 3).map((m) => ({ sender: m.sender, subject: m.subject })), mails: a.after == null ? [] : mine.filter((m) => m.id > a.after).slice(0, 5).map((m) => ({ id: m.id, sender: m.sender, box: m.recipient, subject: m.subject })) } }; }
      if (op === 'logout') return { ok: true };
      if (op === 'state') { boxes.forEach((b) => { b.unread = demoMail.mails.filter((m) => m.recipient === b.address && !m.read && !m.gone).length; }); return { ok: true, data: { boxes, domain: 'mail.examplec' } }; }
      if (op === 'list') { if (!has(a.box)) return { ok: false, reason: 'session' }; const col = a.folder === 'sent' ? 'sender' : 'recipient'; return { ok: true, data: { mails: demoMail.mails.filter((m) => m[col] === a.box && !m.gone).map((m) => ({ id: m.id, sender: m.sender, recipient: m.recipient, subject: m.subject, preview: m.content.slice(0, 160), read: m.read, ts: m.ts })), more: false } }; }
      const mail = demoMail.mails.find((m) => m.id === a.id);
      if (op === 'open') { if (!mail) return { ok: false, reason: 'gone' }; const incoming = mail.recipient === a.box; if (incoming) mail.read = true; return { ok: true, data: Object.assign({}, mail, { incoming }) }; }
      if (op === 'mark') { mail.read = a.read !== false; return { ok: true }; }
      if (op === 'remove') { mail.gone = true; return { ok: true }; }
      if (op === 'send') {
        const to = a.to.split(/[,;\s]+/).filter(Boolean).map((x) => (x.includes('@') ? x : x + '@mail.example'));
        if (!to.length) return { ok: false, reason: 'norecipient' };
        if (!a.text.trim()) return { ok: false, reason: 'empty' };
        to.forEach((x) => demoMail.mails.unshift({ id: ++demoMail.seq, sender: a.from, recipient: x, subject: a.subject || '(kein Betreff)', content: a.text, read: false, ts: Math.floor(Date.now() / 1000), attachments: a.attachments || [] }));
        return { ok: true, sent: to.length, total: to.length };
      }
      if (op === 'shares') return { ok: true, data: (demoMail.shares[a.box] || []).map((g) => ({ grantee: g, ts: mailNow })) };
      if (op === 'share') { (demoMail.shares[a.box] = demoMail.shares[a.box] || []).push(a.address); return { ok: true }; }
      if (op === 'unshare') { demoMail.shares[a.box] = (demoMail.shares[a.box] || []).filter((g) => g !== a.address); return { ok: true }; }
      if (op === 'password') return { ok: true, token: 'tok:' + a.box, address: a.box };
      if (op === 'transfer') return { ok: true };
      return { ok: false, reason: 'error' };
    };
    const liNow = Math.floor(Date.now() / 1000);
    const demoLi = {
      accounts: [
        { id: 1, name: 'max.mustermann', display: 'Max Mustermann', verified: false, pass: 'tablet', bio: 'Schrauber aus Leidenschaft.' },
        { id: 2, name: 'lscustoms', display: 'Los Santos Customs', verified: true, pass: 'tablet', bio: 'Tuning, Lack und Reparatur in Burton.', accent: '#e67e22', location: 'Burton, Carcer Way', hours: 'Täglich 10–22 Uhr', contact: '555-0142', pinned: 3 },
        { id: 3, name: 'weazel', display: 'Weazel News', verified: true, pass: 'tablet' },
        { id: 4, name: 'birdy.max', display: 'Max von Birdy', verified: false, pass: 'tablet', needsEmail: true },
      ],
      shares: { 2: [1] },
      follows: { 1: [3], 3: [2], 2: [3] },
      seq: 10,
      posts: [
        { id: 3, account: 2, ad: true, text: '15 % auf alle Folierungen – nur diese Woche. Kommt vorbei! #Folierung #LSC', reacts: { like: 12, love: 3, wow: 1 }, ts: liNow - 1200, comments: [{ id: 1, account: 1, text: 'Bin morgen da.', ts: liNow - 600, reacts: { like: 2, haha: 1 } }] },
        { id: 2, account: 3, text: 'Eilmeldung: Stau auf dem Del Perro Freeway nach Unfall mit einem Eiswagen. #DelPerro', reacts: { haha: 5, sad: 1 }, ts: liNow - 5400, comments: [] },
        { id: 1, account: 1, text: 'Erster Tag mit dem neuen Tablet. Läuft.', ts: liNow - 90000, comments: [] },
        { id: 0, account: 4, text: 'Mein letzter Beitrag bei Birdy. #Umzug', ts: liNow - 400000, comments: [] },
      ],
    };
    const liMock = (op, a) => {
      const tokens = a.tokens || [];
      const pub = (x) => ({ id: x.id, name: x.name, display: x.display, avatar: x.avatar || null, bio: x.bio || null, verified: x.verified, cover: x.cover || null, accent: x.accent || null });
      const own = tokens.map((t) => Number(t.slice(3))).filter((id) => demoLi.accounts.some((x) => x.id === id));
      const ids = own.slice();
      Object.keys(demoLi.shares).forEach((k) => { if (!ids.includes(Number(k)) && demoLi.shares[k].some((g) => own.includes(g))) ids.push(Number(k)); });
      const acc = (id) => demoLi.accounts.find((x) => x.id === id);
      const post = (p) => ({ id: p.id, text: p.text, image: p.image || null, ts: p.ts, comments: p.comments.length, mine: ids.includes(p.account), ad: !!p.ad, pinned: acc(p.account).pinned === p.id, account: pub(acc(p.account)), reacts: Object.assign({}, p.reacts || {}), myReact: (p.my || {})[a.as] || null });
      if (op === 'login') { const x = demoLi.accounts.find((y) => y.name === String(a.name).toLowerCase()); return x && x.pass === a.password ? { ok: true, id: x.id, token: 'li:' + x.id } : { ok: false, reason: 'wrong' }; }
      if (op === 'pending') return { ok: true, data: demoLi.pending || null };
      if (op === 'cancel') { demoLi.pending = null; return { ok: true }; }
      if (op === 'register') { if (!a.email) return { ok: false, reason: 'email' }; demoLi.pending = { name: a.name, email: a.email.includes('@') ? a.email : a.email + '@mail.example', left: 900 }; return { ok: true, email: demoLi.pending.email }; }
      if (op === 'confirm') { if (!demoLi.pending) return { ok: false, reason: 'expired' }; if (a.code !== '123456') return { ok: false, reason: 'code' }; demoLi.pending = null; const x = { id: ++demoLi.seq, name: 'neu' + demoLi.seq, display: 'Neues Konto', verified: false, pass: 'tablet' }; demoLi.accounts.push(x); return { ok: true, id: x.id, token: 'li:' + x.id }; }
      if (op === 'resetStart' || op === 'logout') return { ok: true };
      if (op === 'adopt') return a.name === 'birdy.max' && acc(4).needsEmail ? { ok: true, id: 4, token: 'li:4' } : { ok: false, reason: 'gone' };
      if (op === 'emailStart') { if (!a.email) return { ok: false, reason: 'email' }; acc(a.account).pendingEmail = a.email.includes('@') ? a.email : a.email + '@mail.example'; return { ok: true, email: acc(a.account).pendingEmail }; }
      if (op === 'emailCancel') { acc(a.account).pendingEmail = null; return { ok: true }; }
      if (op === 'emailConfirm') { const x = acc(a.account); if (!x.pendingEmail) return { ok: false, reason: 'expired' }; if (a.code !== '123456') return { ok: false, reason: 'code' }; x.pendingEmail = null; x.needsEmail = false; return { ok: true }; }
      if ((op === 'post' || op === 'comment' || op === 'react' || op === 'reactComment') && acc(a.as) && acc(a.as).needsEmail) return { ok: false, reason: 'needemail' };
      if (op === 'state') return { ok: true, data: { notices: demoLi.noticesSeen ? 0 : 2, max: 3, created: 1, birdy: !own.includes(4) && acc(4).needsEmail && global.__phoneLogin ? [{ name: 'birdy.max', display: 'Max von Birdy', avatar: null }] : [], accounts: ids.map((id) => Object.assign(pub(acc(id)), { needsEmail: !!acc(id).needsEmail, pendingEmail: acc(id).pendingEmail || undefined, own: own.includes(id), via: own.includes(id) ? null : 'max.mustermann', token: own.includes(id) ? 'li:' + id : null, creator: own.includes(id), admin: !own.includes(id) && !!(demoLi.admins || {})[id + ':' + own[0]], followers: Object.keys(demoLi.follows).filter((k) => demoLi.follows[k].includes(id)).length, location: acc(id).location || null, hours: acc(id).hours || null, contact: acc(id).contact || null, posts: demoLi.posts.filter((p) => p.account === id).length })), firms: demoLi.accounts.filter((x) => x.verified).map(pub), trends: [{ tag: 'Folierung', n: 3 }, { tag: 'DelPerro', n: 2 }] } };
      if (op === 'follows') { const x = demoLi.accounts.find((y) => y.name === a.name); if (!x) return { ok: false, reason: 'gone' }; const list = a.kind === 'following' ? (demoLi.follows[x.id] || []) : Object.keys(demoLi.follows).map(Number).filter((k) => demoLi.follows[k].includes(x.id)); return { ok: true, data: list.map((id) => pub(acc(id))) }; }
      if (!ids.length && !['latest', 'feed', 'comments', 'reactions'].includes(op)) return { ok: false, reason: 'session' };
      if (op === 'follow') { const x = demoLi.accounts.find((y) => y.name === a.name); if (!x) return { ok: false, reason: 'gone' }; if (acc(a.as).needsEmail) return { ok: false, reason: 'needemail' }; const mineList = demoLi.follows[a.as] = demoLi.follows[a.as] || []; const at = mineList.indexOf(x.id); if (at >= 0) mineList.splice(at, 1); else mineList.push(x.id); return { ok: true, following: at < 0, followers: Object.keys(demoLi.follows).filter((k) => demoLi.follows[k].includes(x.id)).length }; }
      if (op === 'notices') {
        const t = Math.floor(Date.now() / 1000), first = demoLi.posts[0] ? demoLi.posts[0].id : 1;
        return { ok: true, data: { unread: 2, items: [
          { type: 'comment', ts: t - 240, post: first, snippet: 'Stark, wann geht es los?', fresh: !demoLi.noticesSeen, to: 'max', from: { name: 'jonas', display: 'Jonas Weber' } },
          { type: 'react', detail: 'love', ts: t - 900, post: first, snippet: 'Der erste Beitrag', fresh: !demoLi.noticesSeen, to: 'max', from: { name: 'bennys', display: "Benny's Custom Garage", verified: true } },
          { type: 'follow', ts: t - 7200, fresh: false, to: 'max', from: { name: 'katrin', display: 'Katrin Brandt' } },
          { type: 'creact', detail: 'haha', ts: t - 90000, post: first, snippet: 'Bin dabei', fresh: false, to: 'max', from: { name: 'aylin', display: 'Aylin Yilmaz' } },
        ] } };
      }
      if (op === 'noticesSeen') { demoLi.noticesSeen = true; return { ok: true }; }
      if (op === 'latest') return { ok: true, data: demoLi.posts.length ? post(demoLi.posts[0]) : null };
      if (op === 'feed') {
        let list = demoLi.posts.slice();
        const out = {};
        if (a.profile) { const x = demoLi.accounts.find((y) => y.name === a.profile); if (!x) return { ok: false, reason: 'gone' }; list = list.filter((p) => p.account === x.id); list.sort((p, q) => (x.pinned === q.id) - (x.pinned === p.id)); out.profile = Object.assign(pub(x), { posts: list.length, likes: list.reduce((n, p) => n + Object.values(p.reacts || {}).reduce((m, v) => m + v, 0), 0), since: liNow - 86400 * 140, followers: Object.keys(demoLi.follows).filter((k) => demoLi.follows[k].includes(x.id)).length, followingCount: (demoLi.follows[x.id] || []).length, following: (demoLi.follows[a.as] || []).includes(x.id), location: x.location || null, hours: x.hours || null, contact: x.contact || null }); }
        if (a.filter === 'verified') list = list.filter((p) => acc(p.account).verified);
        if (a.filter === 'following' && !a.profile) list = list.filter((p) => p.account === a.as || (demoLi.follows[a.as] || []).includes(p.account));
        if (a.tag) list = list.filter((p) => p.text.toLowerCase().includes('#' + a.tag.toLowerCase()));
        if (a.q) { list = list.filter((p) => p.text.toLowerCase().includes(a.q.toLowerCase())); out.people = demoLi.accounts.filter((x) => (x.name + x.display).toLowerCase().includes(a.q.toLowerCase())).map(pub); }
        if (!a.profile && !a.tag && !a.q && a.filter !== 'verified') { const ads = demoLi.posts.filter((p) => p.ad).map((p) => Object.assign(post(p), { sponsored: true })); out.posts = list.filter((p) => !p.ad).map(post); if (ads.length && a.filter === 'following') { if (out.posts.length > 4) out.posts.splice(4, 0, ads[0]); } else if (ads.length) out.posts.splice(Math.min(2, out.posts.length), 0, ads[0]); } else out.posts = list.map(post);
        out.more = false;
        return { ok: true, data: out };
      }
      const cmtOf = (id) => { let hit = null; demoLi.posts.forEach((x) => x.comments.forEach((y) => { if (y.id === id) hit = y; })); return hit; };
      if (op === 'reactComment') { const c = cmtOf(a.comment); if (!c) return { ok: false, reason: 'gone' }; c.my = c.my || {}; c.reacts = c.reacts || {}; const cur = c.my[a.as]; if (cur) c.reacts[cur] -= 1; if (a.kind) { c.reacts[a.kind] = (c.reacts[a.kind] || 0) + 1; c.my[a.as] = a.kind; } else delete c.my[a.as]; return { ok: true, kind: a.kind || undefined }; }
      if (op === 'reactions' && a.comment) { const c = cmtOf(a.comment); const out = []; if (c) Object.keys(c.reacts || {}).forEach((k) => { for (let i = 0; i < c.reacts[k]; i += 1) out.push({ kind: k, account: pub(acc(i % 2 ? 2 : 3)) }); }); return { ok: true, data: out }; }
      const p = demoLi.posts.find((x) => x.id === (a.post || a.id));
      if (op === 'reactions') { const mineK = (p.my || {})[1]; const r = Object.assign({}, p.reacts || {}); const out = []; if (mineK) { out.push({ kind: mineK, account: pub(acc(1)) }); r[mineK] -= 1; } Object.keys(r).forEach((k) => { for (let i = 0; i < r[k]; i += 1) out.push({ kind: k, account: pub(acc(i % 2 ? 2 : 3)) }); }); return { ok: true, data: out }; }
      if (op === 'react') { p.my = p.my || {}; p.reacts = p.reacts || {}; const cur = p.my[a.as]; if (cur) p.reacts[cur] -= 1; if (a.kind) { p.reacts[a.kind] = (p.reacts[a.kind] || 0) + 1; p.my[a.as] = a.kind; } else delete p.my[a.as]; return { ok: true, kind: a.kind || undefined }; }
      if (op === 'comments') return { ok: true, data: p.comments.map((c) => ({ id: c.id, text: c.text, ts: c.ts, mine: ids.includes(c.account) || ids.includes(p.account), account: pub(acc(c.account)), reacts: Object.assign({}, c.reacts || {}), myReact: (c.my || {})[a.as] || null })) };
      if (op === 'comment') { p.comments.push({ id: ++demoLi.seq, account: a.as, text: a.text, ts: Math.floor(Date.now() / 1000) }); return { ok: true }; }
      if (op === 'post') { if (!a.text && !a.image) return { ok: false, reason: 'empty' }; if (a.ad && demoLi.posts.some((x) => x.account === a.as && x.ad && Date.now() / 1000 - x.ts < 3600)) return { ok: false, reason: 'adwait', wait: 2400 }; demoLi.posts.unshift({ id: ++demoLi.seq, account: a.as, text: a.text, image: a.image, ad: !!a.ad, ts: Math.floor(Date.now() / 1000), comments: [] }); return { ok: true }; }
      if (op === 'deletePost') { demoLi.posts = demoLi.posts.filter((x) => x.id !== a.id); return { ok: true }; }
      if (op === 'deleteComment') { demoLi.posts.forEach((x) => { x.comments = x.comments.filter((c) => c.id !== a.id); }); return { ok: true }; }
      if (op === 'update') { const x = acc(a.account); x.display = a.display; x.bio = a.bio; x.avatar = a.avatar; x.cover = a.cover; x.accent = a.accent; x.location = a.location; x.hours = a.hours; x.contact = a.contact; return { ok: true }; }
      if (op === 'pin') { const hit = demoLi.posts.find((y) => y.id === a.post); if (!hit) return { ok: false, reason: 'gone' }; const x = acc(hit.account); x.pinned = x.pinned === hit.id ? null : hit.id; return { ok: true, pinned: x.pinned === hit.id }; }
      if (op === 'shares') return { ok: true, owner: own.includes(a.account), data: (demoLi.shares[a.account] || []).map((id) => Object.assign(pub(acc(id)), { role: (demoLi.admins || {})[a.account + ':' + id] ? 'admin' : 'member' })) };
      if (op === 'shareRole') { demoLi.admins = demoLi.admins || {}; demoLi.admins[a.account + ':' + a.grantee] = !!a.admin; return { ok: true }; }
      if (op === 'share') { const x = demoLi.accounts.find((y) => y.name === a.name); if (!x) return { ok: false, reason: 'unknown' }; (demoLi.shares[a.account] = demoLi.shares[a.account] || []).push(x.id); if (a.admin) { demoLi.admins = demoLi.admins || {}; demoLi.admins[a.account + ':' + x.id] = true; } return { ok: true }; }
      if (op === 'unshare') { demoLi.shares[a.account] = (demoLi.shares[a.account] || []).filter((id) => id !== a.grantee); return { ok: true }; }
      if (op === 'password') return { ok: true, token: 'li:' + a.account };
      return { ok: true };
    };
    const sNow = Math.floor(Date.now() / 1000);
    const netMock = (demo) => {
      const pub = (x) => ({ username: x.username, display: x.display, avatar: x.avatar || null, bio: x.bio || null, verified: !!x.verified, private: false, followers: x.followers || 0, followingCount: x.followingCount || 0, posts: x.posts });
      const acc = (u) => demo.accounts.find((x) => x.username === u);
      return (op, a) => {
        demo.logged = demo.logged || [];
        const keep = (x) => { if (x && !demo.logged.includes(x.username)) demo.logged.push(x.username); return x; };
        if (op === 'login') { const x = acc(String(a.username).toLowerCase()); return x && a.password === 'tablet' ? { ok: true, token: 'net:' + keep(x).username, me: pub(x) } : { ok: false, reason: 'wrong' }; }
        if (op === 'logout') { demo.logged = demo.logged.filter((u) => u !== String(a.token || '').slice(4)); return { ok: true }; }
        if (op === 'resume') { const x = acc(String(a.token || '').slice(4)) || acc(demo.logged[0]) || (global.__phoneLogin ? demo.accounts[0] : null); return x ? { ok: true, token: 'net:' + keep(x).username, me: pub(x) } : { ok: true }; }
        const me = acc(String(a.token || '').slice(4));
        if (!me) return { ok: false, reason: 'session' };
        if (op === 'accounts') return { ok: true, data: demo.logged.map(acc).filter(Boolean).map((x) => Object.assign(pub(x), { current: x === me })) };
        if (op === 'switch') { const x = demo.logged.includes(a.username) && acc(a.username); return x ? { ok: true, token: 'net:' + x.username, me: pub(x) } : { ok: false, reason: 'gone' }; }
        if (op === 'me') return { ok: true, data: pub(me) };
        if (op === 'profile') { const x = acc(a.username); if (!x) return { ok: false, reason: 'gone' }; return { ok: true, data: Object.assign(pub(x), { me: x === me, following: (me.follows || []).includes(x.username), followsMe: false, requested: false, visible: true }) }; }
        if (op === 'follow') { me.follows = me.follows || []; const at = me.follows.indexOf(a.username); if (at >= 0) me.follows.splice(at, 1); else me.follows.push(a.username); return { ok: true, following: at < 0 }; }
        if (op === 'people') return { ok: true, data: demo.accounts.filter((x) => (x.username + x.display).toLowerCase().includes(String(a.q).toLowerCase())).map(pub) };
        if (op === 'notifications') return { ok: true, data: demo.notes.map((n) => Object.assign({ display: acc(n.from).display, avatar: null, verified: !!acc(n.from).verified }, n)) };
        if (op === 'dms') { const seen = {}; const list = []; demo.dms.slice().reverse().forEach((m) => { if (m.a !== me.username && m.b !== me.username) return; const p = m.a === me.username ? m.b : m.a; if (seen[p]) return; seen[p] = 1; list.push({ username: p, display: acc(p).display, last: m.text, ts: m.ts, mine: m.a === me.username }); }); return { ok: true, data: list }; }
        if (op === 'thread') { const x = acc(a.username); if (!x) return { ok: false, reason: 'gone' }; return { ok: true, data: { partner: pub(x), messages: demo.dms.filter((m) => (m.a === me.username && m.b === x.username) || (m.b === me.username && m.a === x.username)).map((m, i) => ({ id: i, mine: m.a === me.username, text: m.text, images: m.images || [], ts: m.ts })) } }; }
        if (op === 'send') { demo.dms.push({ a: me.username, b: a.username, text: a.text, images: a.images, ts: Math.floor(Date.now() / 1000) }); return { ok: true }; }
        return demo.extra(op, a, me, pub, acc);
      };
    };
    const tile = (c1, c2) => 'data:image/svg+xml,' + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="600" height="600"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${c1}"/><stop offset="1" stop-color="${c2}"/></linearGradient></defs><rect width="600" height="600" fill="url(#g)"/></svg>`);
    const demoInsta = {
      accounts: [
        { username: 'maxm', display: 'Max Mustermann', bio: 'Los Santos. Autos. Kaffee.', followers: 148, followingCount: 96, posts: 1, follows: ['lscustoms'] },
        { username: 'lscustoms', display: 'Los Santos Customs', verified: true, followers: 2210, followingCount: 31, posts: 2 },
        { username: 'katrinb', display: 'Katrin Brandt', followers: 301, followingCount: 220, posts: 1 },
      ],
      notes: [{ from: 'katrinb', type: 'like_photo', ref: 'p1', ts: sNow - 300 }, { from: 'lscustoms', type: 'follow', ref: null, ts: sNow - 4000 }],
      dms: [{ a: 'katrinb', b: 'maxm', text: 'Schönes Foto!', ts: sNow - 900 }],
      seq: 10,
      posts: [
        { id: 'p3', u: 'lscustoms', images: [tile('#ff9a3d', '#d4520a'), tile('#4aa8ff', '#14457d')], caption: 'Frisch foliert. Was sagt ihr?', location: 'Burton', ts: sNow - 1500, likes: 64, liked: false, cmts: [{ id: 'c1', u: 'katrinb', text: 'Mega!', ts: sNow - 900 }] },
        { id: 'p2', u: 'katrinb', images: [tile('#9b82ff', '#4b2fd0')], caption: 'Sonnenuntergang am Pier', location: 'Del Perro', ts: sNow - 7000, likes: 22, liked: true, cmts: [] },
        { id: 'p1', u: 'maxm', images: [tile('#3fbf6f', '#147a3d')], caption: 'Mein Elegy nach der Wäsche', ts: sNow - 90000, likes: 9, liked: false, cmts: [] },
        { id: 'p0', u: 'lscustoms', images: [tile('#f2b84b', '#a5660a')], caption: 'Neue Felgen eingetroffen', ts: sNow - 190000, likes: 31, liked: false, cmts: [] },
      ],
    };
    demoInsta.extra = (op, a, me, pub, acc) => {
      const out = (p) => ({ id: p.id, images: p.images, caption: p.caption, location: p.location || null, likes: p.likes, comments: p.cmts.length, liked: p.liked, ts: p.ts, account: pub(acc(p.u)) });
      const p = demoInsta.posts.find((x) => x.id === a.id);
      if (op === 'feed') { let list = demoInsta.posts.slice(); if (a.user) list = list.filter((x) => x.u === a.user); else if (a.mode !== 'explore') list = list.filter((x) => x.u === me.username || (me.follows || []).includes(x.u)); return { ok: true, data: { posts: list.map(out), more: false } }; }
      if (op === 'view') return p ? { ok: true, data: { post: out(p), comments: p.cmts.map((c) => ({ id: c.id, text: c.text, ts: c.ts, mine: c.u === me.username || p.u === me.username, account: pub(acc(c.u)) })) } } : { ok: false, reason: 'gone' };
      if (op === 'post') { demoInsta.posts.unshift({ id: 'n' + (++demoInsta.seq), u: me.username, images: a.images, caption: a.caption, location: a.location, ts: Math.floor(Date.now() / 1000), likes: 0, liked: false, cmts: [] }); return { ok: true }; }
      if (op === 'like') { p.liked = !p.liked; p.likes += p.liked ? 1 : -1; return { ok: true, liked: p.liked }; }
      if (op === 'comment') { p.cmts.push({ id: 'c' + (++demoInsta.seq), u: me.username, text: a.text, ts: Math.floor(Date.now() / 1000) }); return { ok: true }; }
      if (op === 'removeComment') { demoInsta.posts.forEach((x) => { x.cmts = x.cmts.filter((c) => c.id !== a.id); }); return { ok: true }; }
      if (op === 'remove') { demoInsta.posts = demoInsta.posts.filter((x) => x.id !== a.id); return { ok: true }; }
      return { ok: false, reason: 'error' };
    };
    const instaMock = netMock(demoInsta);
    const demoAds = {
      seq: 50,
      pages: [
        { id: 12, number: '555-4400', title: 'Abschleppdienst 24/7', text: 'Wir holen dich überall in Los Santos ab. Faire Preise, schnelle Anfahrt.', images: [], price: null, ts: sNow - 1800 },
        { id: 11, number: '555-0100', title: 'Suche Mechaniker', text: 'Werkstatt in Burton sucht Verstärkung. Erfahrung mit Tuning erwünscht.', images: [], price: null, ts: sNow - 9000, mine: true },
        { id: 10, number: '555-7730', title: 'Umzugshilfe', text: 'Transporter mit Fahrer, stundenweise buchbar.', images: [], price: 250, ts: sNow - 86000 },
      ],
      market: [
        { id: 22, number: '555-1842', title: 'Sultan RS, top gepflegt', text: 'Scheckheftgepflegt, frischer TÜV, Felgen neu.', images: [tile('#4aa8ff', '#14457d'), tile('#ff9a3d', '#d4520a')], price: 185000, ts: sNow - 2400 },
        { id: 21, number: '555-2210', title: 'Designer-Sofa', text: 'Kaum benutzt, nur Abholung in Rockford Hills.', images: [tile('#9b82ff', '#4b2fd0')], price: 4200, ts: sNow - 40000 },
        { id: 20, number: '555-0100', title: 'Werkzeugkoffer', text: 'Komplettes Set, ideal für Einsteiger.', images: [], price: 350, ts: sNow - 120000, mine: true },
      ],
    };
    const adsMock = (app, op, a) => {
      if (op === 'list') { let list = demoAds[app].slice(); if (a.mine) list = list.filter((x) => x.mine); if (a.q) list = list.filter((x) => (x.title + x.text).toLowerCase().includes(a.q.toLowerCase())); return { ok: true, data: { posts: list, more: false, phone: true } }; }
      if (op === 'create') { if ((a.title || '').length < 3 || !a.text) return { ok: false, reason: 'empty' }; if (app === 'market' && a.price == null) return { ok: false, reason: 'price' }; demoAds[app].unshift({ id: ++demoAds.seq, number: '555-0100', title: a.title, text: a.text, images: a.images || [], price: a.price, ts: Math.floor(Date.now() / 1000), mine: true }); return { ok: true }; }
      if (op === 'remove') { demoAds[app] = demoAds[app].filter((x) => x.id !== a.id); return { ok: true }; }
      return { ok: false, reason: 'error' };
    };
    const demoDark = { seq: 5, channels: { gold: { locked: false, members: 14, msgs: [{ id: 1, sender: 'swht', text: 'na dann sind wir uns ja einig', ts: sNow - 4000 }, { id: 2, sender: 'ghost', text: 'wer hat Ware?', ts: sNow - 600 }] }, hafen: { locked: true, members: 5, msgs: [] } } };
    const darkMock = (op, a) => {
      if (op === 'login') return a.password === 'tablet' ? { ok: true, token: 'dc:' + a.username, me: { username: a.username } } : { ok: false, reason: 'wrong' };
      if (op === 'logout') return { ok: true };
      if (op === 'resume') { const u = String(a.token || '').slice(3) || (global.__phoneLogin ? 'ghost' : ''); return u ? { ok: true, token: 'dc:' + u, me: { username: u } } : { ok: true }; }
      const me = String(a.token || '').slice(3);
      if (!me) return { ok: false, reason: 'session' };
      if (op === 'me') return { ok: true, data: { username: me } };
      if (op === 'channels') return { ok: true, data: Object.keys(demoDark.channels).map((n) => { const c = demoDark.channels[n], l = c.msgs[c.msgs.length - 1]; return { name: n, locked: c.locked, members: c.members, last: l ? l.text : null, sender: l ? l.sender : null, ts: l ? l.ts : null }; }) };
      if (op === 'join') { const n = String(a.name || '').trim(); if (n.length < 2) return { ok: false, reason: 'name' }; const created = !demoDark.channels[n]; if (created) demoDark.channels[n] = { locked: !!a.password, members: 1, msgs: [] }; return { ok: true, name: n, created }; }
      if (op === 'leave') { delete demoDark.channels[a.name]; return { ok: true }; }
      const c = demoDark.channels[a.channel];
      if (!c) return { ok: false, reason: 'gone' };
      if (op === 'messages') return { ok: true, data: { channel: a.channel, messages: c.msgs.map((m) => Object.assign({ mine: m.sender === me }, m)), more: false } };
      if (op === 'send') { c.msgs.push({ id: ++demoDark.seq, sender: me, text: a.text, ts: Math.floor(Date.now() / 1000) }); return { ok: true }; }
      return { ok: false, reason: 'error' };
    };
    const demoSpark = {
      deck: [{ id: 'a', name: 'Lena', age: 27, bio: 'Kaffee, Strand und schnelle Autos.', photos: [tile('#ff7854', '#fd267a'), tile('#9b82ff', '#4b2fd0')] }, { id: 'b', name: 'Mia', age: 24, bio: 'Neu in der Stadt.', photos: [tile('#4aa8ff', '#14457d')] }],
      matches: [{ id: 'm1', name: 'Sara', photo: tile('#3fbf6f', '#147a3d'), last: 'Bis morgen!', ts: sNow - 700, mine: false, unread: true, msgs: [{ id: 1, mine: true, text: 'Hey, Lust auf einen Kaffee?', images: [], ts: sNow - 900 }, { id: 2, mine: false, text: 'Bis morgen!', images: [], ts: sNow - 700 }] }],
    };
    const sparkMock = (op, a) => {
      if (op === 'me') return { ok: true, data: { name: 'Max', age: 31, bio: '', photos: [] } };
      if (op === 'deck') return { ok: true, data: demoSpark.deck.slice() };
      if (op === 'swipe') { const c = demoSpark.deck.find((x) => x.id === a.id); demoSpark.deck = demoSpark.deck.filter((x) => x.id !== a.id); if (a.liked && c && c.id === 'a') { demoSpark.matches.unshift({ id: 'm' + c.id, name: c.name, photo: c.photos[0], last: null, ts: sNow, mine: false, unread: false, msgs: [] }); return { ok: true, match: true }; } return { ok: true, match: false }; }
      if (op === 'matches') return { ok: true, data: demoSpark.matches.map((m) => ({ id: m.id, name: m.name, photo: m.photo, last: m.last, ts: m.ts, mine: m.mine, unread: m.unread })) };
      const m = demoSpark.matches.find((x) => x.id === a.id);
      if (!m) return { ok: false, reason: 'gone' };
      if (op === 'messages') { m.unread = false; return { ok: true, data: { messages: m.msgs, partner: { name: m.name, age: 26, bio: 'Tierärztin, liebt Roadtrips.', photos: [m.photo] } } }; }
      if (op === 'send') { m.msgs.push({ id: Date.now(), mine: true, text: a.text, images: [], ts: Math.floor(Date.now() / 1000) }); m.last = a.text; m.mine = true; m.ts = Math.floor(Date.now() / 1000); return { ok: true }; }
      return { ok: false, reason: 'error' };
    };
    const calAt = (day, h, m) => { const d = new Date(); d.setDate(d.getDate() + day); d.setHours(h, m, 0, 0); const p = (n) => (n < 10 ? '0' : '') + n; return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(h)}:${p(m)}:00`; };
    const demoCal = { seq: 20, invites: [{ id: 9, title: 'Grillabend bei Jonas', start_time: calAt(2, 19, 0), status: 'pending' }], events: [
      { id: 1, title: 'Schichtübergabe', description: 'Übergabe der laufenden Aufträge.', location: 'Los Santos Customs', start_time: calAt(0, 18, 0), end_time: calAt(0, 18, 30), all_day: false, color: '#3b82f6', category: 'work', recurrence: 'none', recurrence_end: null, reminder_minutes: 15, visibility: 'private', is_owner: true, participants: [{ identifier: 'a', is_owner: true, status: 'accepted', display_name: 'Max Mustermann' }, { identifier: 'b', is_owner: false, status: 'pending', display_name: 'Jonas Weber' }] },
      { id: 2, title: 'Geburtstag Katrin', description: '', location: '', start_time: calAt(3, 0, 0), end_time: null, all_day: true, color: '#ec4899', category: 'personal', recurrence: 'yearly', recurrence_end: null, reminder_minutes: 1440, visibility: 'private', is_owner: true, participants: [] },
      { id: 3, title: 'Werkstattbesprechung', description: 'Wöchentliche Runde.', location: 'Büro', start_time: calAt(1, 9, 0), end_time: calAt(1, 9, 30), all_day: false, color: '#64748b', category: 'meeting', recurrence: 'weekly', recurrence_end: null, reminder_minutes: 30, visibility: 'job', job_label: 'Los Santos Customs', is_owner: false, participants: [] },
      { id: 4, title: 'TÜV Sultan RS', description: '', location: 'Ride Out Customs', start_time: calAt(0, 10, 0), end_time: calAt(0, 11, 0), all_day: false, color: '#f59e0b', category: 'reminder', recurrence: 'none', recurrence_end: null, reminder_minutes: 60, visibility: 'private', is_owner: true, participants: [] },
      { id: 5, title: 'Urlaub', description: '', location: 'Paleto Bay', start_time: calAt(6, 0, 0), end_time: calAt(8, 0, 0), all_day: true, color: '#22c55e', category: 'personal', recurrence: 'none', recurrence_end: null, reminder_minutes: null, visibility: 'private', is_owner: true, participants: [] },
    ] };
    const calMock = (name, d) => {
      if (name === 'getConfig') return { colors: ['#3b82f6', '#ef4444', '#22c55e', '#f59e0b', '#a855f7', '#14b8a6', '#ec4899', '#64748b'], categories: ['personal', 'work', 'reminder', 'meeting', 'other'], recurrenceTypes: ['none', 'daily', 'weekly', 'monthly', 'yearly'], reminderMinutes: [0, 5, 10, 15, 30, 60, 120, 1440], maxTitleLength: 100, maxDescriptionLength: 500, maxLocationLength: 150, defaultReminderMinutes: 15, job: { name: 'lsc', label: 'Los Santos Customs' } };
      if (name === 'getEvents') return { ok: true, data: demoCal.events.filter((e) => (e.end_time || e.start_time) >= d.from && e.start_time <= d.to) };
      if (name === 'getPendingInvites') return { ok: true, data: demoCal.invites };
      if (name === 'getContacts') return [{ name: 'Jonas Weber', number: '5557730' }, { name: 'Katrin Brandt', number: '5552210' }];
      if (name === 'createEvent') { if (!d.title) return { ok: false, error: 'invalid_title' }; demoCal.events.push(Object.assign({ id: ++demoCal.seq, is_owner: true, participants: [] }, d)); return { ok: true, data: demoCal.seq }; }
      if (name === 'updateEvent') { Object.assign(demoCal.events.find((e) => e.id === d.id), d.payload); return { ok: true }; }
      if (name === 'deleteEvent') { demoCal.events = demoCal.events.filter((e) => e.id !== d.id); return { ok: true }; }
      if (name === 'respondInvite') { demoCal.invites = demoCal.invites.filter((i) => i.id !== d.id); return { ok: true }; }
      if (name === 'inviteParticipant') { demoCal.events.find((e) => e.id === d.id).participants.push({ identifier: 'x' + Date.now(), is_owner: false, status: 'pending', display_name: 'Nummer ' + d.phoneNumber }); return { ok: true }; }
      if (name === 'removeParticipant') { const e = demoCal.events.find((x) => x.id === d.id); e.participants = e.participants.filter((p) => p.identifier !== d.identifier); return { ok: true }; }
      return { ok: false, error: 'not_found' };
    };
    const bankMock = (op, a) => {
      if (op === 'login') return a.pin === '1234' ? { ok: false, reason: 'default' } : (a.pin === '0000' ? { ok: false, reason: 'wrong' } : { ok: true, token: 'demo' });
      if (op === 'setPin' || op === 'changePin') return { ok: true, token: 'demo' };
      if (op === 'data') return { ok: true, data: JSON.parse(JSON.stringify(demo)) };
      const bills = global.__bills = global.__bills || { seq: 40, list: [
        { id: 31, from: 'J-LSC', to: 'LS-4821-0087', fromName: 'Los Santos Customs', toName: 'Max Mustermann', amount: 1850, reason: 'Reparatur Sultan RS', due: Date.now() + 3 * 864e5, status: 'pending', created: Date.now() - 2 * 864e5 },
        { id: 30, from: 'J-POLICE', to: 'LS-4821-0087', fromName: 'LSPD', toName: 'Max Mustermann', amount: 600, reason: 'Bußgeld Geschwindigkeit', due: Date.now() - 864e5, status: 'pending', created: Date.now() - 9 * 864e5, noDecline: true },
        { id: 28, from: 'LS-1111-2222', to: 'LS-4821-0087', fromName: 'Katrin Brandt', toName: 'Max Mustermann', amount: 250, reason: 'Fotoshooting', due: Date.now() - 6 * 864e5, status: 'paid', created: Date.now() - 12 * 864e5 },
        { id: 33, from: 'J-LSC', to: 'LS-7730-0001', fromName: 'Los Santos Customs', toName: 'Jonas Weber', amount: 4200, reason: 'Folierung', due: Date.now() + 5 * 864e5, status: 'pending', created: Date.now() - 864e5, canRecall: true },
        { id: 27, from: 'LS-4821-0087', to: 'LS-7730-0001', fromName: 'Max Mustermann', toName: 'Jonas Weber', amount: 90, reason: 'Auslage Tanken', due: Date.now() - 2 * 864e5, status: 'declined', created: Date.now() - 8 * 864e5 },
      ] };
      const mineIn = (v) => v.to === 'LS-4821-0087' || v.to === 'J-LSC', mineOut = (v) => v.from === 'LS-4821-0087' || v.from === 'J-LSC';
      if (op === 'invoices') return { ok: true, data: { accounts: [{ iban: 'J-LSC', label: 'Los Santos Customs', type: 'job' }, { iban: 'LS-4821-0087', label: 'Privatkonto', type: 'personal' }], received: JSON.parse(JSON.stringify(bills.list.filter(mineIn))), sent: JSON.parse(JSON.stringify(bills.list.filter(mineOut))), days: a.days, all: true } };
      if (op === 'invoicesAll') return { ok: true, data: bills.list.map((v, i) => Object.assign({ score: [820, 430, 610, 500, 700][i % 5], grade: ['A', 'E', 'C', 'D', 'B'][i % 5], days: Math.max(0, Math.round((Date.now() - v.created) / 864e5)) }, v)) };
      if (op === 'score') return /^LS-/i.test(a.iban) ? { ok: true, data: { iban: a.iban.toUpperCase(), label: a.iban.toUpperCase() === 'LS-7730-0001' ? 'Jonas Weber' : 'Privatkonto', score: 640, grade: 'C' } } : { ok: false, reason: 'unknown' };
      if (op === 'nearby') return { ok: true, data: [{ name: 'Jonas Weber', iban: 'LS-7730-0001', distance: 1.4 }, { name: 'Katrin Brandt', iban: 'LS-1111-2222', distance: 3.2 }] };
      if (op === 'action') {
        const bill = bills.list.find((v) => v.id === (a.args || {}).id);
        if (a.name === 'payInvoice' && bill) bill.status = 'paid';
        if (a.name === 'declineInvoice' && bill) bill.status = 'declined';
        if (a.name === 'recallInvoice' && bill) { bill.status = 'recalled'; bill.canRecall = false; }
        if (a.name === 'sendInvoice') bills.list.unshift({ id: ++bills.seq, from: a.args.from, to: a.args.to, fromName: a.args.from === 'J-LSC' ? 'Los Santos Customs' : 'Max Mustermann', toName: a.args.to, amount: a.args.amount, reason: a.args.reason || 'Rechnung', due: a.args.due, status: 'pending', created: Date.now(), canRecall: a.args.from === 'J-LSC' });
        if (a.name === 'payInvoice' && demo.invoices.find((v) => v.id === a.args.id)) demo.invoices.find((v) => v.id === a.args.id).status = 'paid';
        if (a.name === 'transfer') { demo.accounts[0].balance -= a.args.amount; demo.transactions.unshift({ id: now, from: a.args.from, to: a.args.to, amount: a.args.amount, type: 'transfer', reason: a.args.reason, time: Date.now() }); }
        return { ok: true };
      }
      return { ok: true };
    };
    const reopen = () => global.postMessage({ type: 'open', data: mock() }, '*');
    document.body.classList.add('is-preview');
    global.TabletMock = (name, data) => {
      if (name === 'save') { try { global.localStorage.setItem(KEY, JSON.stringify(data)); } catch (e) { return { ok: false }; } return { ok: true }; }
      if (name === 'nearby') return [2, 3];
      if (name === 'widgets') {
        return { ok: true, data: {
          email: { logged: true, unread: 1, items: [{ sender: 'k.brandt@mail.example', subject: 'Termin am Freitag' }] },
          lifeinvader: { post: { display: 'Los Santos Customs', verified: true, text: 'Heute **offen** bis 22 Uhr', ts: Math.floor(Date.now() / 1000) - 900 } },
        } };
      }
      if (name === 'launch') { T.toast(T.t('ui_boot_preview'), T.t('ui_boot_preview_launch'), 'trophy'); return { ok: true }; }
      if (name === 'close') { setTimeout(reopen, 600); }
      if (name === 'rpc' && data.app === 'bank') return bankMock(data.op, data.args);
      if (name === 'rpc' && data.app === 'instapic') return instaMock(data.op, data.args || {});
      if (name === 'rpc' && (data.app === 'pages' || data.app === 'market')) return adsMock(data.app, data.op, data.args || {});
      if (name === 'rpc' && data.app === 'darkchat') return darkMock(data.op, data.args || {});
      if (name === 'rpc' && data.app === 'spark') return sparkMock(data.op, data.args || {});
      if (name === 'rpc' && data.app === 'notes') {
        const now = Math.floor(Date.now() / 1000);
        const g = global.__notes = global.__notes || { seq: 5, list: [{ id: 3, title: 'Einkauf', text: 'Wasser\nBrot\nMotoröl 5W-30', ts: now - 3600 }, { id: 2, title: 'Schichtplan', text: 'Mo früh, Di frei, Mi spät', ts: now - 90000 }] };
        const a = data.args || {};
        if (data.op === 'list') return { ok: true, data: JSON.parse(JSON.stringify(g.list)) };
        if (data.op === 'save') { let n = g.list.find((y) => y.id === a.id); if (!n) { n = { id: ++g.seq }; g.list.unshift(n); } n.title = a.title || 'Neue Notiz'; n.text = a.text || ''; n.ts = now; return { ok: true, id: n.id, title: n.title, ts: now }; }
        if (data.op === 'remove') { g.list = g.list.filter((y) => y.id !== a.id); return { ok: true }; }
        return { ok: false, reason: 'error' };
      }
      if (name === 'rpc' && data.app === 'gallery') {
        const now = Math.floor(Date.now() / 1000);
        const svg = (c, t) => 'data:image/svg+xml,' + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="640" height="420"><rect width="640" height="420" fill="${c}"/><text x="320" y="225" font-size="44" font-family="Arial" fill="#fff" text-anchor="middle">${t}</text></svg>`);
        const g = global.__gallery = global.__gallery || { seq: 20, items: ['#2d6cdf|Vespucci', '#2f9e5b|Chiliad', '#e67e22|Sonnenuntergang', '#8e44ad|Vinewood', '#16a085|Paleto', '#d6336c|Del Perro', '#34495e|Hafen'].map((x, i) => ({ id: 19 - i, link: svg(x.split('|')[0], x.split('|')[1]), ts: now - i * 5400, kind: i === 2 ? 'import' : i === 4 ? 'selfie' : null, video: false, fav: i === 1 })) };
        const a = data.args || {};
        if (data.op === 'albums') return { ok: true, data: { albums: [{ id: 1, title: 'Urlaub', count: 2 }], all: g.items.length, fav: g.items.filter((x) => x.fav).length, video: 0 } };
        if (data.op === 'list') { let list = g.items.slice(); if (a.filter === 'fav') list = list.filter((x) => x.fav); if (a.filter === 'video') list = []; if (a.filter === 'album') list = list.slice(0, 2); return { ok: true, data: { items: JSON.parse(JSON.stringify(list)), more: false, last: null } }; }
        if (data.op === 'add') { g.items.unshift({ id: ++g.seq, link: a.link, ts: now, kind: 'import', video: /\.(mp4|webm)$/i.test(a.link), fav: false }); return { ok: true, id: g.seq }; }
        const hit = g.items.find((x) => x.id === a.id);
        if (data.op === 'favourite') { if (hit) hit.fav = !!a.on; return { ok: true }; }
        if (data.op === 'remove') { g.items = g.items.filter((x) => x.id !== a.id); return { ok: !!hit, reason: 'gone' }; }
        return { ok: false, reason: 'error' };
      }
      if (name === 'rpc' && data.app === 'games') {
        const g = global.__games = global.__games || { snake: { best: 0, top: [{ name: 'Katrin Brandt', score: 310 }, { name: 'Jonas Weber', score: 140 }] }, pairs: { best: 0, top: [] }, bricks: { best: 0, top: [{ name: 'Jonas Weber', score: 420 }] }, code: { best: 0, top: [{ name: 'Katrin Brandt', score: 700 }] } };
        const a = data.args || {};
        if (data.op === 'submit' && a.score > 0) { const e = g[a.game] = g[a.game] || { best: 0, top: [] }; e.best = Math.max(e.best, a.score); e.top = e.top.filter((r) => !r.me).concat({ name: 'Max Mustermann', score: e.best, me: true }).sort((p, q) => q.score - p.score).slice(0, 5); }
        return { ok: true, data: JSON.parse(JSON.stringify(g)) };
      }
      if (name === 'rpc' && data.app === 'lifeinvader') return liMock(data.op, data.args || {});
      if (name === 'rpc' && data.app === 'mail') return mailMock(data.op, data.args || {});
      if (name === 'rpc' && data.app === 'contacts') return contactsMock(data.op, data.args);
      if (name === 'rpc' && data.app === 'garage') return data.op === 'route' ? { ok: true, x: 0, y: 0 } : { ok: true, data: { vehicles: demoVehicles } };
      if (name === 'rpc' && data.app === 'workshop' && data.op === 'export') return { ok: true, data: { workshop: 'Ride Out Customs', days: (data.args || {}).days || 30, more: !(data.args || {}).before, orders: demoOrders.map((o, i) => Object.assign({}, o, { customer: ['Max Mustermann', 'Jonas "JJ" Weber', 'Katrin; Brandt'][i % 3], created: '2026-11-1' + (i % 5) + ' 14:2' + i, updated: '2026-11-14 18:05', discount: i === 1 })) } };
      if (name === 'rpc' && data.app === 'workshop') return data.op === 'route' ? { ok: true, x: 0, y: 0 } : { ok: true, data: { orders: demoOrders, staff: true, boss: true } };
      if (name === 'mechBoard' || name === 'mechLeave') return { ok: true };
      if (name === 'calendar') return calMock(data.name, data.data || {});
      if (name === 'calInvite') { const results = {}; (data.addresses || []).forEach((a) => { results[a] = /fremd/.test(a) ? 'unknown' : 'ok'; }); return { ok: true, results }; }
      if (name === 'embedPage') return fetch({ calendar: '_cal/phone.html', workshop: '_mech/index.html' }[data.id] || 'none').then((r) => (r.ok ? r.text() : null)).then((html) => ({ ok: !!html, html })).catch(() => ({ ok: false }));
      if (name === 'vehicleLabels') return { sultanrs: 'Sultan RS', elegy: 'Elegy RH8', bati: 'Bati 801' };
      return {};
    };
    reopen();
  }
})(window);
