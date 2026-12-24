(function () {
  const host = window.parent;
  const T = host && host !== window ? host.Tablet : null;
  const note = document.getElementById('emb-msg');
  const id = new URLSearchParams(location.search).get('app');

  const DEFS = {};

  DEFS.workshop = {
    name: () => T.t('ui_embed_workshop'),
    source: 'te_mechanic',
    dir: 'html/',
    test: '_mech/',
    back: '#0c0f0d',
    css: `
      html, body.te, #root{ background:#141518 !important; }
      html{ font-size:17px; }
      :root, body.te{
        --te-bg:#141518; --te-panel:#141518; --te-panel-2:#1b1d21; --te-raised:#22252a; --te-inset:#0f1012;
        --te-accent:#ff7a1a; --te-accent-hi:#ff9447; --te-accent-lo:#d9620f; --te-accent-ink:#1a0d02;
        --te-accent-wash:rgba(255,122,26,.14); --te-accent-edge:rgba(255,122,26,.45);
        --te-hairline:rgba(236,238,241,.09); --te-hairline-hard:rgba(236,238,241,.16);
        --te-font-ui:"Segoe UI","Helvetica Neue",Arial,sans-serif; --te-font-display:"Segoe UI","Helvetica Neue",Arial,sans-serif;
      }
      .mech-scene{ padding:0 !important; }
      .te-panel--tablet{ position:relative; width:100% !important; height:100% !important; max-width:none !important; max-height:none !important; padding-left:330px;
        border:0 !important; border-radius:0 !important; box-shadow:none !important; opacity:1 !important; transform:none !important;
        background:linear-gradient(90deg,#1b1d21 0,#1b1d21 329px,#2e3238 329px,#2e3238 330px,#141518 330px) !important; }
      .te-panel--tablet > canvas, .te-panel--tablet > .te-rail, .te-panel--tablet > .te-masthead .te-masthead__scale, .te-panel--tablet > .te-masthead .te-masthead__right{ display:none !important; }
      .te-panel--tablet > .te-masthead{ position:absolute; left:0; top:60px; width:330px; min-height:0; padding:8px 18px; border:0; background:none; }
      .te-panel--tablet > .te-masthead h1{ font-size:20px; font-weight:400; }
      .te-panel--tablet > .te-masthead + .te-tabs{ position:absolute; left:0; top:128px; bottom:0; width:330px; flex-direction:column; gap:4px; padding:8px 14px; overflow:auto; border:0; }
      .te-panel--tablet > .te-masthead + .te-tabs .te-tab{ justify-content:flex-start; width:100%; height:46px; flex-shrink:0; padding:0 14px; border-radius:10px; font-size:15px; }
      .te-panel--tablet > .te-masthead + .te-tabs .te-tab.is-active{ background:#22252a; color:#eceef1; box-shadow:inset 3px 0 0 #ff7a1a; }
      .te-panel--tablet > .te-masthead + .te-tabs ~ *{ margin-left:8px; margin-right:8px; }
      .te-panel--tablet > .te-masthead + .te-tabs + *{ margin-top:10px; }
      .te-panel--tablet > .te-list{ gap:8px; padding-top:10px; }
      .te-panel--tablet > .te-list > .te-item{ flex-shrink:0; background:#22252a; border:1px solid #2e3238; border-radius:12px; }
      .te-panel--tablet > .mech-foot{ margin:0 !important; padding-bottom:20px; }
      .mech-scene--left{ align-items:stretch !important; justify-items:stretch !important; }
      .te-panel--card{ width:100% !important; height:100% !important; max-width:none !important; max-height:none !important;
        display:grid !important; grid-template-columns:330px minmax(0,1fr); grid-template-rows:60px auto auto auto minmax(0,1fr) auto;
        border:0 !important; border-radius:0 !important; box-shadow:none !important; opacity:1 !important; transform:none !important;
        background:linear-gradient(90deg,#1b1d21 0,#1b1d21 329px,#2e3238 329px,#2e3238 330px,#141518 330px) !important; }
      .te-panel--card > .te-masthead{ grid-column:1; grid-row:2; padding:8px 18px 14px; }
      .te-panel--card > .te-masthead h1{ font-size:20px; font-weight:400; }
      .te-panel--card > .te-masthead .te-masthead__scale, .te-panel--card > .te-masthead .te-masthead__right, .te-panel--card > .te-rail{ display:none !important; }
      .te-panel--card > .te-mesh-field{ grid-column:1; grid-row:3; }
      .te-panel--card > .mech-card__block{ grid-column:1; grid-row:4; padding-top:14px; }
      .te-panel--card > .mech-card__steps{ grid-column:2; grid-row:1 / 6; padding:26px 32px 20px; }
      .te-panel--card > .mech-card__steps > .te-label{ display:block; margin-bottom:12px !important; font-size:13px; }
      .te-panel--card .mech-step{ background:#22252a; border:1px solid #2e3238; border-radius:12px; padding:12px 16px; margin-bottom:8px; }
      .te-panel--card > .mech-foot{ grid-column:2; grid-row:6; padding:14px 32px 20px; }
    `,
    setup(def, live) {
      const no = (id) => T.t('ui_embed_order_no', { id: Number(id) || '?' });
      // Only actions the page starts with one click: cancelling and declining already ask on their button.
      // What is asked follows from the data of the call, never from the text of a button.
      const ASK = {
        completeOrder: (d) => (d.again === true
          ? { title: T.t('ui_embed_rebill_title'), text: T.t('ui_embed_rebill_text', { order: no(d.orderId) }), label: T.t('ui_embed_bill') }
          : { title: T.t('ui_embed_complete_title'), text: T.t('ui_embed_complete_text', { order: no(d.orderId) }), label: T.t('ui_embed_complete') }),
        handOverVehicle: (d) => ({ title: T.t('ui_embed_handover_title'), text: T.t('ui_embed_handover_text', { order: no(d.orderId) }), label: T.t('ui_embed_handover') }),
        removeAgreedDiscount: () => ({ title: T.t('ui_embed_discount_title'), text: T.t('ui_embed_discount_text'), label: T.t('ui_embed_delete'), danger: true }),
      };
      const realFetch = window.fetch.bind(window);
      const prefix = `https://${def.source}/`;
      window.fetch = (url, init) => {
        const name = typeof url === 'string' && url.indexOf(prefix) === 0 ? url.slice(prefix.length) : null;
        if (!name || !ASK[name] || !T.confirm) return realFetch(url, init);
        let data = {};
        try { data = JSON.parse((init && init.body) || '{}') || {}; } catch (e) { data = {}; }
        // te_mechanic's page stops its own time limit while this is set
        window.teHostAsking = true;
        return T.confirm(ASK[name](data)).finally(() => { window.teHostAsking = false; }).then((yes) => {
          if (yes) return live ? realFetch(url, init) : new Response(JSON.stringify({ ok: true }));
          return new Response(JSON.stringify({ ok: false, reason: '' }), { headers: { 'Content-Type': 'application/json' } });
        });
      };
      if (!live) return;
      if (!window.invokeNative) window.invokeNative = function () {};
      window.GetParentResourceName = () => def.source;
    },
    ready() {
      setTimeout(() => {
        if (!T.boardReady) return;
        T.boardReady().then((res) => {
          if (!res) return;
          let n = 0;
          const push = () => {
            n += 1;
            window.postMessage(res.data, '*');
            if (res.extra) window.postMessage(res.extra, '*');
            setTimeout(() => { if (!document.querySelector('.te-panel') && n < 8) push(); }, 350);
          };
          push();
        });
      }, 150);
    },
  };

  const def = DEFS[id];
  const nameOf = () => (typeof def.name === 'function' ? def.name() : def.name);
  // without the host tablet there is no text source, so this one message stays fixed
  const fail = () => { if (note) note.textContent = T ? T.t('ui_embed_unavailable', { name: def ? nameOf() : T.t('ui_embed_the_app') }) : 'This app is unavailable right now.'; };
  if (!T || !def) { fail(); return; }
  if (note) note.textContent = T.t('ui_embed_loading', { name: nameOf() });
  document.documentElement.style.background = def.back;

  const live = !!T.RES;
  const base = live ? `https://cfx-nui-${def.source}/${def.dir}` : new URL(def.test, location.href).href;
  if (def.setup) def.setup(def, live);

  const addScript = (node) => new Promise((resolve) => {
    const s = document.createElement('script');
    if (node.getAttribute('src')) {
      s.src = node.getAttribute('src');
      s.onload = resolve;
      s.onerror = resolve;
      document.body.appendChild(s);
    } else {
      s.textContent = node.textContent;
      document.body.appendChild(s);
      resolve();
    }
  });

  T.post('embedPage', { id }).then(async (res) => {
    if (!res || !res.ok || typeof res.html !== 'string') { fail(); return; }
    const doc = new DOMParser().parseFromString(res.html, 'text/html');
    const b = document.createElement('base');
    b.href = base;
    document.head.appendChild(b);
    doc.querySelectorAll('link[rel="stylesheet"], style').forEach((n) => {
      const copy = document.importNode(n, true);
      copy.removeAttribute('crossorigin');
      document.head.appendChild(copy);
    });
    const own = document.createElement('style');
    own.textContent = def.css || '';
    document.head.appendChild(own);
    const scripts = Array.from(doc.querySelectorAll('script'));
    scripts.forEach((s) => s.remove());
    document.body.className = doc.body.className;
    document.body.innerHTML = doc.body.innerHTML;
    for (const s of scripts) await addScript(s);
    document.dispatchEvent(new Event('DOMContentLoaded'));
    if (def.ready) def.ready();
  }).catch(fail);
})();
