(function (global) {
  'use strict';

  const T = global.Tablet;
  // Labels may be functions because phone.js files run before the texts have loaded.
  T.panes = (cfg) => {
    if (!T.phone) return;
    let detail = false;
    const apply = (view) => {
      const root = view.querySelector(cfg.root);
      if (!root) return;
      const master = root.querySelector(cfg.master), pane = root.querySelector(cfg.detail);
      if (!master || !pane) return;
      root.classList.add('ph-root');
      master.classList.add('ph-master');
      pane.classList.add('ph-detail');
      if (cfg.empty && pane.querySelector(cfg.empty)) detail = false;
      root.classList.toggle('is-detail', detail);
      if (!pane.querySelector('[data-ph-back]')) pane.insertAdjacentHTML('afterbegin', `<button class="ph-back" data-ph-back>${T.ic('back')}${T.esc((typeof cfg.back === 'function' ? cfg.back() : cfg.back) || T.t('ui_kit_back'))}</button>`);
    };
    T.after.push(apply);
    document.addEventListener('click', (e) => {
      const view = document.getElementById('view');
      if (e.target.closest('[data-ph-back]')) { detail = false; apply(view); return; }
      if (e.target.closest(cfg.open)) { detail = true; setTimeout(() => apply(view), 0); }
    }, true);
  };
})(window);
