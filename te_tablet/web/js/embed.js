(function (global) {
  const T = global.Tablet;
  const live = { id: null, frame: null };

  T.embedFrame = (id, frame) => { live.id = id; live.frame = frame; };
  T.frameScale = () => {
    const f = live.frame, s = T.scale || 1;
    if (!f || !f.dataset.own) return;
    f.style.inset = 'auto';
    f.style.left = '0';
    f.style.top = '0';
    f.style.width = `${100 * s}%`;
    f.style.height = `${100 * s}%`;
    f.style.transformOrigin = '0 0';
    f.style.transform = `scale(${1 / s})`;
    if (f.contentWindow) f.contentWindow.postMessage({ kitScale: s }, '*');
  };
  // Corners of the tablet for a page in a frame: what its own apps use, i.e. the tokens of the operator theme.
  const RADII = ['panel', 'ctrl', 'chip', 'btn-sm', 'btn', 'btn-lg', 'switch'];
  T.frameRadii = () => {
    const cs = getComputedStyle(document.getElementById('screen') || document.documentElement);
    return RADII.map((k) => `${k}:${cs.getPropertyValue(`--te-r-${k}`).trim() || '0'}`).join(',');
  };
  T.views.frame = (app) => {
    const el = T.h('<div class="emb emb--app"><iframe class="emb-frame" allow="clipboard-write"></iframe></div>');
    const frame = el.querySelector('iframe');
    const page = String(app.page || '').replace(/^\/+/, '');
    const own = app.resource === 'te_apps';
    const query = `tablet=1&theme=${T.isDark() ? 'dark' : 'light'}&text=${T.textScale()}${T.festive && T.festive() ? '&festive=1' : ''}&radii=${encodeURIComponent(T.frameRadii())}${own ? `&scale=${T.scale || 1}` : ''}`;
    if (own) frame.dataset.own = '1';
    frame.src = T.RES ? `https://cfx-nui-${app.resource}/${page}?${query}` : `_apps/${app.id}/index.html?${query}`;
    frame.dataset.key = `${app.resource}/${page}`;
    frame.addEventListener('load', () => { if (T.st.open && frame.isConnected) frame.focus(); });
    live.id = app.id;
    live.frame = frame;
    T.frameScale();
    T.frameTone = null;
    T.frameBar = null;
    if (T.st.open) T.post('appShown', { id: app.id });
    T.leave[app.id] = () => T.post('appLeft', { id: app.id });
    return el;
  };
  T.keptFrame = (app) => {
    const f = live.frame;
    const page = String(app.page || '').replace(/^\/+/, '');
    if (!app.keep || live.id !== app.id || !f || !f.isConnected || f.dataset.key !== `${app.resource}/${page}`) return null;
    const win = f.closest('.appwin');
    if (!win) return null;
    if (T.st.open) {
      T.post('appShown', { id: app.id });
      if (f.contentWindow) f.contentWindow.postMessage({ tablet: 'shown' }, '*');
      setTimeout(() => { if (f.isConnected) f.focus(); }, 0);
    }
    return win;
  };
  global.addEventListener('keydown', (e) => {
    const f = live.frame, scr = document.getElementById('screen');
    if (!f || !f.isConnected || !T.st.open || !scr || scr.dataset.app !== live.id) return;
    if (!(e.ctrlKey || e.metaKey) || e.altKey || String(e.key || '').length !== 1) return;
    e.preventDefault();
    f.focus();
    if (f.contentWindow) f.contentWindow.postMessage({ tablet: 'key', key: String(e.key).toLowerCase(), ctrl: true, shift: e.shiftKey }, '*');
  });
  const paintBar = () => {
    const scr = document.getElementById('screen');
    if (!scr) return;
    const dark = T.frameTone !== 'light';
    scr.style.setProperty('--frame-bar', T.frameBar || (dark ? '#000000' : '#f3f5f8'));
    scr.style.setProperty('--frame-ink', dark ? '#eceef1' : '#1f2328');
    if (scr.dataset.app === live.id && scr.classList.contains('is-app')) scr.dataset.bar = 'frame';
  };
  global.addEventListener('message', (e) => {
    const m = e.data, f = live.frame;
    if (!m || typeof m !== 'object' || typeof m.tabletApp !== 'string' || !f || !f.isConnected || e.source !== f.contentWindow) return;
    if (m.tabletApp === 'close') T.close();
    else if (m.tabletApp === 'key') T.tabletKey({ down: m.down === true, code: m.code, key: m.key, typing: m.typing === true, mod: m.mod === true });
    else if (m.tabletApp === 'home') T.go('home');
    else if (m.tabletApp === 'open' && m.id === 'workshop') { if (T.workshopSelect && Number(m.arg) > 0) T.workshopSelect(Number(m.arg)); T.go('workshop'); }
    else if (m.tabletApp === 'tone') {
      T.frameTone = m.dark ? 'dark' : 'light';
      T.frameBar = typeof m.bar === 'string' && /^#[0-9a-f]{6}$/i.test(m.bar) ? m.bar : (m.dark ? '#000000' : '#f3f5f8');
      paintBar();
      T.homebar();
    }
    else if (m.tabletApp === 'toast') T.toast(String(m.title || '').slice(0, 60), String(m.text || '').slice(0, 200), 'info');
    else if (m.tabletApp === 'photo') T.photoPicker((link) => { if (f.isConnected) f.contentWindow.postMessage({ tablet: 'photo', id: m.id, link }, '*'); });
  });
  T.onEmbed = (msg) => {
    if (msg.app === 'calendar') { if (T.onCalendar) T.onCalendar(msg.data); return; }
    const f = live.frame;
    if (!f || !f.isConnected || !f.contentWindow) { live.frame = null; return; }
    if (msg.app !== live.id) return;
    f.contentWindow.postMessage(msg.data, '*');
  };
})(window);
