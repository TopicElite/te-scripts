Tablet.panes({ root: '.ip--dm', master: '.ip-dmlist', detail: '.ip-chat', open: '.ip-dm, .ip-prof [data-act="msg"]', empty: '.ip-none--big', back: () => Tablet.t('ui_social_messages') });
Tablet.shareable({ name: 'Instapic', item: '.ip-card', host: '.ip-card__acts', title: '.ip-card__head .ip-trunc', text: '.ip-card__body p', image: 'img[data-pic], .ip-card__pic img, .ip-card > img', refAttr: 'data-post', refPrefix: 'p:' });
Tablet.shareable({ name: 'Instapic', item: '.ip-view', host: '.ip-view__side > .ip-card__acts', title: '.ip-view__side .ip-card__head .ip-trunc', text: '.ip-cmts > .ip-cmt:first-child p', image: 'img[data-pic]', refAttr: 'data-post', refPrefix: 'p:' });
Tablet.shareable({ name: 'Instapic', prefix: '@', item: '.ip-prof', host: '.ip-prof__top', title: '.ip-prof__name', text: '.ip-prof__bio', image: '.ip-prof img', ref: '.ip-prof__name' });
App.on((data) => {
  const raw = data && typeof data.open === 'string' ? data.open : '';
  const post = (raw.match(/^p:(\d+)$/) || [])[1];
  const name = post ? '' : raw.replace(/[^\w.\-]/g, '').slice(0, 40);
  if (!name && !post) return;
  let tries = 0;
  const go = () => {
    const root = document.querySelector('.ip:not(.ip--login)');
    if (!root) { tries += 1; if (tries < 25) setTimeout(go, 250); return; }
    const box = document.createElement('div');
    box.hidden = true;
    if (post) box.dataset.post = post;
    const link = document.createElement('button');
    if (post) link.dataset.act = 'open'; else link.dataset.user = name;
    box.appendChild(link);
    root.appendChild(box); link.click(); box.remove();
  };
  go();
});
(function (T) {
  if (!T.phone) return;
  let streams = [], at = 0, off = false;
  const initials = (name) => String(name || '?').split(/\s+/).filter(Boolean).map((x) => x[0]).join('').slice(0, 2).toUpperCase();
  const liveHtml = () => streams.map((s) => `<div class="ip-st ph-livest"><button class="ip-st__av" data-live="${Number(s.id)}"><span class="ip-ring is-live"><span class="ph-liveav">${T.esc(initials(s.name))}</span></span><i class="ph-livebadge">LIVE</i></button><span>${T.esc(s.name)}</span></div>`).join('');
  const place = (row) => {
    row.querySelectorAll('.ph-livest').forEach((n) => n.remove());
    const first = row.querySelector('.ip-st');
    if (first) first.insertAdjacentHTML('afterend', liveHtml()); else row.insertAdjacentHTML('afterbegin', liveHtml());
  };
  const apply = (view) => {
    const row = view.querySelector('.ip > .ip-main .ip-stories');
    if (!row) return;
    place(row);
    if (Date.now() - at > 8000) {
      at = Date.now();
      T.rpc('instapic', 'live', {}).then((r) => { streams = r && r.ok && Array.isArray(r.data) ? r.data : []; off = !!(r && r.off); const el = document.querySelector('.ip-stories'); if (el) place(el); });
    }
  };
  T.storyChoice = (story, post) => {
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_instapic_create')}</b><span></span></div>
      <div class="sh-pad ph-ways">${post ? `<button class="ph-way" data-way="post"><span class="ph-way__ic ph-way__ic--post">${T.ic('plus')}</span><span>${T.t('ui_instapic_post_kind')}</span></button>` : ''}<button class="ph-way" data-way="story"><span class="ph-way__ic ph-way__ic--story">${T.ic('image')}</span><span>${T.t('ui_instapic_story')}</span></button>${off ? '' : `<button class="ph-way" data-way="live"><span class="ph-way__ic ph-way__ic--live">${T.ic('camera')}</span><span>${T.t('ui_instapic_live')}</span></button>`}</div>`,
    (root, close) => {
      root.addEventListener('click', (e) => {
        const way = e.target.closest('[data-way]');
        if (!way) return;
        close();
        if (way.dataset.way === 'post') post(); else if (way.dataset.way === 'story') story(); else App.live({ start: true });
      });
    }, 'ip-sheet');
  };
  const chrome = (view) => {
    const root = view.querySelector('.ip');
    if (!root || root.classList.contains('ip--login')) return;
    if (!root.querySelector(':scope > .ph-head')) {
      const head = document.createElement('header');
      head.className = 'ph-head';
      const name = root.querySelector('.ip-prof__name');
      const ver = name && name.parentNode.querySelector('.ip-ver');
      head.innerHTML = `${name ? `<b class="ph-head__user"><span>${T.esc(name.textContent)}</span>${ver ? ver.outerHTML : ''}</b>` : '<div class="ip-logo">Instapic</div>'}<button class="ip-ico ${root.classList.contains('ip--dm') ? 'is-on' : ''}" data-tab="dm" title="${T.t('ui_instapic_nav_dm')}">${T.ic('send')}</button>`;
      root.insertBefore(head, root.firstChild);
    }
    const top = root.querySelector('.ip-prof__top');
    const out = top && top.querySelector('[data-act="logout"]');
    if (out && !top.querySelector('.ph-accs')) {
      const btn = document.createElement('button');
      btn.className = 'ip-btn ip-btn--grey ph-accs';
      btn.dataset.acc = 'toggle';
      btn.innerHTML = `${T.ic('people')}<span>${T.t('ui_instapic_accounts')}</span>`;
      out.before(btn);
    }
  };
  T.after.push(chrome);
  T.after.push(apply);
  setInterval(() => { const view = document.getElementById('view'); if (view && document.querySelector('.ip-stories')) { at = 0; apply(view); } }, 10000);
  document.addEventListener('click', (e) => {
    const on = e.target.closest('[data-live]');
    if (on) { e.stopPropagation(); App.live({ id: Number(on.dataset.live) }); }
  }, true);
})(window.Tablet);
