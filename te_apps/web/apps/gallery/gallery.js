(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'gallery';
  const REASON_CODES = ['nophone', 'link', 'exists', 'busy', 'gone', 'error'];
  const V = { owner: null, filter: 'all', album: null, items: null, more: false, last: null, info: null, sel: null, loading: false, error: '', confirm: 0 };

  const why = (res) => { const r = res && res.reason; return T.t('ui_gallery_err_' + (REASON_CODES.includes(r) ? r : 'error')); };
  const active = () => st.open && st.app === APP;
  const rerender = () => { if (active()) T.render(); };
  const say = (text) => T.toast(T.t('ui_gallery_title'), text, 'image');
  const when = (ts) => T.date(new Date((Number(ts) || 0) * 1000), { day: '2-digit', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit' });

  const sync = () => {
    if (V.owner === st.me.key) return;
    V.owner = st.me.key;
    V.filter = 'all'; V.album = null; V.items = null; V.more = false; V.last = null; V.info = null; V.sel = null; V.loading = false; V.error = '';
  };

  const loadInfo = () => T.rpc(APP, 'albums').then((res) => { if (res.ok) { V.info = res.data; rerender(); } });
  const load = (append) => {
    if (V.loading) return;
    V.loading = true;
    const want = `${V.filter}|${V.album}`;
    T.rpc(APP, 'list', { filter: V.filter, album: V.album, before: append ? V.last : null }).then((res) => {
      V.loading = false;
      if (want !== `${V.filter}|${V.album}`) { load(false); return; }
      if (!res.ok) { V.error = why(res); V.items = V.items || []; rerender(); return; }
      V.error = '';
      V.items = append && V.items ? V.items.concat(res.data.items) : res.data.items;
      V.more = res.data.more;
      V.last = res.data.last;
      rerender();
    });
  };
  const pick = (filter, album) => { V.filter = filter; V.album = album || null; V.items = null; V.sel = null; V.last = null; T.render(); load(false); };

  function addSheet() {
    const hosts = Array.isArray(st.photoHosts) ? st.photoHosts : [];
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_gallery_add_title'))}</b><span></span></div>
      <div class="sh-pad"><p class="ct-sub" style="margin:0 0 10px">${esc(T.t('ui_gallery_add_text'))}</p>
        <div class="ct-linkrow"><input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_gallery_link_placeholder'))}" maxlength="500" autocomplete="off" spellcheck="false" data-link><button class="ct-linkbtn" data-ok>${esc(T.t('ui_gallery_add'))}</button></div>
        <p class="ct-err" data-err></p></div>`,
    (root, close) => {
      const input = root.querySelector('[data-link]'), err = root.querySelector('[data-err]');
      const go = () => {
        const link = input.value.trim();
        let url = null;
        try { url = new URL(link); } catch (e) { url = null; }
        const host = url ? url.hostname.toLowerCase() : '';
        if (!url || url.protocol !== 'https:' || !hosts.some((h) => host === h || host.endsWith('.' + h))) { err.textContent = T.t('ui_gallery_err_host', { hosts: hosts.join(', ') || T.t('ui_gallery_approved_sites') }); return; }
        if (!/\.(png|jpe?g|webp|gif|mp4|webm)$/i.test(url.pathname)) { err.textContent = T.t('ui_gallery_err_not_media'); return; }
        err.textContent = '';
        T.rpc(APP, 'add', { link }).then((res) => {
          if (!res.ok) { err.textContent = why(res); return; }
          close();
          say(T.t('ui_gallery_toast_added'));
          V.items = null;
          loadInfo();
          load(false);
        });
      };
      root.querySelector('[data-ok]').addEventListener('click', go);
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); });
      setTimeout(() => input.focus(), 60);
    }, 'ct-sheet');
  }

  T.views[APP] = () => {
    sync();
    if (!V.items && !V.loading) load(false);
    if (!V.info) loadInfo();
    const info = V.info || { albums: [], all: 0, fav: 0, video: 0 };
    const album = V.filter === 'album' ? info.albums.find((a) => a.id === V.album) : null;
    const title = V.filter === 'fav' ? T.t('ui_gallery_favorites') : V.filter === 'video' ? T.t('ui_gallery_videos') : album ? album.title : T.t('ui_gallery_all');
    const items = V.items || [];
    const at = V.sel == null ? -1 : items.findIndex((x) => x.id === V.sel);
    const cur = at >= 0 ? items[at] : null;
    const nav = (id, label, glyph, count, on) => `<button class="gl-nav ${on ? 'is-on' : ''}" data-filter="${id}">${ic(glyph)}<span>${esc(label)}</span><i>${Number(count) || 0}</i></button>`;

    const el = T.h(`<div class="gl">
      <aside class="gl-side"><div class="gl-title">${esc(T.t('ui_gallery_title'))}</div>
        ${nav('all', T.t('ui_gallery_all'), 'image', info.all, V.filter === 'all')}
        ${nav('fav', T.t('ui_gallery_favorites'), 'star', info.fav, V.filter === 'fav')}
        ${nav('video', T.t('ui_gallery_videos'), 'play', info.video, V.filter === 'video')}
        ${info.albums.length ? `<div class="gl-side__h">${esc(T.t('ui_gallery_albums'))}</div>${info.albums.map((a) => `<button class="gl-nav ${V.filter === 'album' && V.album === a.id ? 'is-on' : ''}" data-album="${Number(a.id)}">${ic('grid')}<span>${esc(a.title)}</span><i>${Number(a.count) || 0}</i></button>`).join('')}` : ''}
        <div class="gl-sp"></div>
        <button class="gl-add" data-act="add">${ic('plus')}${esc(T.t('ui_gallery_add_link'))}</button>
      </aside>
      <section class="gl-main">
        <div class="gl-head"><b>${esc(title)}</b><span>${V.items ? esc(items.length === 1 ? T.t('ui_gallery_items_one', { n: 1 }) : T.t('ui_gallery_items_other', { n: T.num(items.length) + (V.more ? '+' : '') })) : ''}</span></div>
        ${V.error ? `<div class="gl-none">${esc(V.error)}</div>` : !V.items ? `<div class="gl-none">${esc(T.t('ui_gallery_loading'))}</div>` : !items.length ? `<div class="gl-none">${esc(T.t('ui_gallery_empty'))}</div>` : `<div class="gl-grid">${items.map((x) => `<button class="gl-thumb" data-id="${Number(x.id)}">${x.video ? `<span class="gl-vid">${ic('play')}</span>` : `<img src="${esc(x.link)}" alt="" loading="lazy" data-img>`}${x.fav ? `<i class="gl-fav">${ic('star')}</i>` : ''}</button>`).join('')}</div>
        ${V.more ? `<button class="gl-more" data-act="more">${esc(T.t('ui_gallery_load_older'))}</button>` : ''}`}
      </section>
      ${cur ? `<div class="gl-view">
        <div class="gl-view__bar"><button class="gl-link" data-act="back">‹ ${esc(title)}</button><span>${esc(when(cur.ts))}${['import', 'selfie', 'screenshot'].includes(cur.kind) ? ' · ' + esc(T.t('ui_gallery_kind_' + cur.kind)) : ''}</span>
          <div class="gl-view__acts"><button class="gl-ico ${cur.fav ? 'is-on' : ''}" title="${esc(T.t(cur.fav ? 'ui_gallery_unfavorite' : 'ui_gallery_favorite'))}" data-act="fav">${ic('star')}</button><button class="gl-ico gl-ico--red" data-act="del">${ic('trash')}<span>${V.confirm === cur.id ? esc(T.t('ui_gallery_confirm_delete')) : ''}</span></button></div></div>
        <div class="gl-view__stage"><button class="gl-step" data-act="prev" ${at > 0 ? '' : 'disabled'}>‹</button>${cur.video ? `<video src="${esc(cur.link)}" controls autoplay></video>` : `<img src="${esc(cur.link)}" alt="" data-big>`}<button class="gl-step" data-act="next" ${at < items.length - 1 ? '' : 'disabled'}>›</button></div>
        <div class="gl-view__foot"><input readonly value="${esc(cur.link)}" data-url></div>
      </div>` : ''}
    </div>`);

    el.querySelectorAll('[data-img]').forEach((img) => img.addEventListener('error', () => { const b = img.parentNode; img.remove(); b.classList.add('is-broken'); }));
    const url = el.querySelector('[data-url]');
    if (url) url.addEventListener('focus', () => url.select());

    el.addEventListener('click', (e) => {
      const f = e.target.closest('[data-filter]');
      if (f) { pick(f.dataset.filter); return; }
      const al = e.target.closest('[data-album]');
      if (al) { pick('album', Number(al.dataset.album)); return; }
      const th = e.target.closest('[data-id]');
      if (th) { V.sel = Number(th.dataset.id); V.confirm = 0; T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      switch (a.dataset.act) {
        case 'add': addSheet(); break;
        case 'more': load(true); break;
        case 'back': V.sel = null; V.confirm = 0; T.render(); break;
        case 'prev': if (at > 0) { V.sel = items[at - 1].id; V.confirm = 0; T.render(); } break;
        case 'next': if (at < items.length - 1) { V.sel = items[at + 1].id; V.confirm = 0; T.render(); } break;
        case 'fav':
          if (!cur) break;
          T.rpc(APP, 'favourite', { id: cur.id, on: !cur.fav }).then((res) => {
            if (!res.ok) { say(why(res)); return; }
            cur.fav = !cur.fav;
            if (V.info) V.info.fav = Math.max(0, (Number(V.info.fav) || 0) + (cur.fav ? 1 : -1));
            rerender();
          });
          break;
        case 'del':
          if (!cur) break;
          if (V.confirm !== cur.id) { V.confirm = cur.id; T.render(); break; }
          T.rpc(APP, 'remove', { id: cur.id }).then((res) => {
            if (!res.ok) { say(why(res)); return; }
            V.items = items.filter((x) => x.id !== cur.id);
            V.sel = V.items[at] ? V.items[at].id : (V.items[at - 1] ? V.items[at - 1].id : null);
            V.confirm = 0;
            loadInfo();
            rerender();
          });
          break;
        default: break;
      }
    });
    return el;
  };

  document.addEventListener('keydown', (e) => {
    if (!active() || V.sel == null || !V.items || document.querySelector('#screen > .te-scrim')) return;
    const at = V.items.findIndex((x) => x.id === V.sel);
    if (e.key === 'ArrowLeft' && at > 0) { V.sel = V.items[at - 1].id; V.confirm = 0; T.render(); }
    else if (e.key === 'ArrowRight' && at >= 0 && at < V.items.length - 1) { V.sel = V.items[at + 1].id; V.confirm = 0; T.render(); }
  });
})(window);
