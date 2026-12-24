(function (global) {
  const T = global.Tablet, esc = T.esc, ic = T.ic;
  const APP = 'trendy';
  const NAV = () => [['all', 'home', T.t('ui_trendy_nav_all')], ['following', 'people', T.t('ui_trendy_nav_following')], ['saved', 'star', T.t('ui_trendy_nav_saved')]];
  const REASONS = { get photo() { return T.t('ui_trendy_err_photo'); } };
  const BADGE = () => `<span class="tr-ver" title="${T.t('ui_trendy_verified')}"><svg viewBox="0 0 24 24"><path fill="currentColor" d="M12 1.8l2.6 1.9 3.2-.2 1 3 2.6 1.9-1 3 1 3-2.6 1.9-1 3-3.2-.2L12 22.2l-2.6-1.9-3.2.2-1-3-2.6-1.9 1-3-1-3 2.6-1.9 1-3 3.2.2Z"/><path d="M8 12.2l2.7 2.7 5.3-5.6" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></span>`;

  const V = {};
  const reset = () => Object.assign(V, { mode: 'all', videos: null, more: false, at: 0, user: null, prof: null, grid: false, comments: null, showComments: false, draft: '', seen: {} });
  reset();

  const S = T.social({ app: APP, name: 'Trendy', prefix: 'tr', icon: 'play', reasons: REASONS, onReset: reset, onLogin: () => loadFeed(false) });

  const feedKey = () => [V.mode, V.user].join('|');
  const cur = () => (V.videos ? V.videos[V.at] : null);
  function loadFeed(append) {
    const want = feedKey();
    const before = append && V.videos && V.videos.length ? V.videos[V.videos.length - 1].ts : null;
    const args = { before };
    if (V.user) args.user = V.user; else args.mode = V.mode;
    S.rpc('feed', args).then((res) => {
      if (want !== feedKey() || !res.ok) return;
      V.videos = append && V.videos ? V.videos.concat(res.data.videos) : res.data.videos;
      V.more = res.data.more;
      if (!append) V.at = 0;
      S.rerender();
    });
  }
  function loadComments() { const v = cur(); if (!v) return; const id = v.id; S.rpc('comments', { id }).then((res) => { if (res.ok && cur() && cur().id === id) { V.comments = res.data; S.rerender(); } }); }
  function loadProfile(username) {
    V.user = username; V.prof = null; V.videos = null; V.grid = true; V.showComments = false; V.comments = null;
    S.rpc('profile', { username }).then((res) => { if (V.user !== username) return; if (res.ok) V.prof = res.data; else { V.user = null; V.grid = false; S.say(S.why(res)); } S.rerender(); });
    loadFeed(false);
  }
  const step = (d) => {
    if (!V.videos) return;
    const next = V.at + d;
    if (next < 0 || next >= V.videos.length) { if (d > 0 && V.more) loadFeed(true); return; }
    V.at = next; V.comments = null; V.draft = '';
    if (V.showComments) loadComments();
    if (V.at >= V.videos.length - 2 && V.more) loadFeed(true);
    T.render();
  };
  const num = (n) => { const v = Number(n) || 0; return v >= 1000 ? T.t('ui_trendy_thousands', { n: T.num(Number((v / 1000).toFixed(v >= 10000 ? 0 : 1)), v >= 10000 ? 0 : 1) }) : String(v); };

  function playerHtml() {
    const v = cur();
    if (!V.videos) return `<div class="tr-none">${T.t('ui_trendy_videos_loading')}</div>`;
    if (!v) return `<div class="tr-none">${V.mode === 'following' ? T.t('ui_trendy_following_empty') : V.mode === 'saved' ? T.t('ui_trendy_saved_empty') : T.t('ui_trendy_no_videos')}</div>`;
    return `<div class="tr-stage"><button class="tr-step" data-step="-1" ${V.at === 0 ? 'disabled' : ''}>${ic('up')}</button>
      <div class="tr-phone" data-video="${esc(v.id)}">${v.src ? `<video src="${esc(v.src)}" loop playsinline ${T.st.open ? 'autoplay' : ''} data-player></video>` : `<div class="tr-none">${T.t('ui_trendy_unplayable')}</div>`}
        <div class="tr-cap"><b data-user="${esc(v.account.username)}">@${esc(v.account.username)}</b>${v.account.verified ? BADGE() : ''}${v.caption ? `<p>${esc(v.caption)}</p>` : ''}<span>${S.ago(v.ts)} · ${T.t('ui_trendy_views', { n: num(v.views) })}</span></div></div>
      <div class="tr-rail"><div class="tr-who" data-user="${esc(v.account.username)}">${S.av(v.account, 46)}</div>
        ${v.account.username === S.me.username ? '' : `<button class="tr-follow ${v.following ? 'is-on' : ''}" data-act="follow">${v.following ? T.t('ui_trendy_following') : T.t('ui_trendy_follow')}</button>`}
        <button class="tr-act ${v.liked ? 'is-liked' : ''}" data-act="like">${ic('heart')}<span>${num(v.likes)}</span></button>
        <button class="tr-act ${V.showComments ? 'is-on' : ''}" data-act="comments">${ic('chat')}<span>${num(v.comments)}</span></button>
        <button class="tr-act ${v.saved ? 'is-saved' : ''}" data-act="save">${ic('star')}<span>${num(v.saves)}</span></button>
        ${v.account.username === S.me.username ? `<button class="tr-act" data-act="del">${ic('trash')}<span>${T.t('ui_trendy_delete')}</span></button>` : ''}</div>
      <button class="tr-step" data-step="1" ${V.at >= V.videos.length - 1 && !V.more ? 'disabled' : ''}>${ic('down')}</button></div>
      ${V.showComments ? `<aside class="tr-cmts"><div class="tr-cmts__head"><b>${T.t('ui_trendy_comments')}</b><button class="tr-ico" data-act="comments">${ic('close')}</button></div>
        <div class="tr-cmts__list">${V.comments ? (V.comments.map((c) => `<div class="tr-cmt ${c.reply ? 'tr-cmt--reply' : ''}" data-cmt="${esc(c.id)}">${S.av(c.account, 30)}<div style="flex:1;min-width:0"><b data-user="${esc(c.account.username)}">${esc(c.account.username)}</b>${c.account.verified ? BADGE() : ''}<p>${esc(c.text)}</p><span>${S.ago(c.ts)}${c.mine ? ` · <a data-act="delcmt">${T.t('ui_trendy_delete')}</a>` : ''}</span></div></div>`).join('') || `<div class="tr-none">${T.t('ui_trendy_no_comments')}</div>`) : `<div class="tr-none">${T.t('ui_trendy_loading')}</div>`}</div>
        <div class="tr-addcmt"><input maxlength="550" placeholder="${T.t('ui_trendy_comment_placeholder')}" value="${esc(V.draft)}" data-cmtin><button data-act="comment">${T.t('ui_trendy_post')}</button></div></aside>` : ''}`;
  }

  function profileHtml() {
    const pr = V.prof;
    return `<div class="tr-profile">${pr ? `<div class="tr-prof">${S.av(pr, 96)}<div style="flex:1;min-width:0"><div class="tr-prof__name">@${esc(pr.username)}${pr.verified ? BADGE() : ''}</div><div class="tr-sub">${esc(pr.display || '')}</div>
          <div class="tr-prof__stats"><span><b>${num(pr.followingCount)}</b> ${T.t('ui_trendy_nav_following')}</span><span><b>${num(pr.followers)}</b> ${T.t('ui_trendy_followers')}</span><span><b>${num(pr.posts)}</b> ${T.t('ui_trendy_videos')}</span></div>${pr.bio ? `<p>${esc(pr.bio)}</p>` : ''}</div>
          ${pr.me ? `<button class="tr-btn tr-btn--line" data-act="edit">${T.t('ui_trendy_edit_profile')}</button><button class="tr-btn tr-btn--line" data-act="logout">${T.t('ui_trendy_logout')}</button>` : `<button class="tr-btn ${pr.following ? 'tr-btn--line' : ''}" data-act="pfollow">${pr.following ? T.t('ui_trendy_following') : T.t('ui_trendy_follow')}</button>`}</div>
        ${V.videos ? (V.videos.length ? `<div class="tr-grid">${V.videos.map((v, i) => `<button class="tr-tile" data-play="${i}">${v.src ? `<video src="${esc(v.src)}#t=0.5" preload="metadata" muted></video>` : ''}<span>${ic('play')}${num(v.views)}</span></button>`).join('')}</div>` : `<div class="tr-none">${T.t('ui_trendy_no_videos')}</div>`) : `<div class="tr-none">${T.t('ui_trendy_loading')}</div>`}` : `<div class="tr-none">${T.t('ui_trendy_loading')}</div>`}</div>`;
  }

  function uploadSheet() {
    let pick = null;
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_trendy_upload_title')}</b><button class="sh-link" data-ok><b>${T.t('ui_trendy_post')}</b></button></div>
      <div class="sh-pad"><p class="sh-text">${T.t('ui_trendy_upload_lead')}</p><div class="tr-picks" data-picks><div class="tr-sub">${T.t('ui_trendy_videos_loading')}</div></div>
      <input class="sh-in sh-in--box" maxlength="100" placeholder="${T.t('ui_trendy_caption')}" style="margin-top:10px" data-f="caption"><p class="bk-err" data-err></p></div>`,
    (root, close) => {
      const picks = root.querySelector('[data-picks]'), err = root.querySelector('[data-err]');
      let list = [];
      const draw = () => { picks.innerHTML = list.length ? list.map((u, i) => `<button class="${u === pick ? 'is-on' : ''}" data-i="${i}"><video src="${esc(u)}#t=0.5" preload="metadata" muted></video></button>`).join('') : `<div class="tr-sub">${T.t('ui_trendy_gallery_empty')}</div>`; };
      T.rpc(APP, 'videos').then((res) => { list = res.ok && Array.isArray(res.data) ? res.data : []; draw(); });
      let busy = false;
      root.addEventListener('click', (e) => {
        const b = e.target.closest('[data-i]');
        if (b) { pick = list[Number(b.dataset.i)]; draw(); return; }
        if (!e.target.closest('[data-ok]') || busy) return;
        if (!pick) { err.textContent = T.t('ui_trendy_pick_video'); return; }
        busy = true;
        S.rpc('upload', { video: pick, caption: root.querySelector('[data-f="caption"]').value }).then((res) => {
          busy = false;
          if (!res.ok) { err.textContent = S.why(res); return; }
          close();
          V.user = null; V.prof = null; V.grid = false; V.mode = 'all'; V.videos = null;
          loadFeed(false);
          S.rerender();
        });
      });
    }, 'tr-sheet');
  }

  let signup = false;
  function loginView() {
    const el = T.h(`<div class="tr tr--login"><div class="tr-login"><div class="tr-logo">${ic('play')}<span>Trendy</span></div>
      <p class="tr-sub">${signup ? T.t('ui_trendy_signup_lead') : T.t('ui_trendy_login_lead')}</p>
      ${signup ? `<input placeholder="${T.t('ui_trendy_name')}" maxlength="30" autocomplete="off" data-f="display">` : ''}<input placeholder="${T.t('ui_trendy_username')}" maxlength="21" autocomplete="off" data-f="username"><input type="password" placeholder="${T.t('ui_trendy_password')}" maxlength="100" autocomplete="off" data-f="password">
      <p class="tr-err" data-err></p><button class="tr-btn tr-btn--wide" data-login>${signup ? T.t('ui_trendy_signup') : T.t('ui_trendy_login')}</button>
      <p class="tr-sub tr-login__switch">${signup ? `${T.t('ui_trendy_have_account')} <a data-mode>${T.t('ui_trendy_login')}</a>` : `${T.t('ui_trendy_no_account')} <a data-mode>${T.t('ui_trendy_signup')}</a>`}</p></div></div>`);
    S.bindLogin(el);
    el.querySelector('.tr-login__switch [data-mode]').addEventListener('click', () => { signup = !signup; T.render(); });
    return el;
  }

  T.views[APP] = () => {
    S.sync();
    if (!S.me && S.checked) return loginView();
    if (!S.me) {
      S.ensure();
      return T.h('<div class="tr tr--login"></div>').appendChild(S.failed ? T.state(T.t('ui_trendy_unavailable'), () => { S.failed = false; S.ensure(); T.render(); }) : T.state(T.t('ui_trendy_app_loading'))).parentNode;
    }
    const had = document.activeElement && document.activeElement.matches('.tr [data-cmtin]');
    const old = document.querySelector('.tr [data-player]');
    const keep = old && cur() && old.closest('[data-video]').dataset.video === cur().id ? { time: old.currentTime, paused: old.paused, muted: old.muted } : null;
    const el = T.h(`<div class="tr ${V.showComments && !V.grid ? 'tr--cmts' : ''}">
      <nav class="tr-nav"><div class="tr-logo">${ic('play')}<span>Trendy</span></div>
        ${NAV().map((n) => `<button class="tr-navi ${!V.user && V.mode === n[0] ? 'is-on' : ''}" data-mode="${n[0]}">${ic(n[1])}<span>${n[2]}</span></button>`).join('')}
        <button class="tr-navi" data-act="upload">${ic('plus')}<span>${T.t('ui_trendy_upload')}</span></button>
        <button class="tr-navi ${V.user === S.me.username ? 'is-on' : ''}" data-user="${esc(S.me.username)}">${S.av(S.me, 26)}<span>${T.t('ui_trendy_profile')}</span></button>
        ${S.accountHtml()}
      </nav>
      ${V.grid ? profileHtml() : playerHtml()}
    </div>`);

    S.guard(el);
    const player = el.querySelector('[data-player]');
    const v = cur();
    if (player && v) {
      if (keep) { player.muted = keep.muted; player.addEventListener('loadedmetadata', () => { try { player.currentTime = keep.time; } catch (e) { player.currentTime = 0; } if (keep.paused) player.pause(); }, { once: true }); }
      player.addEventListener('click', () => { if (player.paused) player.play(); else player.pause(); });
      player.addEventListener('error', () => { const box = player.parentNode; player.remove(); box.insertAdjacentHTML('afterbegin', `<div class="tr-none">${T.t('ui_trendy_unplayable')}</div>`); });
      if (!V.seen[v.id]) { V.seen[v.id] = true; S.rpc('seen', { id: v.id }); }
    }
    const cin = el.querySelector('[data-cmtin]');
    const sendComment = () => {
      const text = V.draft.trim(), vid = cur();
      if (!text || !vid) return;
      S.rpc('comment', { id: vid.id, text }).then((res) => {
        if (!res.ok) { S.say(S.why(res)); return; }
        V.draft = '';
        vid.comments = (Number(vid.comments) || 0) + 1;
        loadComments();
      });
    };
    if (cin) {
      cin.addEventListener('input', () => { V.draft = cin.value; });
      cin.addEventListener('keydown', (e) => { if (e.key === 'Enter') sendComment(); });
      if (had) requestAnimationFrame(() => { cin.focus(); cin.setSelectionRange(cin.value.length, cin.value.length); });
    }
    el.addEventListener('wheel', (e) => { if (V.grid || e.target.closest('.tr-cmts')) return; if (Math.abs(e.deltaY) > 30 && !V.wheel) { V.wheel = true; setTimeout(() => { V.wheel = false; }, 450); step(e.deltaY > 0 ? 1 : -1); } }, { passive: true });
    el.addEventListener('click', (e) => {
      if (S.accountClick(e)) return;
      const mode = e.target.closest('[data-mode]');
      if (mode) { V.mode = mode.dataset.mode; V.user = null; V.prof = null; V.grid = false; V.videos = null; V.comments = null; V.showComments = false; T.render(); loadFeed(false); return; }
      const st = e.target.closest('[data-step]');
      if (st) { step(Number(st.dataset.step)); return; }
      const play = e.target.closest('[data-play]');
      if (play) { V.grid = false; V.at = Number(play.dataset.play); V.comments = null; T.render(); return; }
      const a = e.target.closest('[data-act]');
      const user = e.target.closest('[data-user]');
      if (user && !a) { loadProfile(user.dataset.user); T.render(); return; }
      if (!a) return;
      const vid = cur();
      switch (a.dataset.act) {
        case 'upload': uploadSheet(); break;
        case 'logout': S.logout(); break;
        case 'edit': S.editProfile(() => loadProfile(S.me.username)); break;
        case 'comments': V.showComments = !V.showComments; if (V.showComments) { V.comments = null; loadComments(); } T.render(); break;
        case 'comment': sendComment(); break;
        case 'like': if (vid) S.rpc('like', { id: vid.id }).then((res) => { if (res.ok) { if (vid.liked !== res.liked) vid.likes = Math.max(0, (Number(vid.likes) || 0) + (res.liked ? 1 : -1)); vid.liked = res.liked; S.rerender(); } }); break;
        case 'save': if (vid) S.rpc('save', { id: vid.id }).then((res) => { if (res.ok) { if (vid.saved !== res.saved) vid.saves = Math.max(0, (Number(vid.saves) || 0) + (res.saved ? 1 : -1)); vid.saved = res.saved; S.rerender(); } }); break;
        case 'follow': if (vid) S.rpc('follow', { username: vid.account.username }).then((res) => { if (res.ok) { (V.videos || []).forEach((x) => { if (x.account.username === vid.account.username) x.following = res.following; }); S.rerender(); } }); break;
        case 'pfollow': S.rpc('follow', { username: V.user }).then((res) => { if (res.ok && V.prof) { if (res.following !== V.prof.following) V.prof.followers = Math.max(0, (Number(V.prof.followers) || 0) + (res.following ? 1 : -1)); V.prof.following = res.following; S.rerender(); } }); break;
        case 'del': if (vid) S.rpc('remove', { id: vid.id }).then((res) => { if (!res.ok) { S.say(S.why(res)); return; } V.videos = V.videos.filter((x) => x.id !== vid.id); V.at = Math.min(V.at, Math.max(0, V.videos.length - 1)); V.comments = null; S.rerender(); }); break;
        case 'delcmt': { const c = a.closest('[data-cmt]'); if (c) S.rpc('removeComment', { id: c.dataset.cmt }).then((res) => { if (res.ok) { if (vid) vid.comments = Math.max(0, (Number(vid.comments) || 0) - 1); loadComments(); } else S.say(S.why(res)); }); break; }
        default: break;
      }
    });
    return el;
  };

  T.tick[APP] = () => { if (!S.me) S.recheck(); };
})(window);
