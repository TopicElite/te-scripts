(function (global) {
  const T = global.Tablet, esc = T.esc, ic = T.ic;
  const APP = 'instapic';
  const NOTES = ['follow', 'like_photo', 'comment', 'like_comment'];
  const NAV = () => [['home', 'home', T.t('ui_instapic_nav_home')], ['explore', 'search', T.t('ui_instapic_nav_explore')], ['nt', 'heart', T.t('ui_instapic_nav_nt')], ['dm', 'send', T.t('ui_instapic_nav_dm')]];
  const BADGE = () => `<span class="ip-ver" title="${T.t('ui_instapic_verified')}"><svg viewBox="0 0 24 24"><path fill="currentColor" d="M12 1.8l2.6 1.9 3.2-.2 1 3 2.6 1.9-1 3 1 3-2.6 1.9-1 3-3.2-.2L12 22.2l-2.6-1.9-3.2.2-1-3-2.6-1.9 1-3-1-3 2.6-1.9 1-3 3.2.2Z"/><path d="M8 12.2l2.7 2.7 5.3-5.6" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></span>`;

  const I = {};
  const reset = () => Object.assign(I, { tab: 'home', posts: null, more: false, user: null, prof: null, viewId: null, view: null, slide: {}, notes: null, people: null, q: '', comment: '', stories: null, sv: null });
  reset();

  const S = T.social({ app: APP, name: 'Instapic', prefix: 'ip', icon: 'image', onReset: reset, onLogin: () => loadFeed(false) });

  const feedKey = () => [I.tab, I.user].join('|');
  function loadStories() { S.rpc('stories').then((res) => { if (res.ok) { I.stories = res.data; if (!I.sv) S.rerender(); } }); }
  function loadFeed(append) {
    if (!append && I.tab === 'home' && !I.user) loadStories();
    const want = feedKey();
    const before = append && I.posts && I.posts.length ? I.posts[I.posts.length - 1].ts : null;
    const args = { before };
    if (I.user) args.user = I.user; else args.mode = I.tab === 'explore' ? 'explore' : 'home';
    S.rpc('feed', args).then((res) => {
      if (want !== feedKey() || !res.ok) return;
      I.posts = append && I.posts ? I.posts.concat(res.data.posts) : res.data.posts;
      I.more = res.data.more;
      S.rerender();
    });
  }
  function loadView(id) { I.viewId = id; S.rpc('view', { id }).then((res) => { if (I.viewId !== id) return; if (res.ok) I.view = res.data; else { I.viewId = null; I.view = null; S.say(S.why(res)); } S.rerender(); }); }
  function loadProfile(username) {
    I.user = username; I.prof = null; I.posts = null; I.viewId = null; I.view = null;
    S.rpc('profile', { username }).then((res) => { if (I.user !== username) return; if (res.ok) I.prof = res.data; else { I.user = null; S.say(S.why(res)); loadFeed(false); } S.rerender(); });
    loadFeed(false);
  }
  const everyPost = (id, fn) => { (I.posts || []).concat(I.view ? [I.view.post] : []).forEach((p) => { if (p.id === id) fn(p); }); };
  const name = (acc) => `<b data-user="${esc(acc.username)}">${esc(acc.username)}</b>${acc.verified ? BADGE() : ''}`;

  const slides = (p, cls) => {
    const at = Math.min(I.slide[p.id] || 0, p.images.length - 1);
    return `<div class="ip-pic ${cls || ''}">${p.images.length ? `<img src="${esc(p.images[at])}" alt="" data-pic>` : ''}
      ${p.images.length > 1 ? `<button class="ip-arrow ip-arrow--l" data-slide="-1" ${at === 0 ? 'hidden' : ''}>${ic('back')}</button><button class="ip-arrow ip-arrow--r" data-slide="1" ${at === p.images.length - 1 ? 'hidden' : ''}>${ic('back')}</button><div class="ip-dots">${p.images.map((x, i) => `<i class="${i === at ? 'is-on' : ''}"></i>`).join('')}</div>` : ''}</div>`;
  };

  const cardHtml = (p) => `<article class="ip-card" data-post="${esc(p.id)}">
      <div class="ip-card__head">${S.av(p.account, 34)}<div style="flex:1;min-width:0"><div class="ip-trunc">${name(p.account)}</div>${p.location ? `<div class="ip-sub ip-trunc">${esc(p.location)}</div>` : ''}</div>
        ${p.account.username === S.me.username || T.isMod(APP) ? `<button class="ip-ico" data-act="del" title="${T.t('ui_instapic_delete')}">${ic('trash')}</button>` : ''}${p.account.username !== S.me.username ? `<button class="ip-ico" data-act="report" title="${T.t('ui_instapic_report')}">${ic('flag')}</button>` : ''}</div>
      ${slides(p)}
      <div class="ip-card__acts"><button class="ip-ico ${p.liked ? 'is-liked' : ''}" data-act="like">${ic('heart')}</button><button class="ip-ico" data-act="open">${ic('chat')}</button></div>
      <div class="ip-card__body"><b>${Number(p.likes) === 1 ? T.t('ui_instapic_likes_one') : T.t('ui_instapic_likes_other', { n: Number(p.likes) || 0 })}</b>
        ${p.caption ? `<p>${name(p.account)} ${esc(p.caption)}</p>` : ''}
        ${Number(p.comments) ? `<a class="ip-sub" data-act="open">${Number(p.comments) === 1 ? T.t('ui_instapic_comments_one') : T.t('ui_instapic_comments_other', { n: Number(p.comments) })}</a>` : ''}
        <div class="ip-sub ip-time">${S.ago(p.ts)}</div></div></article>`;

  const gridHtml = (empty) => (I.posts ? ((I.posts.length ? `<div class="ip-grid">${I.posts.map((p) => `<button class="ip-tile" data-open="${esc(p.id)}">${p.images.length ? `<img src="${esc(p.images[0])}" alt="" data-pic>` : ''}<span>${ic('heart')}${Number(p.likes) || 0} ${ic('chat')}${Number(p.comments) || 0}</span>${p.images.length > 1 ? '<i></i>' : ''}</button>`).join('')}</div>` : `<div class="ip-none">${empty}</div>`) + (I.more ? `<button class="ip-more" data-act="more">${T.t('ui_instapic_more')}</button>` : '')) : `<div class="ip-none">${T.t('ui_instapic_loading')}</div>`);

  function mainHtml() {
    if (I.viewId) {
      const v = I.view;
      return `<section class="ip-main ip-main--view">${v ? `<div class="ip-view" data-post="${esc(v.post.id)}">${slides(v.post, 'ip-pic--view')}
        <div class="ip-view__side"><div class="ip-card__head"><button class="ip-ico" data-act="back">${ic('back')}</button>${S.av(v.post.account, 34)}<div style="flex:1;min-width:0"><div class="ip-trunc">${name(v.post.account)}</div>${v.post.location ? `<div class="ip-sub ip-trunc">${esc(v.post.location)}</div>` : ''}</div>
            ${v.post.account.username === S.me.username || T.isMod(APP) ? `<button class="ip-ico" data-act="del" title="${T.t('ui_instapic_delete')}">${ic('trash')}</button>` : ''}${v.post.account.username !== S.me.username ? `<button class="ip-ico" data-act="report" title="${T.t('ui_instapic_report')}">${ic('flag')}</button>` : ''}</div>
          <div class="ip-cmts">${v.post.caption ? `<div class="ip-cmt">${S.av(v.post.account, 30)}<div><p>${name(v.post.account)} ${esc(v.post.caption)}</p><span class="ip-sub">${S.ago(v.post.ts)}</span></div></div>` : ''}
            ${v.comments.map((c) => `<div class="ip-cmt" data-cmt="${esc(c.id)}">${S.av(c.account, 30)}<div style="flex:1;min-width:0"><p>${name(c.account)} ${esc(c.text)}</p><span class="ip-sub">${S.ago(c.ts)}${c.mine || T.isMod(APP) ? ` · <a data-act="delcmt">${T.t('ui_instapic_delete')}</a>` : ''}${c.mine ? '' : ` · <a data-act="repcmt">${T.t('ui_instapic_report')}</a>`}</span></div></div>`).join('') || (v.post.caption ? '' : `<div class="ip-none">${T.t('ui_instapic_no_comments')}</div>`)}</div>
          <div class="ip-card__acts"><button class="ip-ico ${v.post.liked ? 'is-liked' : ''}" data-act="like">${ic('heart')}</button><b style="align-self:center">${Number(v.post.likes) === 1 ? T.t('ui_instapic_likes_one') : T.t('ui_instapic_likes_other', { n: Number(v.post.likes) || 0 })}</b></div>
          <div class="ip-addcmt"><input maxlength="500" placeholder="${T.t('ui_instapic_comment_placeholder')}" value="${esc(I.comment)}" data-cmtin><button data-act="comment">${T.t('ui_instapic_post')}</button></div></div></div>` : `<div class="ip-none">${T.t('ui_instapic_loading')}</div>`}</section>`;
    }
    if (I.user) {
      const pr = I.prof;
      return `<section class="ip-main${pr ? ' ip-main--prof' : ''}">${pr ? `<div class="ip-prof">${S.av(pr, 110)}<div style="flex:1;min-width:0">
          <div class="ip-prof__top"><span class="ip-prof__name">${esc(pr.username)}</span>${pr.verified ? BADGE() : ''}
            ${pr.me ? `<button class="ip-btn ip-btn--grey" data-act="edit">${T.t('ui_instapic_edit_profile')}</button><button class="ip-btn ip-btn--grey" data-act="logout">${T.t('ui_instapic_logout')}</button>` : `<button class="ip-btn ${pr.following || pr.requested ? 'ip-btn--grey' : ''}" data-act="follow">${pr.following ? T.t('ui_instapic_following') : pr.requested ? T.t('ui_instapic_requested') : T.t('ui_instapic_follow')}</button><button class="ip-btn ip-btn--grey" data-act="msg">${T.t('ui_instapic_message')}</button>`}</div>
          <div class="ip-prof__stats"><span><b>${Number(pr.posts) || 0}</b> ${T.t('ui_instapic_stat_posts')}</span><span><b>${Number(pr.followers) || 0}</b> ${T.t('ui_instapic_stat_followers')}</span><span><b>${Number(pr.followingCount) || 0}</b> ${T.t('ui_instapic_stat_following')}</span></div>
          <div><b>${esc(pr.display || '')}</b>${pr.followsMe ? ` <span class="ip-sub">· ${T.t('ui_instapic_follows_you')}</span>` : ''}</div>${pr.bio ? `<p class="ip-prof__bio">${esc(pr.bio)}</p>` : ''}</div></div>
        ${pr.visible ? gridHtml(T.t('ui_instapic_no_posts')) : `<div class="ip-none">${T.t('ui_instapic_private')}</div>`}` : `<div class="ip-none">${T.t('ui_instapic_loading')}</div>`}</section>`;
    }
    if (I.tab === 'explore') {
      return `<section class="ip-main"><label class="ip-search">${ic('search')}<input placeholder="${T.t('ui_instapic_search')}" maxlength="20" value="${esc(I.q)}" data-q></label>
        ${I.people ? `<div class="ip-people">${I.people.map((a) => `<div class="ip-row" data-user="${esc(a.username)}">${S.av(a, 44)}<div style="flex:1;min-width:0"><div><b>${esc(a.username)}</b>${a.verified ? BADGE() : ''}</div><div class="ip-sub ip-trunc">${esc(a.display || '')} · ${T.t('ui_instapic_followers_count', { n: Number(a.followers) || 0 })}</div></div></div>`).join('') || `<div class="ip-none">${T.t('ui_instapic_nobody_found')}</div>`}</div>` : ''}
        ${gridHtml(T.t('ui_instapic_explore_empty'))}</section>`;
    }
    if (I.tab === 'nt') {
      if (!I.notes) S.rpc('notifications').then((res) => { if (res.ok) { I.notes = res.data; S.rerender(); } });
      return `<section class="ip-main ip-main--narrow"><h2 class="ip-h">${T.t('ui_instapic_nav_nt')}</h2>
        ${I.notes ? (I.notes.map((n) => `<div class="ip-row" ${n.ref ? `data-open="${esc(n.ref)}"` : `data-user="${esc(n.from)}"`}>${S.av({ display: n.display, username: n.from, avatar: n.avatar }, 44)}<div style="flex:1;min-width:0"><b data-user="${esc(n.from)}">${esc(n.from)}</b>${n.verified ? BADGE() : ''} ${T.t('ui_instapic_note_' + (NOTES.indexOf(n.type) >= 0 ? n.type : 'other'))} <span class="ip-sub">${S.ago(n.ts)}</span></div></div>`).join('') || `<div class="ip-none">${T.t('ui_instapic_no_notes')}</div>`) : `<div class="ip-none">${T.t('ui_instapic_loading')}</div>`}</section>`;
    }
    return `<section class="ip-main ip-main--feed"><div class="ip-feed">${storiesHtml()}${I.posts ? (I.posts.map(cardHtml).join('') || `<div class="ip-none">${T.t('ui_instapic_feed_empty')}</div>`) + (I.more ? `<button class="ip-more" data-act="more">${T.t('ui_instapic_more')}</button>` : '') : `<div class="ip-none">${T.t('ui_instapic_loading')}</div>`}</div></section>`;
  }

  const ring = (g, size) => `<span class="ip-ring ${g && !g.seen ? 'is-new' : ''}">${S.av(g ? g.account : S.me, size)}</span>`;
  function storiesHtml() {
    const list = I.stories || [];
    const mine = list.find((g) => g.mine);
    return `<div class="ip-stories">
      <div class="ip-st"><button class="ip-st__av" ${mine ? `data-story="${list.indexOf(mine)}"` : 'data-story-new'}>${ring(mine, 62)}</button><button class="ip-st__add" data-story-new title="${T.t('ui_instapic_story_add')}">${ic('plus')}</button><span>${T.t('ui_instapic_your_story')}</span></div>
      ${list.map((g, k) => (g.mine ? '' : `<div class="ip-st"><button class="ip-st__av" data-story="${k}">${ring(g, 62)}</button><span>${esc(g.account.username)}</span></div>`)).join('')}
    </div>`;
  }

  let svTimer = null;
  const SV_MS = 5000;
  function svCurrent() {
    const g = I.sv && I.stories && I.stories[I.sv.g];
    return g ? { g, it: g.items[I.sv.i] } : null;
  }
  function openStory(k) {
    const g = I.stories && I.stories[k];
    if (!g) return;
    const first = g.items.findIndex((x) => !x.seen);
    I.sv = { g: k, i: first < 0 ? 0 : first };
    T.render();
  }
  function closeStory() {
    clearTimeout(svTimer);
    I.sv = null;
    (I.stories || []).forEach((g) => { g.seen = g.mine || g.items.every((x) => x.seen); });
    T.render();
  }
  function stepStory(dir) {
    const sv = I.sv, list = I.stories || [];
    if (!sv) return;
    const g = list[sv.g];
    if (dir > 0) {
      if (g && sv.i + 1 < g.items.length) sv.i += 1;
      else if (sv.g + 1 < list.length && !list[sv.g + 1].mine) { sv.g += 1; const f = list[sv.g].items.findIndex((x) => !x.seen); sv.i = f < 0 ? 0 : f; }
      else { closeStory(); return; }
    } else if (sv.i > 0) sv.i -= 1;
    else if (sv.g > 0 && !list[sv.g - 1].mine) { sv.g -= 1; sv.i = list[sv.g].items.length - 1; }
    T.render();
  }
  function storyViewHtml() {
    const cur = svCurrent();
    if (!cur) return '<div></div>';
    const { g, it } = cur;
    return `<div class="ip-sv"><div class="ip-sv__frame">
      <img class="ip-sv__img" src="${esc(it.image)}" alt="">
      <div class="ip-sv__bars">${g.items.map((x, k) => `<i class="${k < I.sv.i ? 'is-done' : k === I.sv.i ? 'is-now' : ''}"><b style="animation-duration:${SV_MS}ms"></b></i>`).join('')}</div>
      <div class="ip-sv__head">${S.av(g.account, 32)}<b data-sv-user>${esc(g.account.username)}</b>${g.account.verified ? BADGE() : ''}<span class="ip-sv__ago">${S.ago(it.ts)}</span><span class="ip-sv__fill"></span>
        ${g.mine || T.isMod(APP) ? `<button class="ip-sv__btn" data-sv-del title="${T.t('ui_instapic_delete')}">${ic('trash')}</button>` : ''}<button class="ip-sv__btn" data-sv-close title="${T.t('ui_instapic_close')}">${ic('close')}</button></div>
      <button class="ip-sv__tap ip-sv__tap--l" data-sv-step="-1" aria-label="${T.t('ui_instapic_back')}"></button><button class="ip-sv__tap ip-sv__tap--r" data-sv-step="1" aria-label="${T.t('ui_instapic_next')}"></button>
      ${it.text ? `<div class="ip-sv__text">${esc(it.text)}</div>` : ''}
      ${g.mine ? `<button class="ip-sv__views" data-sv-views>${ic('people')}<span>${T.t('ui_instapic_seen_by')}</span></button>` : ''}
    </div></div>`;
  }
  function storyArm() {
    clearTimeout(svTimer);
    const cur = svCurrent();
    if (!cur) return;
    if (!cur.it.seen && !cur.g.mine) { cur.it.seen = true; S.rpc('storySeen', { id: cur.it.id }); }
    const want = `${I.sv.g}:${I.sv.i}`;
    svTimer = setTimeout(() => { if (I.sv && `${I.sv.g}:${I.sv.i}` === want && S.active()) stepStory(1); }, SV_MS);
  }
  function storyViewers(id) {
    clearTimeout(svTimer);
    S.rpc('storyViews', { id }).then((res) => {
      const list = res.ok ? res.data : [];
      T.modal(`<div class="sh-head"><span></span><b>${T.t('ui_instapic_seen_by')}</b><button class="sh-link" data-close>${T.t('ui_instapic_done')}</button></div>
        <div class="sh-pad ip-svlist">${list.map((v) => `<div class="ip-row">${S.av(v, 40)}<div style="flex:1;min-width:0"><b>${esc(v.username)}</b>${v.verified ? BADGE() : ''}<div class="ip-sub">${S.ago(v.ts)}</div></div></div>`).join('') || `<div class="ip-none">${T.t('ui_instapic_story_no_views')}</div>`}</div>`,
      () => {}, 'ip-sheet');
    });
  }
  function createStory() {
    const draft = { image: null };
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_instapic_new_story')}</b><button class="sh-link" data-share><b>${T.t('ui_instapic_share')}</b></button></div>
      <div class="sh-pad"><div class="ip-picks" data-picks></div>
      <input class="ip-in ip-in--full" maxlength="120" placeholder="${T.t('ui_instapic_story_text')}" data-f="text"><p class="ip-err" data-err></p></div>`,
    (root, close) => {
      const picks = root.querySelector('[data-picks]'), err = root.querySelector('[data-err]');
      const draw = () => { picks.innerHTML = draft.image ? `<span><img src="${esc(draft.image)}" alt=""><button data-un>${ic('close')}</button></span>` : `<button class="ip-pickadd" data-add>${ic('plus')}<span>${T.t('ui_instapic_photo_from_gallery')}</span></button>`; global.TabletIcons.mount(picks); };
      draw();
      let busy = false;
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-un]')) { draft.image = null; draw(); return; }
        if (e.target.closest('[data-add]')) { T.photoPicker((link) => { draft.image = link; draw(); }); return; }
        if (!e.target.closest('[data-share]') || busy) return;
        if (!draft.image) { err.textContent = T.t('ui_instapic_pick_photo'); return; }
        busy = true;
        S.rpc('storyPost', { image: draft.image, text: root.querySelector('[data-f="text"]').value }).then((res) => {
          busy = false;
          if (!res.ok) { err.textContent = S.why(res); return; }
          close();
          loadStories();
        });
      });
    }, 'ip-sheet');
  }

  function reportSheet(kind, id) {
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_instapic_report')}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${kind === 'comment' ? T.t('ui_instapic_report_comment_text') : T.t('ui_instapic_report_post_text')}</p>
      <textarea class="ip-in ip-in--area" maxlength="200" placeholder="${T.t('ui_instapic_report_reason')}" data-f="reason"></textarea>
      <p class="ip-err" data-err></p><button class="ip-btn ip-btn--wide" data-ok>${T.t('ui_instapic_report')}</button></div>`,
    (root, close) => {
      let busy = false;
      root.querySelector('[data-ok]').addEventListener('click', () => {
        if (busy) return;
        busy = true;
        S.rpc('report', { kind, id, reason: root.querySelector('[data-f="reason"]').value }).then((res) => {
          busy = false;
          if (!res.ok) { root.querySelector('[data-err]').textContent = S.why(res); return; }
          close();
          S.say(T.t('ui_instapic_report_thanks'));
        });
      });
    }, 'ip-sheet');
  }

  function createSheet() {
    const draft = { images: [] };
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_instapic_new_post')}</b><button class="sh-link" data-share><b>${T.t('ui_instapic_share')}</b></button></div>
      <div class="sh-pad"><div class="ip-picks" data-picks></div>
      <textarea class="ip-in ip-in--area" maxlength="500" placeholder="${T.t('ui_instapic_caption')}" data-f="caption"></textarea>
      <input class="ip-in" maxlength="50" placeholder="${T.t('ui_instapic_add_location')}" data-f="location"><p class="ip-err" data-err></p></div>`,
    (root, close) => {
      const picks = root.querySelector('[data-picks]'), err = root.querySelector('[data-err]');
      const draw = () => { picks.innerHTML = draft.images.map((u, i) => `<span><img src="${esc(u)}" alt=""><button data-un="${i}">${ic('close')}</button></span>`).join('') + (draft.images.length < 5 ? `<button class="ip-pickadd" data-add>${ic('plus')}<span>${T.t('ui_instapic_photo_from_gallery')}</span></button>` : ''); global.TabletIcons.mount(picks); };
      draw();
      let busy = false;
      root.addEventListener('click', (e) => {
        const un = e.target.closest('[data-un]');
        if (un) { draft.images.splice(Number(un.dataset.un), 1); draw(); return; }
        if (e.target.closest('[data-add]')) { T.photoPicker((link) => { if (!draft.images.includes(link)) draft.images.push(link); draw(); }); return; }
        if (!e.target.closest('[data-share]') || busy) return;
        if (!draft.images.length) { err.textContent = T.t('ui_instapic_pick_photos'); return; }
        busy = true;
        S.rpc('post', { images: draft.images, caption: root.querySelector('[data-f="caption"]').value, location: root.querySelector('[data-f="location"]').value }).then((res) => {
          busy = false;
          if (!res.ok) { err.textContent = S.why(res); return; }
          close();
          I.tab = 'home'; I.user = null; I.prof = null; I.viewId = null; I.view = null; I.posts = null;
          loadFeed(false);
          S.rerender();
        });
      });
    }, 'ip-sheet');
  }

  let signup = false;
  function loginView() {
    const el = T.h(`<div class="ip ip--login"><div class="ip-login"><div class="ip-logo ip-logo--xl">Instapic</div>
      ${signup ? `<p class="ip-sub ip-login__lead">${T.t('ui_instapic_signup_lead')}</p><input class="ip-in" placeholder="${T.t('ui_instapic_name')}" maxlength="30" autocomplete="off" data-f="display">` : ''}
      <input class="ip-in" placeholder="${T.t('ui_instapic_username')}" maxlength="21" autocomplete="off" data-f="username"><input class="ip-in" type="password" placeholder="${T.t('ui_instapic_password')}" maxlength="100" autocomplete="off" data-f="password">
      <p class="ip-err" data-err></p><button class="ip-btn ip-btn--wide" data-login>${signup ? T.t('ui_instapic_signup') : T.t('ui_instapic_login')}</button>
      <p class="ip-sub ip-login__note">${T.t('ui_instapic_login_note')}</p></div>
      <div class="ip-login ip-login__switch">${signup ? `${T.t('ui_instapic_have_account')} <a data-mode>${T.t('ui_instapic_login')}</a>` : `${T.t('ui_instapic_no_account')} <a data-mode>${T.t('ui_instapic_signup')}</a>`}</div></div>`);
    S.bindLogin(el);
    el.querySelector('[data-mode]').addEventListener('click', () => { signup = !signup; T.render(); });
    return el;
  }

  T.views[APP] = () => {
    S.sync();
    if (!S.me && S.checked) return loginView();
    if (!S.me) {
      S.ensure();
      return T.h('<div class="ip ip--login"></div>').appendChild(S.failed ? T.state(T.t('ui_instapic_unavailable'), () => { S.failed = false; S.ensure(); T.render(); }) : T.state(T.t('ui_instapic_app_loading'))).parentNode;
    }
    const dm = I.tab === 'dm' && !I.user && !I.viewId;
    const el = T.h(`<div class="ip ${dm ? 'ip--dm' : ''}">
      <nav class="ip-nav"><div class="ip-logo">Instapic</div>
        ${NAV().map((n) => `<button class="ip-navi ${I.tab === n[0] && !I.user && !I.viewId ? 'is-on' : ''}" data-tab="${n[0]}">${ic(n[1])}<span>${n[2]}</span></button>`).join('')}
        <button class="ip-navi" data-act="create">${ic('plus')}<span>${T.t('ui_instapic_create')}</span></button>
        <button class="ip-navi ${I.user === S.me.username ? 'is-on' : ''}" data-user="${esc(S.me.username)}">${S.av(S.me, 26)}<span>${T.t('ui_instapic_profile')}</span></button>
        ${S.accountHtml()}
      </nav>
      ${dm ? S.dmHtml() : mainHtml()}
    </div>`);

    if (I.sv) { el.appendChild(T.h(storyViewHtml())); storyArm(); }
    S.guard(el);
    el.querySelectorAll('img[data-pic]').forEach((img) => img.addEventListener('error', () => { img.style.visibility = 'hidden'; }));
    if (dm) S.dmBind(el);
    const cin = el.querySelector('[data-cmtin]');
    const sendComment = () => {
      const text = I.comment.trim(), id = I.viewId;
      if (!text || !id) return;
      S.rpc('comment', { id, text }).then((res) => {
        if (!res.ok) { S.say(S.why(res)); return; }
        I.comment = '';
        everyPost(id, (p) => { p.comments = (Number(p.comments) || 0) + 1; });
        loadView(id);
      });
    };
    if (cin) {
      cin.addEventListener('input', () => { I.comment = cin.value; });
      cin.addEventListener('keydown', (e) => { if (e.key === 'Enter') sendComment(); });
    }
    const q = el.querySelector('[data-q]');
    if (q) q.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter') return;
      I.q = q.value.trim();
      if (I.q.length < 2) { I.people = null; T.render(); return; }
      S.rpc('people', { q: I.q }).then((res) => { if (res.ok) { I.people = res.data; S.rerender(); } });
    });

    el.addEventListener('click', (e) => {
      if (I.sv) {
        const cur = svCurrent();
        if (e.target.closest('[data-sv-close]')) { closeStory(); return; }
        const step = e.target.closest('[data-sv-step]');
        if (step) { stepStory(Number(step.dataset.svStep)); return; }
        if (cur && e.target.closest('[data-sv-views]')) { storyViewers(cur.it.id); return; }
        if (cur && e.target.closest('[data-sv-del]')) {
          clearTimeout(svTimer);
          S.rpc('storyRemove', { id: cur.it.id }).then((res) => { if (!res.ok) { S.say(S.why(res)); return; } closeStory(); loadStories(); });
          return;
        }
        if (cur && e.target.closest('[data-sv-user]')) { const name = cur.g.account.username; closeStory(); loadProfile(name); T.render(); return; }
        if (e.target.closest('.ip-sv')) return;
      }
      if (e.target.closest('[data-story-new]')) { if (T.storyChoice) T.storyChoice(createStory); else createStory(); return; }
      const story = e.target.closest('[data-story]');
      if (story) { openStory(Number(story.dataset.story)); return; }
      if (S.accountClick(e)) return;
      const tab = e.target.closest('[data-tab]');
      if (tab) {
        I.tab = tab.dataset.tab; I.user = null; I.prof = null; I.viewId = null; I.view = null; I.posts = null; I.notes = null; I.people = null; I.q = '';
        T.render();
        if (I.tab === 'home' || I.tab === 'explore') loadFeed(false);
        return;
      }
      const postEl = e.target.closest('[data-post]'), id = postEl ? postEl.dataset.post : null;
      const sl = e.target.closest('[data-slide]');
      if (sl && id) { I.slide[id] = Math.max(0, (I.slide[id] || 0) + Number(sl.dataset.slide)); T.render(); return; }
      const a = e.target.closest('[data-act]');
      const user = e.target.closest('[data-user]');
      if (user && !a) { loadProfile(user.dataset.user); T.render(); return; }
      const open = e.target.closest('[data-open]');
      if (open && !a) { I.view = null; I.comment = ''; loadView(open.dataset.open); T.render(); return; }
      if (!a) return;
      switch (a.dataset.act) {
        case 'create': if (T.storyChoice) T.storyChoice(createStory, createSheet); else createSheet(); break;
        case 'back': I.viewId = null; I.view = null; if (!I.posts) loadFeed(false); T.render(); break;
        case 'more': loadFeed(true); break;
        case 'open': I.view = null; I.comment = ''; loadView(id); T.render(); break;
        case 'comment': sendComment(); break;
        case 'like':
          S.rpc('like', { id }).then((res) => { if (res.ok) { everyPost(id, (p) => { if (p.liked !== res.liked) p.likes = Math.max(0, (Number(p.likes) || 0) + (res.liked ? 1 : -1)); p.liked = res.liked; }); S.rerender(); } });
          break;
        case 'del':
          S.rpc('remove', { id }).then((res) => {
            if (!res.ok) { S.say(S.why(res)); return; }
            I.viewId = null; I.view = null;
            if (I.posts) I.posts = I.posts.filter((p) => p.id !== id);
            S.rerender();
          });
          break;
        case 'report': if (id) reportSheet('post', id); break;
        case 'repcmt': { const cmt = a.closest('[data-cmt]'); if (cmt) reportSheet('comment', cmt.dataset.cmt); break; }
        case 'delcmt': {
          const cmt = a.closest('[data-cmt]');
          if (cmt) S.rpc('removeComment', { id: cmt.dataset.cmt }).then((res) => { if (res.ok) { everyPost(I.viewId, (p) => { p.comments = Math.max(0, (Number(p.comments) || 0) - 1); }); loadView(I.viewId); } else S.say(S.why(res)); });
          break;
        }
        case 'follow':
          S.rpc('follow', { username: I.user }).then((res) => {
            if (!res.ok || !I.prof) return;
            if (res.following !== I.prof.following) I.prof.followers = Math.max(0, (Number(I.prof.followers) || 0) + (res.following ? 1 : -1));
            I.prof.following = res.following; I.prof.requested = !!res.requested;
            S.rerender();
          });
          break;
        case 'msg': I.tab = 'dm'; S.openDm(I.user); I.user = null; I.prof = null; T.render(); break;
        case 'logout': S.logout(); break;
        case 'edit': S.editProfile(() => loadProfile(S.me.username)); break;
        default: break;
      }
    });
    return el;
  };

  T.tick[APP] = () => {
    if (!S.me) { S.recheck(); return; }
    if (I.tab === 'dm') { S.dmTick(); return; }
    const focus = document.activeElement;
    if (focus && focus.matches('.ip input, .ip textarea')) return;
    if (I.tab === 'home' && !I.user && !I.viewId && !(I.posts && I.posts.length > 18)) loadFeed(false);
  };
})(window);
