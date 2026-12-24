(function (global) {
  'use strict';

  const T = global.Tablet;
  T.shareable = (cfg) => {
    if (!T.phone) return;
    T.after.push((view) => {
      view.querySelectorAll(cfg.item).forEach((el) => {
        const host = cfg.host ? el.querySelector(cfg.host) : el;
        if (!host || host.querySelector('[data-ph-share]')) return;
        host.insertAdjacentHTML('beforeend', `<button class="ph-share" data-ph-share title="${T.esc(T.t('ui_kit_share'))}">${T.ic('send')}</button>`);
      });
    });
    document.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-ph-share]');
      if (!btn || !btn.closest(cfg.item)) return;
      e.stopPropagation();
      e.preventDefault();
      const el = btn.closest(cfg.item);
      const pick = (sel) => { const node = sel && el.querySelector(sel); return node ? node.textContent.replace(/\s+/g, ' ').trim() : ''; };
      const img = cfg.image && el.querySelector(cfg.image);
      const field = (sel) => { const node = sel && el.querySelector(sel); return node ? String(node.value == null ? node.textContent : node.value).trim() : ''; };
      const note = cfg.note ? field(cfg.note) : '';
      const label = (v) => (typeof v === 'function' ? v() : v);
      const title = (cfg.titleField ? field(cfg.titleField) : pick(cfg.title)) || label(cfg.name);
      App.share({ title: (label(cfg.prefix) || '') + title.slice(0, 80), text: (note || pick(cfg.text)).replace(/\s+/g, ' ').slice(0, 140), image: img && /^https:\/\//.test(img.src) ? img.src : null, ref: cfg.refAttr ? `${cfg.refPrefix || ''}${el.getAttribute(cfg.refAttr) || ''}`.slice(0, 60) : cfg.ref ? pick(cfg.ref).replace(/^@/, '').slice(0, 60) : '', note: note ? note.slice(0, 2000) : undefined });
    }, true);
  };
})(window);
