(function () {
  const resource = location.hostname.replace(/^cfx-nui-/, '');
  const query = new URLSearchParams(location.search);
  const listeners = [];
  const waiting = {};
  let seq = 0;

  const tell = (what, more) => window.parent.postMessage(Object.assign({ tabletApp: what }, more || {}), '*');
  const tellKey = (k) => {
    if (window.parent === window || !k) return;
    tell('key', { down: k.down === true, code: String(k.code || '').slice(0, 24), key: String(k.key || '').slice(0, 24), typing: k.typing === true, mod: k.mod === true });
  };
  const typing = (el) => {
    if (!el || !el.tagName) return false;
    if (el.isContentEditable) return true;
    if (el.tagName === 'TEXTAREA' || el.tagName === 'SELECT') return true;
    return el.tagName === 'INPUT' && ['checkbox', 'radio', 'range', 'button', 'color'].indexOf(el.type) < 0;
  };
  ['keydown', 'keyup'].forEach((type) => document.addEventListener(type, (e) => {
    if (!e.repeat) tellKey({ down: type === 'keydown', code: e.code, key: e.key, typing: typing(e.target), mod: e.ctrlKey || e.altKey || e.metaKey });
  }, true));

  window.addEventListener('message', (e) => {
    if (e.source !== window.parent) {
      const m = e.data;
      if (m && m.tabletApp === 'key' && Array.prototype.some.call(document.querySelectorAll('iframe'), (f) => f.contentWindow === e.source)) tellKey(m);
      return;
    }
    const m = e.data;
    if (m && m.tablet === 'photo') {
      const done = waiting[m.id];
      delete waiting[m.id];
      if (done) done(m.link);
      return;
    }
    listeners.forEach((fn) => fn(m));
  });

  window.TabletApp = {
    inTablet: query.get('tablet') === '1' && window.parent !== window,
    resource,
    theme: query.get('theme') === 'light' ? 'light' : 'dark',
    textScale: Number(query.get('text')) || 100,
    post(name, data) {
      return fetch(`https://${resource}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
      }).then((r) => r.json());
    },
    on(fn) { listeners.push(fn); },
    close() { tell('close'); },
    home() { tell('home'); },
    toast(title, text) { tell('toast', { title, text }); },
    tone(dark, bar) { tell('tone', { dark: !!dark, bar: typeof bar === 'string' ? bar : undefined }); },
    photo(done) { seq += 1; waiting[seq] = done; tell('photo', { id: seq }); },
  };

  document.documentElement.dataset.theme = window.TabletApp.theme;
})();
