(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const REASONS = ['nophone', 'empty', 'price', 'photo', 'limit', 'busy', 'gone', 'error'];
  const reason = (code) => T.t('ui_ads_reason_' + (REASONS.includes(code) ? code : 'error'));
  const tx = (k, v) => esc(T.t(k, v));

  function board(cfg) {
    const APP = cfg.app;
    const A = { owner: null, posts: null, more: false, mine: false, q: '', phone: true };
    const active = () => st.open && st.app === APP;
    const rerender = () => { if (active()) T.render(); };
    const why = (res) => reason(res && res.reason);
    const money = (n) => (n == null ? (cfg.many ? '' : T.t('ui_ads_price_on_request')) : T.money(n));
    const ago = (ts) => {
      const d = Math.max(0, Math.floor(Date.now() / 1000) - (Number(ts) || 0));
      if (d < 3600) return T.t('ui_ads_ago_min', { n: Math.max(1, Math.floor(d / 60)) });
      if (d < 86400) return T.t('ui_ads_ago_hour', { n: Math.floor(d / 3600) });
      return T.date(new Date(ts * 1000), { day: '2-digit', month: '2-digit', year: 'numeric' });
    };
    const key = () => [A.mine, A.q].join('|');

    const load = (append) => {
      const want = key();
      const before = append && A.posts && A.posts.length ? A.posts[A.posts.length - 1].id : null;
      T.rpc(APP, 'list', { mine: A.mine, q: A.q, before }).then((res) => {
        if (want !== key()) return;
        if (!res.ok) { A.posts = A.posts || []; rerender(); return; }
        A.posts = append && A.posts ? A.posts.concat(res.data.posts) : res.data.posts;
        A.more = res.data.more;
        A.phone = res.data.phone;
        rerender();
      });
    };

    function detail(p) {
      let at = 0;
      T.modal(`<div class="sh-head"><button class="sh-link" data-close>${tx('ui_ads_close')}</button><b>${esc(cfg.name)}</b>${p.mine || T.isMod(APP) ? `<button class="sh-link sh-link--red" data-del>${tx('ui_ads_delete')}</button>` : '<span></span>'}</div>
        <div class="ad-detail">${p.images.length ? `<div class="ad-detail__pic"><img src="${esc(p.images[0])}" alt="" data-big>${p.images.length > 1 ? `<div class="ad-thumbs">${p.images.map((u, i) => `<img src="${esc(u)}" alt="" data-thumb="${i}">`).join('')}</div>` : ''}</div>` : ''}
          <div class="ad-detail__body"><h2>${esc(p.title)}</h2><div class="ad-price">${esc(money(p.price))}</div><p>${esc(p.text)}</p>
            <div class="ad-contact">${ic('person')}<div><span>${tx('ui_ads_contact')}</span><b>${esc(p.number)}</b></div></div><div class="ad-when">${ago(p.ts)}${p.mine ? ` · ${tx('ui_ads_yours')}` : ''}</div></div></div>`,
      (root, close) => {
        root.querySelectorAll('img').forEach((img) => img.addEventListener('error', () => img.remove()));
        root.addEventListener('click', (e) => {
          const th = e.target.closest('[data-thumb]');
          if (th) { at = Number(th.dataset.thumb); const big = root.querySelector('[data-big]'); if (big) big.src = p.images[at]; return; }
          if (e.target.closest('[data-del]')) {
            T.rpc(APP, 'remove', { id: p.id }).then((res) => {
              if (!res.ok) { T.toast(cfg.name, why(res), cfg.icon); return; }
              close();
              A.posts = (A.posts || []).filter((x) => x.id !== p.id);
              rerender();
            });
          }
        });
      }, `ad-sheet ad-sheet--${cfg.cls}`);
    }

    function createSheet() {
      const draft = { images: [] }, max = cfg.many ? 4 : 1;
      T.modal(`<div class="sh-head"><button class="sh-link" data-close>${tx('ui_common_cancel')}</button><b>${tx('ui_ads_create')}</b><button class="sh-link" data-ok><b>${tx('ui_ads_publish')}</b></button></div>
        <div class="sh-pad ad-form"><input class="sh-in sh-in--box" maxlength="50" placeholder="${tx('ui_ads_title')}" data-f="title">
          <textarea class="sh-in sh-in--box ad-area" maxlength="1000" placeholder="${tx('ui_ads_description')}" data-f="text"></textarea>
          <input class="sh-in sh-in--box" maxlength="10" inputmode="numeric" placeholder="${tx(cfg.many ? 'ui_ads_price' : 'ui_ads_price_optional')}" data-f="price">
          <div class="ad-picks" data-picks></div>
          <p class="sh-text" style="margin:0">${tx('ui_ads_phone_hint')}</p><p class="bk-err" data-err></p></div>`,
      (root, close) => {
        const picks = root.querySelector('[data-picks]'), err = root.querySelector('[data-err]'), v = (f) => root.querySelector(`[data-f="${f}"]`).value;
        const draw = () => { picks.innerHTML = draft.images.map((u, i) => `<span><img src="${esc(u)}" alt=""><button data-un="${i}">${ic('close')}</button></span>`).join('') + (draft.images.length < max ? `<button class="ad-pickadd" data-add>${ic('image')}<span>${tx('ui_ads_photo')}</span></button>` : ''); global.TabletIcons.mount(picks); };
        draw();
        let busy = false;
        root.addEventListener('click', (e) => {
          const un = e.target.closest('[data-un]');
          if (un) { draft.images.splice(Number(un.dataset.un), 1); draw(); return; }
          if (e.target.closest('[data-add]')) { T.photoPicker((link) => { if (!draft.images.includes(link)) draft.images.push(link); draw(); }); return; }
          if (!e.target.closest('[data-ok]') || busy) return;
          const raw = v('price').replace(/[^\d]/g, '');
          busy = true;
          T.rpc(APP, 'create', { title: v('title'), text: v('text'), price: raw === '' ? null : Number(raw), images: draft.images }).then((res) => {
            busy = false;
            if (!res.ok) { err.textContent = why(res); return; }
            close();
            T.toast(cfg.name, T.t('ui_ads_online'), cfg.icon);
            load(false);
          });
        });
      }, `ad-sheet ad-sheet--${cfg.cls}`);
    }

    T.views[APP] = () => {
      if (A.owner !== st.me.key) { A.owner = st.me.key; A.posts = null; A.mine = false; A.q = ''; }
      if (!A.posts) load(false);
      const el = T.h(`<div class="ad ad--${cfg.cls}">
        <header class="ad-top"><div class="ad-logo">${cfg.logo}</div>
          <label class="ad-search">${ic('search')}<input placeholder="${tx(cfg.search)}" maxlength="40" value="${esc(A.q)}" data-q></label>
          <button class="ad-btn" data-act="new">${ic('plus')}${tx('ui_ads_create')}</button></header>
        <div class="ad-tabs"><button class="${!A.mine ? 'is-on' : ''}" data-mine="0">${tx('ui_ads_all')}</button><button class="${A.mine ? 'is-on' : ''}" data-mine="1">${tx('ui_ads_mine')}</button>${A.q ? `<span class="ad-sub">${tx('ui_ads_search_label', { q: A.q })}</span>` : ''}</div>
        <div class="ad-body">${A.posts ? (A.posts.length ? `<div class="ad-grid">${A.posts.map((p, i) => `<article class="ad-card" data-i="${i}">
            ${p.images.length ? `<div class="ad-card__pic"><img src="${esc(p.images[0])}" alt="" data-pic></div>` : (cfg.many ? `<div class="ad-card__pic ad-card__pic--none">${ic('image')}</div>` : '')}
            <div class="ad-card__body"><b class="ad-card__title">${esc(p.title)}</b><div class="ad-price">${esc(money(p.price))}</div><p>${esc(p.text)}</p>
              <div class="ad-card__foot"><span>${ic('person')}${esc(p.number)}</span><span>${ago(p.ts)}</span></div></div></article>`).join('')}</div>` : `<div class="ad-none">${tx(A.mine ? (A.phone ? 'ui_ads_none_mine' : 'ui_ads_reason_nophone') : A.q ? 'ui_ads_none_found' : 'ui_ads_none')}</div>`) : `<div class="ad-none">${tx('ui_ads_loading')}</div>`}
          ${A.more ? `<button class="ad-more" data-act="more">${tx('ui_ads_more')}</button>` : ''}</div>
      </div>`);
      el.querySelectorAll('img[data-pic]').forEach((img) => img.addEventListener('error', () => { img.parentNode.classList.add('ad-card__pic--none'); img.remove(); }));
      el.querySelector('[data-q]').addEventListener('keydown', (e) => { if (e.key === 'Enter') { A.q = e.target.value.trim(); A.posts = null; T.render(); } });
      el.addEventListener('click', (e) => {
        const tab = e.target.closest('[data-mine]');
        if (tab) { A.mine = tab.dataset.mine === '1'; A.posts = null; T.render(); return; }
        const a = e.target.closest('[data-act]');
        if (a) { if (a.dataset.act === 'new') createSheet(); else if (a.dataset.act === 'more') load(true); return; }
        const card = e.target.closest('[data-i]');
        if (card && A.posts[Number(card.dataset.i)]) detail(A.posts[Number(card.dataset.i)]);
      });
      return el;
    };

    T.tick[APP] = () => {
      const focus = document.activeElement;
      if (document.querySelector('#screen > .ad-sheet') || (focus && focus.matches('.ad input'))) return;
      if (A.posts && A.posts.length <= 24) load(false);
    };
  }

  board({ app: 'pages', cls: 'yp', name: 'YellowPages', icon: 'book', many: false, search: 'ui_ads_search_pages', logo: '<span>Yellow</span>Pages' });
  board({ app: 'market', cls: 'mp', name: 'Marketplace', icon: 'tag', many: true, search: 'ui_ads_search_market', logo: 'Marketplace' });
})(window);
