(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;

  const WALLS = ['accent', 'night', 'sunset', 'forest', 'vinewood', 'mono'];
  const wallName = (w) => (WALLS.includes(w) ? T.t('ui_settings_wall_' + w) : w);
  const SECTIONS = [
    ['wall', 'image', '#8e5cf7'],
    ['home', 'grid', '#f59e0b'],
    ['display', 'sun', '#2f80ed'],
    ['lock', 'lock', '#6b7280'],
    ['info', 'info', '#6b7280'],
  ];
  const sectionName = (id) => T.t('ui_settings_sec_' + id);
  let section = 'wall';

  const sw = (key, on) => `<button class="stg-sw ${on ? 'is-on' : ''}" data-sw="${key}" role="switch" aria-checked="${on}"><i></i></button>`;

  T.views.settings = () => {
    const S = st.set;
    const first = String(st.me.name || '').split(' ')[0];
    const ownerTitle = first ? T.t('ui_settings_tablet_of', { name: first }) : T.t('ui_settings_tablet_yours');
    const panes = {
      wall: () => `<div class="stg-card"><div class="stg-walls"><button class="stg-wall ${S.wallImage ? 'is-on' : ''}" data-act="ownwall"><span class="stg-wall__img stg-wall__own" style="${S.wallImage ? `background-image:url(&quot;${esc(S.wallImage)}&quot;)` : ''}">${S.wallImage ? '' : ic('image')}</span><span>${esc(T.t('ui_settings_own_image'))}</span></button>${st.wallpapers.map((w) => `<button class="stg-wall ${!S.wallImage && S.wall === w ? 'is-on' : ''}" data-wall="${esc(w)}"><span class="stg-wall__img wall-preview" data-wall="${esc(w)}"></span><span>${esc(wallName(w))}</span></button>`).join('')}</div></div>
        ${S.wallImage ? `<div class="stg-card"><button class="stg-row stg-row--btn" data-act="nowall"><span class="stg-row__t stg-red">${esc(T.t('ui_settings_own_image_remove'))}</span></button></div>` : ''}
        <div class="stg-card"><div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_motion'))}</span><span class="stg-sub">${esc(T.t('ui_settings_motion_sub'))}</span>${sw('motion', S.motion)}</div>${st.season === 'xmas' ? `<div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_festive'))}</span><span class="stg-sub">${esc(T.t('ui_settings_festive_sub'))}</span>${sw('festive', S.festive !== false)}</div>` : ''}</div>
        <p class="stg-foot">${esc(T.t('ui_settings_wall_foot'))}</p>`,
      home: () => `<div class="stg-card"><div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_widgets'))}</span>${sw('widgets', S.widgets)}</div>
          <div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_dock_recent'))}</span>${sw('dockRecent', S.dockRecent)}</div>
          <div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_badges'))}</span><span class="stg-sub">${esc(T.t('ui_settings_badges_sub'))}</span>${sw('badges', S.badges !== false)}</div>
          <div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_home_on_open'))}</span><span class="stg-sub">${esc(T.t('ui_settings_home_on_open_sub'))}</span>${sw('homeOnOpen', S.homeOnOpen === true)}</div></div>
        <div class="stg-card"><button class="stg-row stg-row--btn" data-act="edit"><span class="stg-ic" style="background:#f59e0b">${ic('grid')}</span><span class="stg-row__t">${esc(T.t('ui_settings_edit_home'))}</span><span class="stg-chev">›</span></button>
          <button class="stg-row stg-row--btn" data-act="reset"><span class="stg-row__t stg-red">${esc(T.t('ui_settings_reset_layout'))}</span></button></div>
        <p class="stg-foot">${esc(T.t('ui_settings_home_foot', { n: st.dockMax }))}</p>
        <div class="stg-card"><button class="stg-row stg-row--btn" data-act="store"><span class="stg-ic" style="background:#0a84ff">${ic('store')}</span><span class="stg-row__t">${esc(T.t('ui_settings_manage_apps'))}</span><span class="stg-sub">App Store</span><span class="stg-chev">›</span></button></div>`,
      display: () => `<div class="stg-h2">${esc(T.t('ui_settings_appearance'))}</div><div class="stg-card stg-themes">
          ${[['light', T.t('ui_settings_theme_light')], ['dark', T.t('ui_settings_theme_dark')]].map((t) => `<button class="stg-theme ${S.theme === t[0] ? 'is-on' : ''}" data-theme="${t[0]}"><span class="stg-mock stg-mock--${t[0]}"><i></i><i></i><i></i></span><span>${esc(t[1])}</span><span class="stg-radio"></span></button>`).join('')}
          <div class="stg-row" style="grid-column:1/-1"><span class="stg-row__t">${esc(T.t('ui_settings_theme_auto'))}</span><span class="stg-sub">${esc(T.t('ui_settings_theme_auto_sub'))}</span>${sw('auto', S.theme === 'auto')}</div></div>
        <div class="stg-h2">${esc(T.t('ui_settings_brightness'))}</div><div class="stg-card"><div class="stg-slide">${ic('sun')}<input type="range" min="40" max="100" value="${S.bright}" data-range="bright">${ic('sun')}</div></div>
        <div class="stg-h2">${esc(T.t('ui_settings_size'))}</div><div class="stg-card"><div class="stg-slide"><span class="stg-sub">${esc(T.t('ui_settings_small'))}</span><input type="range" min="80" max="120" step="5" value="${S.size}" data-range="size"><span class="stg-sub">${esc(T.t('ui_settings_large'))}</span><b class="stg-val">${S.size} %</b></div></div>
        <div class="stg-h2">${esc(T.t('ui_settings_movement'))}</div><div class="stg-card"><div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_calm'))}</span><span class="stg-sub">${esc(T.t('ui_settings_calm_sub'))}</span>${sw('calm', S.calm === true)}</div></div>
        <div class="stg-h2">${esc(T.t('ui_settings_text_size'))}</div><div class="stg-card"><div class="stg-slide"><span class="stg-sub">${esc(T.t('ui_settings_small'))}</span><input type="range" min="80" max="130" step="5" value="${T.textScale()}" data-range="textScale"><span class="stg-sub">${esc(T.t('ui_settings_large'))}</span><b class="stg-val">${T.textScale()} %</b></div></div>`,
      lock: () => `<div class="stg-card"><div class="stg-row"><span class="stg-row__t">${esc(T.t('ui_settings_autolock'))}</span>${sw('autolock', S.autolock)}</div></div>
        <p class="stg-foot">${esc(T.t('ui_settings_lock_foot'))}</p>`,
      info: () => `<div class="stg-card">${[[T.t('ui_settings_info_name'), ownerTitle], [T.t('ui_settings_info_model'), 'TE Tab'], [T.t('ui_settings_info_maker'), 'TopicElite'], [T.t('ui_settings_info_version'), st.version], [T.t('ui_settings_info_owner'), st.me.name || ''], [T.t('ui_settings_info_close'), st.key ? T.t('ui_settings_info_close_key', { key: String(st.key).toUpperCase() }) : 'Escape']].map((r) => `<div class="stg-row"><span class="stg-row__t">${esc(r[0])}</span><span class="stg-sub stg-right">${esc(r[1])}</span></div>`).join('')}</div>
        <div class="stg-card"><button class="stg-row stg-row--btn" data-act="defaults"><span class="stg-row__t stg-red">${esc(T.t('ui_settings_reset_all'))}</span></button></div>
        <p class="stg-foot">${esc(T.t('ui_settings_reset_foot'))}</p>`,
    };
    if (!panes[section]) section = 'wall';
    const cur = SECTIONS.find((x) => x[0] === section);
    const initials = String(st.me.name || '').split(' ').map((x) => x[0] || '').join('').slice(0, 2).toUpperCase();

    const el = T.h(`<div class="stg">
      <aside class="stg-side"><div class="stg-title">${esc(T.t('ui_settings_title'))}</div>
        <div class="stg-card stg-me"><span class="stg-av">${esc(initials)}</span><div><b>${esc(st.me.name || '')}</b><div class="stg-sub">${esc(ownerTitle)}</div></div></div>
        <div class="stg-card">${SECTIONS.map((x) => `<button class="stg-nav ${x[0] === section ? 'is-on' : ''}" data-sec="${x[0]}"><span class="stg-ic" style="background:${x[2]}">${ic(x[1])}</span><span>${esc(sectionName(x[0]))}</span><span class="stg-chev">›</span></button>`).join('')}</div>
      </aside>
      <section class="stg-main"><div class="stg-h1">${esc(sectionName(cur[0]))}</div>${panes[section]()}</section>
    </div>`);

    const changed = () => { T.applySettings(); T.save(); };

    el.addEventListener('click', (e) => {
      const nav = e.target.closest('[data-sec]');
      if (nav) { section = nav.dataset.sec; T.render(); return; }
      if (e.target.closest('[data-act="ownwall"]')) { T.photoPicker((link) => { S.wallImage = link; changed(); if (st.app === 'settings') T.render(); }); return; }
      if (e.target.closest('[data-act="nowall"]')) { S.wallImage = null; changed(); T.render(); return; }
      const wall = e.target.closest('.stg-wall');
      if (wall) { S.wall = wall.dataset.wall; S.wallImage = null; changed(); T.render(); return; }
      const theme = e.target.closest('.stg-theme[data-theme]');
      if (theme) { S.theme = theme.dataset.theme; changed(); T.render(); return; }
      const toggle = e.target.closest('[data-sw]');
      if (toggle) {
        const key = toggle.dataset.sw;
        if (key === 'auto') S.theme = S.theme === 'auto' ? (T.isDark() ? 'dark' : 'light') : 'auto';
        else if (key === 'badges') S.badges = S.badges === false;
        else S[key] = !S[key];
        changed();
        T.render();
        return;
      }
      const act = e.target.closest('[data-act]');
      if (!act) return;
      if (act.dataset.act === 'edit') { st.edit = true; T.go('home'); }
      if (act.dataset.act === 'store') T.go('store');
      if (act.dataset.act === 'defaults') T.confirm({ title: T.t('ui_settings_reset_q'), text: T.t('ui_settings_reset_text'), label: T.t('ui_settings_reset'), danger: true }).then((yes) => { if (!yes) return; st.set = Object.assign({}, T.DEFAULTS); T.applySettings(); T.save(); if (st.app === 'settings') T.render(); T.toast(T.t('ui_settings_title'), T.t('ui_settings_reset_done'), 'gear'); });
      if (act.dataset.act === 'reset') { st.layout = T.defaultLayout(st.defaultDock); T.save(); T.toast(T.t('ui_settings_title'), T.t('ui_settings_layout_reset_done'), 'grid'); }
    });
    el.addEventListener('input', (e) => {
      const range = e.target.closest('[data-range]');
      if (!range) return;
      S[range.dataset.range] = +range.value;
      const val = range.parentNode.querySelector('.stg-val');
      if (val) val.textContent = range.value + ' %';
      if (range.dataset.range !== 'textScale') changed();
    });
    el.addEventListener('change', (e) => { if (e.target.closest('[data-range="textScale"]')) changed(); });
    return el;
  };
})(window);
