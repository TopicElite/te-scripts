Tablet.shareable({ name: 'Life Invader', item: '.li-post', host: '.li-post__acts', title: '.li-post__name', text: '.li-post__text', image: '.li-post__pic img', refAttr: 'data-post', refPrefix: 'p:' });
(function (T) {
  if (!T.phone) return;
  let menu = false;
  const apply = (view) => {
    const nav = view.querySelector('.li-nav'), main = view.querySelector('.li-main');
    if (!nav || !main) return;
    if (!nav.querySelector('[data-ph-menu]')) nav.insertAdjacentHTML('beforeend', `<button class="li-navbtn" data-ph-menu title="${T.t('ui_li_menu_accounts')}">${T.ic('people')}</button>`);
    nav.querySelector('[data-ph-menu]').classList.toggle('is-on', menu);
    main.classList.toggle('is-menu', menu);
  };
  T.after.push(apply);
  document.addEventListener('click', (e) => {
    const view = document.getElementById('view');
    if (e.target.closest('[data-ph-menu]')) { menu = !menu; apply(view); return; }
    if (menu && e.target.closest('.li-main a, .li-top [data-act]')) { menu = false; setTimeout(() => apply(view), 0); }
  }, true);
})(window.Tablet);
App.on((data) => {
  const raw = data && typeof data.open === 'string' ? data.open : '';
  const post = Number((raw.match(/^p:(\d+)$/) || [])[1]) || 0;
  const name = post ? '' : raw.replace(/[^\w.\-]/g, '').slice(0, 40);
  if (!name && !post) return;
  let tries = 0;
  const go = () => {
    const root = document.querySelector('.lifi, .li-main');
    if (!root || (post && !Tablet.liPost)) { tries += 1; if (tries < 25) setTimeout(go, 250); return; }
    if (post) { Tablet.liPost(post); return; }
    const link = document.createElement('button');
    link.hidden = true; link.dataset.profile = name;
    root.appendChild(link); link.click(); link.remove();
  };
  go();
});
