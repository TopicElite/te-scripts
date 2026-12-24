(function (global) {
  'use strict';

  const T = global.Tablet;
  if (!T.phone) return;
  let reading = false, drawer = false;

  const apply = (view) => {
    const ml = view.querySelector('.ml:not(.ml--login)');
    if (!ml) return;
    ml.classList.toggle('is-reading', reading);
    ml.classList.toggle('is-drawer', drawer);
    const head = ml.querySelector('.ml-list__head');
    if (head && !head.querySelector('[data-ph]')) {
      head.insertAdjacentHTML('afterbegin', `<button class="ml-ph" data-ph="menu" title="${T.esc(T.t('ui_mail_boxes'))}"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M4 7h16M4 12h16M4 17h16"/></svg></button>`);
      head.insertAdjacentHTML('beforeend', `<button class="ml-ph ml-ph--new" data-act="new" title="${T.esc(T.t('ui_mail_compose_new'))}">${T.ic('edit')}</button>`);
    }
    const read = ml.querySelector('.ml-read');
    if (read && !read.querySelector('[data-ph]')) read.insertAdjacentHTML('afterbegin', `<button class="ml-phback" data-ph="back">${T.ic('back')}${T.esc(T.t('ui_mail_back'))}</button>`);
  };
  T.after.push(apply);

  document.addEventListener('click', (e) => {
    const view = document.getElementById('view');
    const ph = e.target.closest('[data-ph]');
    if (ph) {
      if (ph.dataset.ph === 'menu') drawer = !drawer;
      if (ph.dataset.ph === 'back') reading = false;
      apply(view);
      return;
    }
    if (e.target.closest('.ml-item')) { reading = true; drawer = false; apply(view); return; }
    if (e.target.closest('.ml-side [data-box], .ml-side [data-act]') || (drawer && !e.target.closest('.ml-side'))) { drawer = false; reading = false; apply(view); }
  }, true);
  App.on((data) => {
    const draft = data && data.compose;
    if (!draft) return;
    let tries = 0;
    const open = () => {
      const btn = document.querySelector('.ml [data-act="new"]');
      if (!btn) { tries += 1; if (tries < 25) setTimeout(open, 250); else T.toast('Mail', T.t('ui_mail_login_first'), 'mail'); return; }
      btn.click();
      setTimeout(() => {
        const set = (key, value) => { const el = document.querySelector(`[data-f="${key}"]`); if (el && value) { el.value = String(value); el.dispatchEvent(new Event('input', { bubbles: true })); } };
        set('to', String(draft.to || '').slice(0, 120));
        set('subject', String(draft.subject || '').slice(0, 100));
        set('text', String(draft.text || '').slice(0, 4000));
      }, 60);
    };
    open();
  });
})(window);
