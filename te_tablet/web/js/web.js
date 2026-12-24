(function (global) {
  const T = global.Tablet, esc = T.esc, ic = T.ic;

  T.views.web = (app) => {
    let url = null;
    try { url = new URL(app.url); } catch (e) { url = null; }
    if (!url || url.protocol !== 'https:') {
      return T.h(`<div class="wb"><div class="wb-page"><div class="wb-load"><b>${esc(app.name)}</b><span>${esc(T.t('ui_web_unreachable'))}</span></div></div></div>`);
    }
    const c = Array.isArray(app.color) ? app.color : [];
    const seal = T.colorVars(app) ? `background:${esc(c[1] || c[0])};color:${esc(c[2] || '#fff')}` : '';
    const el = T.h(`<div class="wb">
      <div class="wb-bar"><button class="wb-b" data-act="start" title="${esc(T.t('ui_web_home'))}">${ic('home')}</button>
        <div class="wb-url">${ic('lock')}<span>${esc(url.host)}</span></div>
        <button class="wb-b" data-act="start" title="${esc(T.t('ui_web_reload'))}">${ic('repeat')}</button></div>
      <div class="wb-page"><div class="wb-load"><div class="wb-seal" style="${seal}">${ic(app.icon)}</div><b>${esc(app.title || app.name)}</b><span>${esc(T.t('ui_web_loading'))}</span></div>
        <iframe class="wb-frame" referrerpolicy="no-referrer" allow="clipboard-write"></iframe></div>
    </div>`);
    const frame = el.querySelector('.wb-frame');
    frame.src = url.href;
    el.addEventListener('click', (e) => {
      if (e.target.closest('[data-act="start"]')) { frame.src = 'about:blank'; requestAnimationFrame(() => { frame.src = url.href; }); }
    });
    return el;
  };
})(window);
