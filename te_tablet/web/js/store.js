(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;

  const INFO = {
    lifeinvader: ['social', 'Life Invader Inc.'],
    instapic: ['social', 'Instapic Ltd.'],
    trendy: ['social', 'Trendy Media'],
    spark: ['social', 'Spark Dating'],
    darkchat: ['social', null],
    mail: ['daily', 'TE Systems'],
    contacts: ['daily', 'TE Systems'],
    calendar: ['daily', 'TE Systems'],
    notes: ['daily', 'TE Systems'],
    gallery: ['daily', 'TE Systems'],
    pages: ['daily', 'YellowPages LS'],
    market: ['daily', 'Marketplace LS'],
    bank: ['finance', 'Fleeca Bank'],
    garage: ['vehicles', 'TE Systems'],
    workshop: ['vehicles', 'TE Systems'],
    games: ['leisure', 'TE'],
  };
  const CATS = ['social', 'daily', 'finance', 'vehicles', 'work', 'leisure', 'other'];
  // Apps of other resources and older panel entries may still name the category in German.
  const LEGACY = { Soziales: 'social', Alltag: 'daily', Finanzen: 'finance', Fahrzeuge: 'vehicles', Arbeit: 'work', Freizeit: 'leisure', Weitere: 'other' };
  const catCode = (c) => LEGACY[c] || c;
  const catLabel = (c) => (CATS.includes(c) ? T.t('ui_store_cat_' + c) : c);
  const FEATURED = ['lifeinvader', 'instapic', 'pages', 'market'];
  const view = { tab: 'discover', detail: null };

  const info = (a) => {
    const fixed = INFO[a.id], web = a.type === 'web';
    const base = fixed
      ? [fixed[0], T.t(`ui_store_app_${a.id}_summary`), fixed[1] || T.t('ui_store_publisher_unknown'), T.t(`ui_store_app_${a.id}_desc`)]
      : ['other', web ? T.t('ui_store_web_summary') : 'App', T.t('ui_store_publisher_third_party'), T.t(web ? 'ui_store_web_desc' : 'ui_store_app_desc')];
    const own = a.info;
    if (!own) return base;
    return [CATS.includes(catCode(own.category)) ? catCode(own.category) : base[0], own.summary || base[1], own.publisher || base[2], own.description || base[3]];
  };
  const sizeOf = (id) => { let n = 0; for (const c of id) n = (n * 31 + c.charCodeAt(0)) % 997; return 18 + (n % 160); };
  const button = (a) => (T.isHidden(a.id) ? `<button class="as-get" data-get="${esc(a.id)}">${esc(T.t('ui_store_get'))}</button>` : `<button class="as-get as-get--open" data-open="${esc(a.id)}">${esc(T.t('ui_store_open'))}</button>`);
  const icon = (a, cls) => `<span class="as-icon ${cls || ''} app-mini" style="${T.colorVars(a)}">${ic(a.icon)}</span>`;
  const row = (a, rank) => `<div class="as-row" data-detail="${esc(a.id)}">${rank ? `<span class="as-rank">${rank}</span>` : ''}${icon(a)}<div class="as-text"><b>${esc(a.name)}</b><span>${esc(info(a)[1])}</span></div>${button(a)}</div>`;
  const tile = (a) => `<div class="as-tile" data-detail="${esc(a.id)}">${icon(a, 'as-icon--lg')}<b>${esc(a.name)}</b><span>${esc(catLabel(info(a)[0]))}</span>${button(a)}</div>`;

  T.views.store = () => {
    const apps = st.apps.filter((a) => !T.fixedApp(a.id));
    const byCat = {};
    apps.forEach((a) => { const c = info(a)[0]; (byCat[c] = byCat[c] || []).push(a); });
    const cats = CATS.filter((c) => byCat[c]);
    const loaded = apps.filter((a) => !T.isHidden(a.id));
    const missing = apps.filter((a) => T.isHidden(a.id));
    const detail = view.detail && apps.find((a) => a.id === view.detail);
    if (view.tab !== 'discover' && view.tab !== 'mine' && !byCat[view.tab]) view.tab = 'discover';

    let main;
    if (detail) {
      const d = info(detail), off = T.isHidden(detail.id);
      const more = (byCat[d[0]] || []).filter((a) => a.id !== detail.id).slice(0, 4);
      main = `<button class="as-back" data-back>‹ ${esc(T.t('ui_store_back'))}</button>
        <div class="as-detail">${icon(detail, 'as-icon--xl')}<div class="as-detail__head"><h1>${esc(detail.name)}</h1><div class="as-dim">${esc(d[2])}</div>
          <div class="as-detail__acts">${button(detail)}${off ? '' : `<button class="as-remove" data-del="${esc(detail.id)}">${ic('trash')}${esc(T.t('ui_store_remove'))}</button>`}</div></div></div>
        <div class="as-facts"><div><span>${esc(T.t('ui_store_category'))}</span><b>${esc(catLabel(d[0]))}</b></div><div><span>${esc(T.t('ui_store_publisher'))}</span><b>${esc(d[2])}</b></div><div><span>${esc(T.t('ui_store_size'))}</span><b>${sizeOf(detail.id)} MB</b></div><div><span>${esc(T.t('ui_store_status'))}</span><b>${esc(T.t(off ? 'ui_store_not_loaded' : 'ui_store_on_tablet'))}</b></div></div>
        <h2>${esc(T.t('ui_store_description'))}</h2><p class="as-desc">${esc(d[3])}</p>
        ${more.length ? `<h2>${esc(T.t('ui_store_more_from', { category: catLabel(d[0]) }))}</h2><div class="as-tiles">${more.map(tile).join('')}</div>` : ''}`;
    } else if (view.tab === 'mine') {
      main = `<h1>${esc(T.t('ui_store_my_apps'))}</h1><div class="as-dim">${esc(T.t('ui_store_loaded_count', { n: loaded.length, total: apps.length }))}</div>
        <h2>${esc(T.t('ui_store_on_tablet'))}</h2><div class="as-list">${loaded.map((a) => row(a)).join('') || `<div class="as-none">${esc(T.t('ui_store_none_loaded'))}</div>`}</div>
        ${missing.length ? `<h2>${esc(T.t('ui_store_not_loaded'))}</h2><div class="as-list">${missing.map((a) => row(a)).join('')}</div>` : ''}
        <p class="as-foot">${esc(T.t('ui_store_mine_foot'))}</p>`;
    } else if (view.tab !== 'discover') {
      const n = byCat[view.tab].length;
      main = `<h1>${esc(catLabel(view.tab))}</h1><div class="as-dim">${esc(T.t(n === 1 ? 'ui_store_app_count_one' : 'ui_store_app_count_other', { n }))}</div><div class="as-list as-list--top">${byCat[view.tab].map((a) => row(a)).join('')}</div>`;
    } else {
      const hero = FEATURED.map((id) => apps.find((a) => a.id === id)).find(Boolean) || apps[0];
      const picks = FEATURED.map((id) => apps.find((a) => a.id === id)).filter((a) => a && a !== hero);
      const rest = apps.filter((a) => a !== hero);
      main = `<h1>${esc(T.t('ui_store_discover'))}</h1>
        ${hero ? `<div class="as-hero" style="${T.colorVars(hero)}" data-detail="${esc(hero.id)}"><div class="as-hero__tag">${esc(T.t('ui_store_featured'))}</div><div class="as-hero__title">${esc(info(hero)[1])}</div><p>${esc(info(hero)[3])}</p>
          <div class="as-hero__foot">${icon(hero)}<div class="as-text"><b>${esc(hero.name)}</b><span>${esc(info(hero)[2])}</span></div>${button(hero)}</div></div>` : ''}
        ${picks.length ? `<h2>${esc(T.t('ui_store_popular'))}</h2><div class="as-tiles">${picks.map(tile).join('')}</div>` : ''}
        <h2>${esc(T.t('ui_store_top'))}</h2><div class="as-list">${rest.map((a, i) => row(a, i + 1)).join('')}</div>`;
    }

    const nav = (id, label, glyph) => `<button class="as-nav ${!detail && view.tab === id ? 'is-on' : ''}" data-tab="${esc(id)}">${ic(glyph)}<span>${esc(label)}</span></button>`;
    const el = T.h(`<div class="as">
      <aside class="as-side"><div class="as-brand">${ic('store')}<span>App Store</span></div>
        ${nav('discover', T.t('ui_store_discover'), 'star')}
        <div class="as-side__h">${esc(T.t('ui_store_categories'))}</div>
        ${cats.map((c) => nav(c, catLabel(c), 'grid')).join('')}
        <div class="as-side__sp"></div>
        ${nav('mine', T.t('ui_store_my_apps'), 'person')}
      </aside>
      <section class="as-main">${main}</section>
    </div>`);

    el.addEventListener('click', (e) => {
      const open = e.target.closest('[data-open]');
      if (open) { T.go(open.dataset.open); return; }
      const get = e.target.closest('[data-get]');
      if (get) {
        const app = T.appById(get.dataset.get);
        T.showApp(get.dataset.get);
        T.toast('App Store', T.t('ui_store_restored', { name: app ? app.name : T.t('ui_store_the_app') }), 'store');
        T.render();
        return;
      }
      const del = e.target.closest('[data-del]');
      if (del) {
        const app = T.appById(del.dataset.del);
        T.hideApp(del.dataset.del);
        T.toast('App Store', T.t('ui_store_removed', { name: app ? app.name : T.t('ui_store_the_app') }), 'store');
        T.render();
        return;
      }
      if (e.target.closest('[data-back]')) { view.detail = null; T.render(); return; }
      const tab = e.target.closest('[data-tab]');
      if (tab) { view.tab = tab.dataset.tab; view.detail = null; T.render(); return; }
      const item = e.target.closest('[data-detail]');
      if (item) { view.detail = item.dataset.detail; T.render(); const main = document.querySelector('.as-main'); if (main) main.scrollTop = 0; }
    });
    return el;
  };
})(window);
