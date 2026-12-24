(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic, xm = T.liXmas;
  const APP = 'lifeinvader';
  const REASONS = ['wrong', 'locked', 'banned', 'full', 'name', 'display', 'password', 'email', 'limit', 'taken', 'photo', 'mail', 'busy', 'expired', 'code', 'empty', 'owner', 'unknown', 'self', 'session', 'gone', 'adfirm', 'needemail', 'done', 'error'];
  const COLORS = ['#d7262e', '#2d6cdf', '#2f9e5b', '#8e44ad', '#e67e22', '#16a085', '#34495e', '#c0392b'];
  const LOGO = '<div class="li-logo"><span>life</span>invader</div>';
  const BADGE = () => `<span class="li-ver" title="${T.t('ui_li_verified_firm')}"><svg viewBox="0 0 24 24"><path fill="currentColor" d="M12 1.8l2.6 1.9 3.2-.2 1 3 2.6 1.9-1 3 1 3-2.6 1.9-1 3-3.2-.2L12 22.2l-2.6-1.9-3.2.2-1-3-2.6-1.9 1-3-1-3 2.6-1.9 1-3 3.2.2Z"/><path d="M8 12.2l2.7 2.7 5.3-5.6" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></span>`;

  const REACT = { like: ['👍'], love: ['❤️'], haha: ['😂'], wow: ['😮'], sad: ['😢'], angry: ['😡'] };
  const rl = (k) => T.t('ui_li_react_' + k);
  const EMOJI = ['😀', '😁', '😂', '🤣', '😊', '😍', '😘', '😎', '🤔', '😏', '😴', '😭', '😡', '🤯', '🥳', '😇', '🙄', '😬', '🤝', '👍', '👎', '👏', '🙏', '💪', '👋', '🤙', '✌️', '👀', '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '💔', '🔥', '✨', '⭐', '🎉', '🎁', '💯', '✅', '❌', '⚠️', '💰', '💵', '💎', '🚗', '🏎️', '🏍️', '🚓', '🚑', '🚒', '🚁', '✈️', '⛽', '🔧', '🏠', '🏢', '🍔', '🍕', '🌭', '🍟', '☕', '🍺', '🍷', '🥃', '🎵', '🎧', '🎮', '📱', '📷', '📍', '🕒', '🌴', '🌞', '🌙', '🌧️', '🐶', '🐱'];
  const mark = (t) => t.replace(/[\u0001-\u0004]/g, '').replace(/\*\*(?=\S)([^*\n]+?)(?<=\S)\*\*/g, '\u0001$1\u0002').replace(/\*(?=\S)([^*\n]+?)(?<=\S)\*/g, '\u0003$1\u0004');
  const unmark = (h) => h.replace(/\u0001/g, '<strong>').replace(/\u0002/g, '</strong>').replace(/\u0003/g, '<em>').replace(/\u0004/g, '</em>');
  const plain = (text) => mark(String(text || '')).replace(/[\u0001-\u0004]/g, '');
  const emojiBox = () => `<div class="li-emoji" hidden data-emojibox>${EMOJI.map((x) => `<button type="button" data-emo="${x}">${x}</button>`).join('')}</div>`;
  const insertText = (field, before, after) => {
    if (!field) return;
    const s = field.selectionStart == null ? field.value.length : field.selectionStart;
    const e = field.selectionEnd == null ? s : field.selectionEnd;
    const next = field.value.slice(0, s) + before + field.value.slice(s, e) + (after || '') + field.value.slice(e);
    if (field.maxLength > 0 && next.length > field.maxLength) return;
    field.value = next;
    field.focus();
    if (after) field.setSelectionRange(s + before.length, e + before.length);
    else field.setSelectionRange(s + before.length, s + before.length);
    field.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const writeTools = (e, scope) => {
    const fm = e.target.closest('[data-fmt]');
    if (fm) { insertText(scope.querySelector('[data-text]'), fm.dataset.fmt, fm.dataset.fmt); return true; }
    const toggle = e.target.closest('[data-emoji]');
    if (toggle) {
      const box = toggle.closest('[data-write]').querySelector('[data-emojibox]');
      scope.querySelectorAll('[data-emojibox]').forEach((b) => { if (b !== box) b.hidden = true; });
      if (box) box.hidden = !box.hidden;
      return true;
    }
    const emo = e.target.closest('[data-emo]');
    if (emo) { insertText(emo.closest('[data-write]').querySelector('[data-text],[data-cmtin]'), emo.dataset.emo); return true; }
    return false;
  };
  const rich = (text) => unmark(mark(String(text || '')).split(/(#[\p{L}\p{N}_]{1,40})/gu).map((part, i) => (i % 2 ? `<a class="li-tag" data-tag="${esc(part.slice(1))}">${esc(part)}</a>` : esc(part))).join(''));

  const L = { gate: { email: '', code: '' }, bell: false, notices: null, single: null, tag: '', reg: null, regDraft: null, resetName: null, owner: null, tokens: [], state: null, me: null, filter: 'all', profile: null, q: '', data: null, open: {}, draft: { text: '', image: null }, loading: false, failed: false, at: 0 };

  const key = (name) => `te_apps:${st.me.key || 'x'}:li:${name}`;
  const read = (name) => { try { return global.localStorage.getItem(key(name)); } catch (e) { return null; } };
  const write = (name, value) => { try { global.localStorage.setItem(key(name), value); } catch (e) { L.volatile = true; } };
  const loadTokens = () => { try { const v = JSON.parse(read('tokens') || '[]'); return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : []; } catch (e) { return []; } };
  const storeTokens = () => write('tokens', JSON.stringify(L.tokens));

  const active = () => st.open && st.app === APP;
  const rerender = () => { if (active()) T.render(); };
  const say = (text, icon) => T.toast('Life Invader', text, icon || 'globe');
  const waitText = (seconds) => { const m = Math.max(1, Math.ceil((Number(seconds) || 0) / 60)); return m === 1 ? T.t('ui_li_wait_one') : T.t('ui_li_wait_other', { n: m }); };
  const why = (res) => {
    if (res && res.reason === 'adwait') return T.t('ui_li_err_adwait', { time: waitText(res.wait) });
    return T.t('ui_li_err_' + (res && REASONS.includes(res.reason) ? res.reason : 'error'));
  };
  const sheet = (html, onMount) => T.modal(html, onMount, 'li-sheet');
  const rpc = (op, args) => T.rpc(APP, op, Object.assign({ tokens: L.tokens }, args || {})).then((res) => {
    if (res && !res.ok && res.reason === 'session' && op !== 'state' && op !== 'feed') loadState();
    return res;
  });
  const me = () => (L.state ? L.state.accounts.find((a) => a.id === L.me) || L.state.accounts[0] : null);

  const av = (acc, size) => {
    const s = size || 40, name = String((acc && (acc.display || acc.name)) || '?');
    if (acc && acc.avatar) return `<span class="li-av" style="width:${s}px;height:${s}px"><img src="${esc(acc.avatar)}" alt="" data-av></span>`;
    let n = 0;
    for (const c of name) n += c.charCodeAt(0);
    const init = name.split(/\s+/).filter(Boolean).map((x) => x[0]).join('').slice(0, 2).toUpperCase();
    return `<span class="li-av" style="width:${s}px;height:${s}px;background:${COLORS[n % COLORS.length]};font-size:${Math.round(s * 0.36)}px">${esc(init)}</span>`;
  };
  const ago = (ts) => {
    const d = Math.max(0, Math.floor(Date.now() / 1000) - (Number(ts) || 0));
    if (d < 60) return T.t('ui_li_ago_now');
    if (d < 3600) return T.t('ui_li_ago_min', { n: Math.floor(d / 60) });
    if (d < 86400) return T.t('ui_li_ago_hours', { n: Math.floor(d / 3600) });
    return T.date(ts * 1000, { day: '2-digit', month: '2-digit', year: 'numeric' });
  };
  const who = (acc) => `<span class="li-who" data-profile="${esc(acc.name)}">${esc(acc.display)}</span>${acc.verified ? BADGE() : ''}`;

  const reset = () => { L.gate = { email: '', code: '' }; L.tokens = []; L.state = null; L.me = null; L.filter = 'all'; L.profile = null; L.q = ''; L.tag = ''; L.data = null; L.open = {}; L.draft = { text: '', image: null }; L.loading = false; L.failed = false; L.at = 0; };
  const sync = () => {
    if (L.owner === st.me.key) return;
    reset();
    L.owner = st.me.key;
    L.tokens = loadTokens();
    L.me = Number(read('active')) || null;
    L.reg = null;
    L.regDraft = null;
    L.resetName = null;
    loadPending();
  };
  function loadPending() {
    const owner = L.owner;
    T.rpc(APP, 'pending').then((res) => {
      if (owner !== L.owner) return;
      const next = res.ok && res.data ? res.data : null;
      if (!!next !== !!L.reg || (next && L.reg && next.name !== L.reg.name)) { L.reg = next; rerender(); } else L.reg = next;
    });
  }

  const page = () => [L.filter, L.profile, L.q, L.tag, L.single].join('|');
  const nav = (patch) => {
    Object.assign(L, patch || {});
    if (L.data && L.dataSig === page()) { loadFeed(false); return; }
    L.open = {};
    if ((L.profile || null) !== (L.dataProfile || null)) L.data = null;
    else if (L.data) L.busy = true;
    T.render();
    const main = active() && document.querySelector('#view .li-main');
    if (main) main.scrollTop = 0;
    loadFeed(false);
  };
  const loadFeed = (append) => {
    const sig = () => [L.filter, L.profile, L.q, L.tag, L.me, L.single].join('|');
    const want = sig();
    const regular = append && L.data ? L.data.posts.filter((p) => !p.sponsored) : [];
    const before = regular.length ? regular[regular.length - 1].id : null;
    rpc('feed', L.single ? { filter: 'all', post: L.single, as: L.me, before } : { filter: L.profile || L.tag ? 'all' : L.filter, profile: L.profile, q: L.profile || L.tag ? '' : L.q, tag: L.profile ? '' : L.tag, as: L.me, before }).then((res) => {
      if (want !== sig()) return;
      if (!res.ok) {
        if (L.busy) { L.busy = false; rerender(); }
        if (res.reason === 'session') loadState();
        else if (res.reason === 'gone') { L.profile = null; say(why(res)); loadFeed(false); }
        return;
      }
      if (append && L.data) { res.data.posts = L.data.posts.concat(res.data.posts); }
      L.data = res.data;
      L.dataSig = page();
      L.dataProfile = L.profile || null;
      L.busy = false;
      L.at = Date.now();
      rerender();
    });
  };

  const loadState = () => {
    if (L.loading) return;
    L.loading = true;
    rpc('state').then((res) => {
      L.loading = false;
      if (!res.ok) { L.failed = true; rerender(); return; }
      L.failed = false;
      L.state = res.data;
      const alive = res.data.accounts.filter((a) => a.own && a.token).map((a) => a.token);
      if (alive.join() !== L.tokens.join()) { L.tokens = alive; storeTokens(); }
      if (!res.data.accounts.some((a) => a.id === L.me)) L.me = res.data.accounts.length ? res.data.accounts[0].id : null;
      if (!res.data.accounts.length && L.filter === 'following') L.filter = 'all';
      rerender();
      loadFeed(false);
    });
  };

  const setHudAds = (on) => {
    const hud = L.state && L.state.hudAds;
    if (!hud) return;
    hud.on = on;
    hud.hint = false;
    rerender();
    rpc('hudAds', { on }).then((res) => {
      if (!res.ok) { say(why(res)); loadState(); return; }
      if (L.state) L.state.hudAds = res.data;
      say(on ? T.t('ui_li_hudads_on') : T.t('ui_li_hudads_off'), 'megaphone');
      rerender();
    });
  };

  const signedIn = (token, id) => {
    if (!L.tokens.includes(token)) L.tokens.push(token);
    storeTokens();
    L.me = id;
    write('active', String(id));
    L.state = null;
    L.data = null;
    L.profile = null;
    loadState();
    rerender();
  };

  const adopt = (name) => rpc('adopt', { name }).then((res) => { if (!res.ok) { say(why(res)); return; } signedIn(res.token, res.id); });
  const logout = (acc) => {
    L.tokens = L.tokens.filter((t) => t !== acc.token);
    storeTokens();
    L.state = null; L.data = null; L.me = null;
    L.loading = true;
    rerender();
    T.rpc(APP, 'logout', { token: acc.token }).then(() => { L.loading = false; loadState(); });
  };
  const refresh = () => {
    const owner = L.owner, sent = L.tokens.join();
    rpc('state').then((res) => {
      if (!res.ok || !L.state || L.loading || owner !== L.owner || sent !== L.tokens.join()) return;
      const offers = (list) => (list || []).map((b) => b.name).join();
      if (!L.state.accounts.length && (res.data.accounts.length || offers(res.data.birdy) !== offers(L.state.birdy))) { L.state = null; loadState(); return; }
      if (JSON.stringify(res.data) === JSON.stringify(L.state)) return;
      L.state = res.data;
      const alive = res.data.accounts.filter((a) => a.own && a.token).map((a) => a.token);
      if (alive.join() !== L.tokens.join()) { L.tokens = alive; storeTokens(); }
      if (!res.data.accounts.some((a) => a.id === L.me)) { L.me = res.data.accounts.length ? res.data.accounts[0].id : null; loadFeed(false); }
      rerender();
    });
  };

  const loadComments = (postId) => rpc('comments', { post: postId, as: L.me }).then((res) => {
    if (res.ok) { L.open[postId] = res.data; const p = L.data && L.data.posts.find((x) => x.id === postId); if (p) p.comments = res.data.length; rerender(); }
  });

  function loginForm(root, done) {
    const err = root.querySelector('[data-err]');
    const go = () => {
      T.rpc(APP, 'login', { name: root.querySelector('[data-f="name"]').value.trim(), password: root.querySelector('[data-f="password"]').value }).then((res) => {
        if (!res.ok) { err.textContent = why(res); return; }
        done();
        signedIn(res.token, res.id);
      });
    };
    root.querySelector('[data-login]').addEventListener('click', go);
    root.querySelector('[data-f="password"]').addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); });
  }

  function loginSheet() {
    const guest = !(L.state && L.state.accounts.length);
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${guest ? T.t('ui_li_login') : T.t('ui_li_add_account')}</b><span></span></div>
      <div class="sh-pad">
      ${((L.state && L.state.birdy) || []).map((b) => `<button class="li-open" data-adopt="${esc(b.name)}"><b>${T.t('ui_li_birdy_moved', { name: esc(b.name) })}</b><span>${T.t('ui_li_birdy_moved_sub')}</span></button>`).join('')}
      <input class="li-in li-in--wide" placeholder="${T.t('ui_li_username')}" maxlength="21" autocomplete="off" data-f="name">
      <input class="li-in li-in--wide" type="password" placeholder="${T.t('ui_li_password')}" maxlength="64" autocomplete="off" data-f="password">
      <p class="li-err" data-err></p><button class="li-btn li-btn--red li-btn--block" data-login>${T.t('ui_li_login')}</button>
      <button class="sh-link" style="align-self:center" data-reset>${T.t('ui_li_forgot_password')}</button>
      ${guest ? `<div class="li-or"><span>${T.t('ui_li_or')}</span></div><button class="li-btn li-btn--grey li-btn--block" data-signup>${T.t('ui_li_create_account')}</button>` : ''}</div>`,
    (root, close) => {
      loginForm(root, close);
      root.addEventListener('click', (e) => {
        const ad = e.target.closest('[data-adopt]');
        if (ad) { close(); adopt(ad.dataset.adopt); return; }
        if (e.target.closest('[data-reset]')) { close(); resetSheet(); return; }
        if (e.target.closest('[data-signup]')) { close(); signupSheet(); }
      });
    });
  }

  function signupSheet() {
    const d = L.regDraft || { name: '', display: '', email: '', avatar: null };
    L.regDraft = d;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_li_close')}</button><b>${T.t('ui_li_new_account')}</b><span></span></div>
      <div class="sh-pad" data-step="1" ${L.reg ? 'hidden' : ''}>
        <div class="li-avpick"><span data-av></span><button class="li-btn li-btn--grey li-btn--sm" data-photo>${T.t('ui_li_pick_avatar')}</button></div>
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_username_hint')}" maxlength="20" autocomplete="off" value="${esc(d.name)}" data-f="name">
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_display_name')}" maxlength="40" autocomplete="off" value="${esc(d.display)}" data-f="display">
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_email')}" maxlength="100" autocomplete="off" value="${esc(d.email)}" data-f="email">
        <input class="li-in li-in--wide" type="password" placeholder="${T.t('ui_li_password')}" maxlength="64" autocomplete="off" data-f="a">
        <input class="li-in li-in--wide" type="password" placeholder="${T.t('ui_li_password_repeat')}" maxlength="64" autocomplete="off" data-f="b">
        <p class="li-fine">${T.t('ui_li_signup_fine')}</p>
        <p class="li-err" data-err></p><button class="li-btn li-btn--red li-btn--block" data-next>${T.t('ui_li_request_code')}</button>
      </div>
      <div class="sh-pad" data-step="2" ${L.reg ? '' : 'hidden'}>
        <p class="sh-text">${T.t('ui_li_signup_sent', { email: `<b data-mail>${esc(L.reg ? L.reg.email : '')}</b>` })}</p>
        <input class="li-in li-in--wide li-in--code" placeholder="000000" maxlength="6" inputmode="numeric" autocomplete="off" data-f="code">
        <p class="li-err" data-err2></p><button class="li-btn li-btn--red li-btn--block" data-done>${T.t('ui_li_confirm_account')}</button>
        ${T.appById('mail') ? `<button class="li-btn li-btn--grey li-btn--block" data-mailapp>${T.t('ui_li_open_mail')}</button>` : ''}
        <button class="sh-link" style="align-self:center" data-restart>${T.t('ui_li_other_details')}</button>
      </div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]'), err2 = root.querySelector('[data-err2]'), v = (f) => root.querySelector(`[data-f="${f}"]`).value;
      const step = (n) => { root.querySelector('[data-step="1"]').hidden = n !== 1; root.querySelector('[data-step="2"]').hidden = n !== 2; };
      const drawAv = () => { root.querySelector('[data-av]').innerHTML = av({ display: v('display') || v('name') || '?', avatar: d.avatar }, 56); };
      drawAv();
      root.addEventListener('input', (e) => {
        if (!e.target.matches('[data-f="display"],[data-f="name"],[data-f="email"]')) return;
        d.name = v('name'); d.display = v('display'); d.email = v('email');
        drawAv();
      });
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-photo]')) { T.photoPicker((link) => { d.avatar = link; drawAv(); }); return; }
        if (e.target.closest('[data-next]')) {
          if (v('a') !== v('b')) { err.textContent = T.t('ui_li_password_mismatch'); return; }
          err.textContent = '';
          T.rpc(APP, 'register', { name: v('name').trim().toLowerCase(), display: v('display'), email: v('email').trim(), password: v('a'), avatar: d.avatar }).then((res) => {
            if (!res.ok) { err.textContent = why(res); return; }
            L.reg = { name: v('name').trim().toLowerCase(), email: res.email };
            root.querySelector('[data-mail]').textContent = res.email;
            err2.textContent = '';
            step(2);
            root.querySelector('[data-f="code"]').focus();
            rerender();
          });
          return;
        }
        if (e.target.closest('[data-mailapp]')) { close(); T.go('mail'); return; }
        if (e.target.closest('[data-restart]')) { T.rpc(APP, 'cancel'); L.reg = null; err.textContent = ''; step(1); rerender(); return; }
        if (e.target.closest('[data-done]')) {
          T.rpc(APP, 'confirm', { code: v('code') }).then((res) => {
            if (!res.ok) {
              err2.textContent = why(res);
              if (res.reason === 'expired' || res.reason === 'limit' || res.reason === 'taken') { L.reg = null; err.textContent = why(res); step(1); rerender(); } else loadPending();
              return;
            }
            L.reg = null;
            L.regDraft = null;
            close();
            signedIn(res.token, res.id);
            say(T.t('ui_li_account_created'));
          });
        }
      });
    });
  }

  function resetSheet() {
    const open = !!L.resetName;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_li_close')}</button><b>${T.t('ui_li_reset_title')}</b><span></span></div>
      <div class="sh-pad" data-step="1" ${open ? 'hidden' : ''}><p class="sh-text">${T.t('ui_li_reset_intro')}</p>
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_username')}" maxlength="21" autocomplete="off" value="${esc(L.resetName || '')}" data-f="name">
        <p class="li-err" data-err></p><button class="li-btn li-btn--red li-btn--block" data-next>${T.t('ui_li_request_code')}</button></div>
      <div class="sh-pad" data-step="2" ${open ? '' : 'hidden'}><p class="sh-text">${T.t('ui_li_reset_sent')}</p>
        <input class="li-in li-in--wide li-in--code" placeholder="000000" maxlength="6" inputmode="numeric" autocomplete="off" data-f="code">
        <input class="li-in li-in--wide" type="password" placeholder="${T.t('ui_li_new_password')}" maxlength="64" autocomplete="off" data-f="a">
        <p class="li-err" data-err2></p><button class="li-btn li-btn--red li-btn--block" data-done>${T.t('ui_li_save_password')}</button>
        ${T.appById('mail') ? `<button class="li-btn li-btn--grey li-btn--block" data-mailapp>${T.t('ui_li_open_mail')}</button>` : ''}
        <button class="sh-link" style="align-self:center" data-restart>${T.t('ui_li_other_account')}</button></div>`,
    (root, close) => {
      const v = (f) => root.querySelector(`[data-f="${f}"]`).value;
      const step = (n) => { root.querySelector('[data-step="1"]').hidden = n !== 1; root.querySelector('[data-step="2"]').hidden = n !== 2; };
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-next]')) {
          const name = v('name').trim();
          if (name.length < 3) { root.querySelector('[data-err]').textContent = T.t('ui_li_enter_username'); return; }
          T.rpc(APP, 'resetStart', { name }).then(() => { L.resetName = name; step(2); rerender(); });
          return;
        }
        if (e.target.closest('[data-mailapp]')) { close(); T.go('mail'); return; }
        if (e.target.closest('[data-restart]')) { L.resetName = null; step(1); rerender(); return; }
        if (e.target.closest('[data-done]')) {
          T.rpc(APP, 'resetConfirm', { name: L.resetName || v('name').trim(), code: v('code'), password: v('a') }).then((res) => {
            if (!res.ok) { root.querySelector('[data-err2]').textContent = why(res); return; }
            L.resetName = null;
            close();
            signedIn(res.token, res.id);
            say(T.t('ui_li_password_saved'), 'key');
          });
        }
      });
    });
  }

  const ACCENTS = ['#d7262e', '#2d6cdf', '#2f9e5b', '#8e44ad', '#e67e22', '#16a085', '#34495e', '#d6336c'];
  const accentOf = (acc) => (acc && /^#[0-9a-f]{6}$/i.test(acc.accent || '') ? acc.accent : '');
  const coverHtml = (acc, extra) => `<div class="li-prof__cover" ${accentOf(acc) ? `style="--li-acc:${accentOf(acc)}"` : ''}>${acc && acc.cover ? `<img src="${esc(acc.cover)}" alt="" data-cover>` : ''}${extra || ''}</div>`;

  const hexToHsv = (hex) => {
    const n = parseInt(hex.slice(1), 16), r = ((n >> 16) & 255) / 255, g = ((n >> 8) & 255) / 255, b = (n & 255) / 255;
    const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
    let h = 0;
    if (d) h = max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
    return { h: (Math.round(h * 60) + 360) % 360, s: max ? d / max : 0, v: max };
  };
  const hsvToHex = (c) => {
    const f = (k) => { const x = (k + c.h / 60) % 6; return c.v - c.v * c.s * Math.max(0, Math.min(x, 4 - x, 1)); };
    return '#' + [f(5), f(3), f(1)].map((x) => Math.round(x * 255).toString(16).padStart(2, '0')).join('');
  };

  function editSheet(acc) {
    const draft = { avatar: acc.avatar || null, cover: acc.cover || null, accent: accentOf(acc) || ACCENTS[0] };
    let hsv = hexToHsv(draft.accent);
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_li_edit_profile')}</b><button class="sh-link" data-save><b>${T.t('ui_li_save')}</b></button></div>
      <div class="sh-pad li-edit">
        <div class="li-editprev" data-prev></div>
        <div class="li-editrow"><button class="li-btn li-btn--grey li-btn--sm" data-photo>${T.t('ui_li_pick_avatar')}</button><button class="li-btn li-btn--ghost li-btn--sm" data-nophoto>${T.t('ui_li_remove')}</button>
          <span style="flex:1"></span><button class="li-btn li-btn--grey li-btn--sm" data-cover>${T.t('ui_li_pick_cover')}</button><button class="li-btn li-btn--ghost li-btn--sm" data-nocover>${T.t('ui_li_remove')}</button></div>
        <div class="li-color"><div class="li-color__sv" data-sv><i data-dot></i></div>
          <div class="li-color__side"><input class="li-color__hue" type="range" min="0" max="359" data-hue>
            <div class="li-editrow"><span class="li-color__chip" data-chip></span><input class="li-in li-color__hex" maxlength="7" autocomplete="off" spellcheck="false" data-hex><span class="li-sub">${T.t('ui_li_profile_color')}</span></div>
            <div class="li-swatches" data-swatches></div></div></div>
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_display_name')}" maxlength="40" value="${esc(acc.display)}" data-f="display">
        <textarea class="li-in li-in--wide li-in--area" placeholder="${T.t('ui_li_bio')}" maxlength="160" data-f="bio">${esc(acc.bio || '')}</textarea>
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_location')}" maxlength="60" value="${esc(acc.location || '')}" data-f="location">
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_hours')}" maxlength="60" value="${esc(acc.hours || '')}" data-f="hours">
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_contact')}" maxlength="60" value="${esc(acc.contact || '')}" data-f="contact">
        <p class="li-err" data-err></p>
        ${acc.own ? `<div class="li-rule"></div>
        <input class="li-in li-in--wide" type="password" placeholder="${T.t('ui_li_old_password')}" maxlength="64" autocomplete="off" data-f="old">
        <input class="li-in li-in--wide" type="password" placeholder="${T.t('ui_li_new_password')}" maxlength="64" autocomplete="off" data-f="new">
        <p class="li-err" data-err2></p><button class="li-btn li-btn--grey li-btn--block" data-pass>${T.t('ui_li_change_password')}</button>` : ''}</div>`,
    (root, close) => {
      const v = (f) => root.querySelector(`[data-f="${f}"]`).value;
      const draw = () => {
        const shown = { display: v('display') || acc.display, avatar: draft.avatar, cover: draft.cover, accent: draft.accent };
        root.querySelector('[data-prev]').innerHTML = `<div class="li-prof li-prof--mini">${coverHtml(shown)}${av(shown, 56)}<div class="li-prof__name">${esc(shown.display)}${acc.verified ? BADGE() : ''}</div></div>`;
        root.querySelector('[data-swatches]').innerHTML = ACCENTS.map((c) => `<button class="${c === draft.accent ? 'is-on' : ''}" style="background:${c}" data-accent="${c}"></button>`).join('');
        root.querySelector('[data-nophoto]').hidden = !draft.avatar;
        root.querySelector('[data-nocover]').hidden = !draft.cover;
        const sv = root.querySelector('[data-sv]'), dot = root.querySelector('[data-dot]'), hex = root.querySelector('[data-hex]');
        sv.style.backgroundColor = `hsl(${hsv.h},100%,50%)`;
        dot.style.left = `${hsv.s * 100}%`;
        dot.style.top = `${(1 - hsv.v) * 100}%`;
        dot.style.background = draft.accent;
        root.querySelector('[data-hue]').value = String(hsv.h);
        root.querySelector('[data-chip]').style.background = draft.accent;
        if (document.activeElement !== hex) hex.value = draft.accent.toUpperCase();
      };
      const pick = (hex) => { draft.accent = hex.toLowerCase(); hsv = hexToHsv(draft.accent); draw(); };
      const drag = (e) => {
        const box = root.querySelector('[data-sv]').getBoundingClientRect();
        hsv.s = Math.max(0, Math.min(1, (e.clientX - box.left) / box.width));
        hsv.v = Math.max(0, Math.min(1, 1 - (e.clientY - box.top) / box.height));
        draft.accent = hsvToHex(hsv);
        draw();
      };
      const stop = () => { document.removeEventListener('mousemove', drag); document.removeEventListener('mouseup', stop); };
      root.querySelector('[data-sv]').addEventListener('mousedown', (e) => { e.preventDefault(); drag(e); document.addEventListener('mousemove', drag); document.addEventListener('mouseup', stop); });
      draw();
      root.addEventListener('input', (e) => {
        if (e.target.matches('[data-f="display"]')) draw();
        else if (e.target.matches('[data-hue]')) { hsv.h = Number(e.target.value) || 0; if (hsv.s < 0.05) hsv.s = 0.7; if (hsv.v < 0.15) hsv.v = 0.8; draft.accent = hsvToHex(hsv); draw(); }
        else if (e.target.matches('[data-hex]')) { const value = e.target.value.trim().replace(/^#?/, '#'); if (/^#[0-9a-f]{6}$/i.test(value)) pick(value); }
      });
      root.addEventListener('click', (e) => {
        const sw = e.target.closest('[data-accent]');
        if (sw) { pick(sw.dataset.accent); return; }
        if (e.target.closest('[data-photo]')) { T.photoPicker((link) => { draft.avatar = link; draw(); }); return; }
        if (e.target.closest('[data-nophoto]')) { draft.avatar = null; draw(); return; }
        if (e.target.closest('[data-cover]')) { T.photoPicker((link) => { draft.cover = link; draw(); }); return; }
        if (e.target.closest('[data-nocover]')) { draft.cover = null; draw(); return; }
        if (e.target.closest('[data-save]')) {
          rpc('update', { account: acc.id, display: v('display'), bio: v('bio'), avatar: draft.avatar, cover: draft.cover, accent: draft.accent, location: v('location'), hours: v('hours'), contact: v('contact') }).then((res) => {
            if (!res.ok) { root.querySelector('[data-err]').textContent = why(res); return; }
            close();
            L.data = null;
            loadState();
          });
          return;
        }
        if (e.target.closest('[data-pass]')) {
          rpc('password', { account: acc.id, old: v('old'), new: v('new') }).then((res) => {
            if (!res.ok) { root.querySelector('[data-err2]').textContent = why(res); return; }
            L.tokens = L.tokens.filter((t) => t !== acc.token).concat(res.token);
            storeTokens();
            close();
            loadState();
            say(T.t('ui_li_password_changed'), 'key');
          });
        }
      });
    });
  }

  function emailSheet(acc) {
    if (!acc.own) { say(T.t('ui_li_email_dormant')); return; }
    const mailBtn = (label) => (T.appById('mail') ? `<button class="li-btn li-btn--grey li-btn--block" data-mailapp>${label}</button>` : '');
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_li_close')}</button><b>${T.t('ui_li_confirm_email')}</b><span></span></div>
      <div class="sh-pad" data-step="1" ${acc.pendingEmail ? 'hidden' : ''}>
        <p class="sh-text">${T.t('ui_li_email_intro', { name: esc(acc.name) })}</p>
        <input class="li-in li-in--wide" placeholder="${T.t('ui_li_email')}" maxlength="100" autocomplete="off" value="${esc(L.gate.email)}" data-f="email">
        <p class="li-err" data-err></p><button class="li-btn li-btn--red li-btn--block" data-next>${T.t('ui_li_request_code')}</button>
        ${mailBtn(T.t('ui_li_no_mailbox'))}
      </div>
      <div class="sh-pad" data-step="2" ${acc.pendingEmail ? '' : 'hidden'}>
        <p class="sh-text">${T.t('ui_li_email_sent', { email: `<b data-mail>${esc(acc.pendingEmail || '')}</b>` })}</p>
        <input class="li-in li-in--wide li-in--code" placeholder="000000" maxlength="6" inputmode="numeric" autocomplete="off" data-f="code">
        <p class="li-err" data-err2></p><button class="li-btn li-btn--red li-btn--block" data-done>${T.t('ui_li_confirm_email')}</button>
        ${mailBtn(T.t('ui_li_open_mail'))}
        <button class="sh-link" style="align-self:center" data-restart>${T.t('ui_li_other_address')}</button>
      </div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]'), err2 = root.querySelector('[data-err2]'), v = (f) => root.querySelector(`[data-f="${f}"]`).value;
      const step = (n) => { root.querySelector('[data-step="1"]').hidden = n !== 1; root.querySelector('[data-step="2"]').hidden = n !== 2; };
      root.addEventListener('input', (e) => { if (e.target.matches('[data-f="email"]')) L.gate.email = e.target.value; });
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-mailapp]')) { close(); T.go('mail'); return; }
        if (e.target.closest('[data-next]')) {
          const email = v('email').trim();
          if (!email) { err.textContent = T.t('ui_li_enter_email'); return; }
          err.textContent = '';
          rpc('emailStart', { account: acc.id, email }).then((res) => {
            if (!res.ok) { err.textContent = why(res); return; }
            acc.pendingEmail = res.email;
            root.querySelector('[data-mail]').textContent = res.email;
            err2.textContent = '';
            step(2);
            root.querySelector('[data-f="code"]').focus();
            rerender();
          });
          return;
        }
        if (e.target.closest('[data-restart]')) { rpc('emailCancel', { account: acc.id }); acc.pendingEmail = null; err.textContent = ''; step(1); rerender(); return; }
        if (e.target.closest('[data-done]')) {
          rpc('emailConfirm', { account: acc.id, code: v('code') }).then((res) => {
            if (!res.ok) {
              if (res.reason === 'expired') { acc.pendingEmail = null; err.textContent = T.t('ui_li_code_expired'); step(1); rerender(); return; }
              err2.textContent = why(res);
              return;
            }
            L.gate = { email: '', code: '' };
            acc.needsEmail = false;
            acc.pendingEmail = null;
            close();
            rerender();
            say(T.t('ui_li_email_confirmed'));
          });
        }
      });
    });
  }

  function sharesSheet(acc) {
    const owner = !!acc.creator;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_li_done')}</button><b>${T.t('ui_li_manage_access')}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${T.t('ui_li_shares_intro', { name: esc(acc.name) })} ${owner ? T.t('ui_li_shares_owner') : T.t('ui_li_shares_not_owner')}</p>
      <div data-list><div class="li-sub">${T.t('ui_li_loading')}</div></div>
      <div class="sh-add"><input class="li-in" style="flex:1" placeholder="${T.t('ui_li_username')}" maxlength="21" autocomplete="off" data-f="name"><button class="li-btn li-btn--red" data-add>${T.t('ui_li_grant_access')}</button></div>
      ${owner ? `<label class="li-check"><input type="checkbox" data-f="admin"><span>${T.t('ui_li_add_as_coadmin')}</span></label>` : ''}
      <p class="li-err" data-err></p></div>`,
    (root) => {
      const list = root.querySelector('[data-list]'), err = root.querySelector('[data-err]');
      const load = () => rpc('shares', { account: acc.id }).then((res) => {
        const rows = res.ok ? res.data : [];
        list.innerHTML = rows.length ? rows.map((r) => {
          const admin = r.role === 'admin';
          const acts = owner ? `<button class="sh-link" data-role="${Number(r.id)}" data-admin="${admin ? '0' : '1'}">${admin ? T.t('ui_li_share_post_only') : T.t('ui_li_share_make_admin')}</button><button class="sh-link sh-link--red" data-drop="${Number(r.id)}">${T.t('ui_li_revoke')}</button>`
            : admin ? '' : `<button class="sh-link sh-link--red" data-drop="${Number(r.id)}">${T.t('ui_li_revoke')}</button>`;
          return `<div class="sh-li">${av(r, 32)}<div style="flex:1;min-width:0"><b>${esc(r.display)}</b> <span class="li-sub">@${esc(r.name)}${admin ? ` · ${T.t('ui_li_coadmin')}` : ''}</span></div>${acts}</div>`;
        }).join('') : `<div class="li-sub">${res.ok ? T.t('ui_li_no_shares') : esc(why(res))}</div>`;
      });
      load();
      root.addEventListener('click', (e) => {
        const drop = e.target.closest('[data-drop]');
        if (drop) { rpc('unshare', { account: acc.id, grantee: Number(drop.dataset.drop) }).then((res) => { err.textContent = res.ok ? '' : why(res); load(); }); return; }
        const role = e.target.closest('[data-role]');
        if (role) { rpc('shareRole', { account: acc.id, grantee: Number(role.dataset.role), admin: role.dataset.admin === '1' }).then((res) => { err.textContent = res.ok ? '' : why(res); load(); }); return; }
        if (e.target.closest('[data-add]')) {
          const input = root.querySelector('[data-f="name"]'), admin = root.querySelector('[data-f="admin"]');
          err.textContent = '';
          rpc('share', { account: acc.id, name: input.value.trim(), admin: !!(admin && admin.checked) }).then((res) => {
            if (!res.ok) { err.textContent = why(res); return; }
            input.value = '';
            if (admin) admin.checked = false;
            load();
          });
        }
      });
    });
  }

  function reportSheet(kind, id) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_common_cancel')}</button><b>${T.t('ui_li_report')}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${kind === 'comment' ? T.t('ui_li_report_text_comment') : T.t('ui_li_report_text_post')}</p>
      <textarea class="li-in li-in--wide li-in--area" maxlength="200" placeholder="${T.t('ui_li_report_reason')}" data-f="reason"></textarea>
      <button class="li-btn li-btn--red li-btn--block" data-ok>${T.t('ui_li_report')}</button></div>`,
    (root, close) => {
      root.querySelector('[data-ok]').addEventListener('click', () => {
        rpc('report', { as: me().id, kind, id, reason: root.querySelector('[data-f="reason"]').value }).then((res) => {
          close();
          say(res.ok ? T.t('ui_li_report_sent') : why(res));
        });
      });
    });
  }

  const reactSummary = (p) => {
    const r = p.reacts && !Array.isArray(p.reacts) ? p.reacts : {};
    const kinds = Object.keys(r).filter((k) => REACT[k] && r[k] > 0).sort((a, b) => r[b] - r[a]);
    const total = kinds.reduce((n, k) => n + Number(r[k]), 0);
    return `<span class="li-reacts ${total ? 'is-link' : ''}" ${total ? 'data-act="who"' : ''} title="${total ? T.t('ui_li_who_reacted') : ''}">${kinds.slice(0, 3).map((k) => `<i>${REACT[k][0]}</i>`).join('')}${total ? `<b>${total}</b>` : ''}</span>`;
  };
  const NOTE = {
    react: (n) => T.t('ui_li_note_react', { emoji: (REACT[n.detail] || [''])[0] }),
    comment: () => T.t('ui_li_note_comment'),
    creact: (n) => T.t('ui_li_note_creact', { emoji: (REACT[n.detail] || [''])[0] }),
    follow: () => T.t('ui_li_note_follow'),
  };
  const bellHtml = () => {
    const multi = L.state.accounts.length > 1;
    const rows = !L.notices ? `<div class="li-bell__none">${T.t('ui_li_loading')}</div>`
      : L.notices.map((n, i) => `<button class="li-note ${n.fresh ? 'is-new' : ''}" data-notice="${i}">${av(n.from, 38)}<span class="li-note__t"><span><b>${esc(n.from.display)}</b> ${esc(NOTE[n.type] ? NOTE[n.type](n) : '')}</span>${n.snippet ? `<small>${esc(plain(n.snippet))}</small>` : ''}<small>${multi && n.to ? `@${esc(n.to)} · ` : ''}${esc(ago(n.ts))}</small></span></button>`).join('')
        || `<div class="li-bell__none">${T.t('ui_li_notices_empty')}</div>`;
    return `<div class="li-bell"><div class="li-bell__h">${T.t('ui_li_notices')}</div>${rows}</div>`;
  };

  T.liPost = (id) => { nav({ q: '', tag: '', profile: null, single: id }); loadComments(id); };
  const goTag = (tag) => nav({ single: null, tag: String(tag || '').replace(/^#/, ''), profile: null, q: '' });

  const cmtReact = (c) => `<span class="li-cre"><span class="li-picker">${Object.keys(REACT).map((k) => `<button title="${rl(k)}" data-creact="${k}">${REACT[k][0]}</button>`).join('')}</span><a class="${c.myReact ? 'is-on li-react--' + esc(c.myReact) : ''}" data-creact="${c.myReact ? esc(c.myReact) : 'like'}">${c.myReact && REACT[c.myReact] ? `${REACT[c.myReact][0]} ${rl(c.myReact)}` : T.t('ui_li_react')}</a></span>`;
  const cmtSummary = (c) => {
    const r = c.reacts && !Array.isArray(c.reacts) ? c.reacts : {};
    const kinds = Object.keys(r).filter((k) => REACT[k] && r[k] > 0).sort((a, b) => r[b] - r[a]);
    const total = kinds.reduce((n, k) => n + Number(r[k]), 0);
    return total ? `<span class="li-cbadge" data-act="cwho" title="${T.t('ui_li_who_reacted')}">${kinds.slice(0, 3).map((k) => REACT[k][0]).join('')} ${total}</span>` : '';
  };

  function followsSheet(name, kind) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_li_close')}</button><b>${kind === 'following' ? T.t('ui_li_following') : T.t('ui_li_followers')}</b><span></span></div>
      <div class="li-wholist" data-list><div class="li-sub" style="padding:16px">${T.t('ui_li_loading')}</div></div>`,
    (root, close) => {
      const box = root.querySelector('[data-list]');
      rpc('follows', { name, kind }).then((res) => {
        if (!res.ok) { box.innerHTML = `<div class="li-sub" style="padding:16px">${esc(why(res))}</div>`; return; }
        box.innerHTML = res.data.map((x) => `<div class="li-whorow" data-profile="${esc(x.name)}">${av(x, 36)}<div style="flex:1;min-width:0"><b>${esc(x.display)}</b>${x.verified ? BADGE() : ''}<div class="li-sub">@${esc(x.name)}</div></div></div>`).join('') || `<div class="li-sub" style="padding:16px">${kind === 'following' ? T.t('ui_li_follows_none') : T.t('ui_li_followers_none')}</div>`;
      });
      root.addEventListener('click', (e) => {
        const row = e.target.closest('[data-profile]');
        if (row) { close(); nav({ single: null, profile: row.dataset.profile, q: '', tag: '' }); }
      });
    });
  }

  function whoSheet(target) {
    let filter = 'all', list = null;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${T.t('ui_li_close')}</button><b>${T.t('ui_li_reactions')}</b><span></span></div>
      <div class="li-whotabs" data-tabs></div><div class="li-wholist" data-list><div class="li-sub" style="padding:16px">${T.t('ui_li_loading')}</div></div>`,
    (root, close) => {
      const tabs = root.querySelector('[data-tabs]'), box = root.querySelector('[data-list]');
      const draw = () => {
        const kinds = Object.keys(REACT).filter((k) => list.some((x) => x.kind === k));
        tabs.innerHTML = `<button class="${filter === 'all' ? 'is-on' : ''}" data-kind="all">${T.t('ui_li_who_all', { n: list.length })}</button>` + kinds.map((k) => `<button class="${filter === k ? 'is-on' : ''}" data-kind="${k}" title="${rl(k)}">${REACT[k][0]} ${list.filter((x) => x.kind === k).length}</button>`).join('');
        const shown = list.filter((x) => filter === 'all' || x.kind === filter);
        box.innerHTML = shown.map((x) => `<div class="li-whorow" data-profile="${esc(x.account.name)}">${av(x.account, 36)}<div style="flex:1;min-width:0"><b>${esc(x.account.display)}</b>${x.account.verified ? BADGE() : ''}<div class="li-sub">@${esc(x.account.name)}</div></div><span class="li-emo" title="${rl(x.kind)}">${REACT[x.kind][0]}</span></div>`).join('') || `<div class="li-sub" style="padding:16px">${T.t('ui_li_reactions_none')}</div>`;
      };
      rpc('reactions', target).then((res) => { if (!res.ok) { box.innerHTML = `<div class="li-sub" style="padding:16px">${esc(why(res))}</div>`; return; } list = res.data; draw(); });
      root.addEventListener('click', (e) => {
        const tab = e.target.closest('[data-kind]');
        if (tab && list) { filter = tab.dataset.kind; draw(); return; }
        const row = e.target.closest('[data-profile]');
        if (row) { close(); nav({ single: null, profile: row.dataset.profile, q: '', tag: '' }); }
      });
    });
  }

  const profHtml = (prof, mine) => {
    const own = !!(mine && (mine.own || mine.admin) && mine.id === prof.id);
    const info = [['pin', prof.location], ['clock', prof.hours], ['chat', prof.contact]].filter((x) => x[1]);
    const since = prof.since ? T.date(prof.since * 1000, { month: 'long', year: 'numeric' }) : '';
    return `<div class="li-card li-prof li-prof--wide">${coverHtml(prof, own ? `<button class="li-covbtn" data-act="edit">${ic('edit')}${T.t('ui_li_edit_profile')}</button>` : '')}
      ${av(prof, 92)}<div class="li-prof__name">${esc(prof.display)}${prof.verified ? BADGE() : ''}</div>
      <div class="li-sub">@${esc(prof.name)}${since ? ` · ${T.t('ui_li_member_since', { date: esc(since) })}` : ''}</div>
      ${mine && mine.id === prof.id ? '' : `<button class="li-btn ${prof.following ? 'li-btn--grey' : 'li-btn--red'} li-followbtn" data-act="follow">${prof.following ? `${ic('check')}${T.t('ui_li_followed')}` : `${ic('plus')}${T.t('ui_li_follow')}`}</button>`}
      ${prof.bio ? `<p class="li-prof__bio">${esc(prof.bio)}</p>` : ''}
      ${info.length ? `<div class="li-prof__info">${info.map((x) => `<span>${ic(x[0])}${esc(x[1])}</span>`).join('')}</div>` : ''}
      <div class="li-prof__stats"><div><b>${Number(prof.posts) || 0}</b><span>${T.t('ui_li_posts')}</span></div><div class="is-link" data-act="followers"><b>${Number(prof.followers) || 0}</b><span>${T.t('ui_li_followers')}</span></div><div class="is-link" data-act="following"><b>${Number(prof.followingCount) || 0}</b><span>${T.t('ui_li_following')}</span></div><div><b>${Number(prof.likes) || 0}</b><span>${T.t('ui_li_reactions')}</span></div></div>
    </div>`;
  };

  function postHtml(p, mine) {
    const list = L.open[p.id];
    return `<article class="li-card li-post${p.sponsored ? ' is-sponsored' : ''}" data-post="${Number(p.id)}">
      ${p.pinned && L.profile ? `<div class="li-pinned">${ic('tack')}${T.t('ui_li_pinned')}</div>` : ''}
      <div class="li-post__head">${av(p.account, 42)}<div class="li-post__who"><div class="li-post__name">${who(p.account)}${p.ad ? `<span class="li-adchip" title="${T.t('ui_li_paid_ad')}">AD</span>` : ''}</div><div class="li-sub">@${esc(p.account.name)} · ${p.sponsored ? `<span class="li-sponsor" data-filter="ads">${T.t('ui_li_sponsored')}</span>` : ago(p.ts)}</div></div>
        ${p.mine ? `<button class="li-iconbtn ${p.pinned ? 'is-on' : ''}" title="${p.pinned ? T.t('ui_li_unpin') : T.t('ui_li_pin')}" data-act="pin">${ic('tack')}</button><button class="li-iconbtn" title="${T.t('ui_li_delete')}" data-act="delpost">${ic('trash')}</button>` : `${T.isMod(APP) ? `<button class="li-iconbtn li-iconbtn--mod" title="${T.t('ui_li_delete_mod')}" data-act="delpost">${ic('trash')}</button>` : ''}<button class="li-iconbtn" title="${T.t('ui_li_report')}" data-act="report">${ic('flag')}</button>`}</div>
      ${p.text ? `<p class="li-post__text">${rich(p.text)}</p>` : ''}
      ${p.image ? `<div class="li-post__pic"><img src="${esc(p.image)}" alt="" data-pic></div>` : ''}
      <div class="li-post__bar">${reactSummary(p)}<span class="li-sub">${Number(p.comments) === 1 ? T.t('ui_li_comments_one') : T.t('ui_li_comments_other', { n: Number(p.comments) || 0 })}</span></div>
      <div class="li-post__acts"><div class="li-react"><div class="li-picker">${Object.keys(REACT).map((k) => `<button title="${rl(k)}" data-react="${k}">${REACT[k][0]}</button>`).join('')}</div>
        <button class="${p.myReact ? 'is-on li-react--' + esc(p.myReact) : ''}" data-react="${p.myReact ? esc(p.myReact) : 'like'}">${p.myReact && REACT[p.myReact] ? `<span class="li-emo">${REACT[p.myReact][0]}</span>${rl(p.myReact)}` : `${ic('heart')}${T.t('ui_li_react')}`}</button></div>
        <button data-act="toggle">${ic('chat')}${T.t('ui_li_comment')}</button></div>
      ${list ? `<div class="li-comments">${list.map((c) => `<div class="li-cmt" data-cmt="${Number(c.id)}">${av(c.account, 30)}<div class="li-cmt__body"><b>${who(c.account)}</b> ${rich(c.text)}<div class="li-cmt__meta">${ago(c.ts)} · ${cmtReact(c)}${c.mine ? ` · <a data-act="delcmt">${T.t('ui_li_delete')}</a>` : `${T.isMod(APP) ? ` · <a data-act="delcmt">${T.t('ui_li_delete_mod_short')}</a>` : ''} · <a data-act="repcmt">${T.t('ui_li_report')}</a>`}${cmtSummary(c)}</div></div></div>`).join('')}
        ${mine ? `<div class="li-cmtwrite" data-write><div class="li-cmt">${av(mine, 30)}<input class="li-in li-in--round" maxlength="300" placeholder="${T.t('ui_li_comment_placeholder')}" data-cmtin><button type="button" class="li-tool" data-emoji title="${T.t('ui_li_emojis')}">😊</button></div>${emojiBox()}</div>` : `<div class="li-cmt li-cmt--guest">${T.t('ui_li_cmt_guest', { link: `<a data-act="login">${T.t('ui_li_cmt_guest_link')}</a>` })}</div>`}</div>` : ''}
    </article>`;
  }

  T.views[APP] = () => {
    sync();
    if (!L.state) {
      if (!L.loading && !L.failed) loadState();
      if (!L.state) return T.h('<div class="lifi lifi--wait"></div>').appendChild(L.failed ? T.state(T.t('ui_li_load_failed'), () => { L.failed = false; loadState(); T.render(); }) : T.state(T.t('ui_li_app_loading'))).parentNode;
    }

    const mine = me();
    const data = L.data;
    const prof = L.profile && data && data.profile ? data.profile : null;
    const posts = data ? data.posts : null;
    const first = mine ? esc(mine.display.split(' ')[0]) : '';
    const blocked = () => {
      if (!mine) { loginSheet(); return true; }
      if (mine.needsEmail) { emailSheet(mine); return true; }
      return false;
    };

    const side = mine ? `
          <div class="li-card li-prof">${coverHtml(mine)}${av(mine, 64)}<div class="li-prof__name">${esc(mine.display)}${mine.verified ? BADGE() : ''}</div><div class="li-sub">@${esc(mine.name)}</div>
            <div class="li-prof__stats"><div><b>${Number(mine.posts) || 0}</b><span>${T.t('ui_li_posts')}</span></div><div><b>${Number(mine.followers) || 0}</b><span>${T.t('ui_li_followers')}</span></div></div></div>
          <div class="li-card li-menu">
            <a class="${!L.profile ? 'is-on' : ''}" data-act="home">${ic('home')}${T.t('ui_li_news')}</a>
            <a class="${L.profile === mine.name ? 'is-on' : ''}" data-profile="${esc(mine.name)}">${ic('person')}${T.t('ui_li_my_profile')}</a>
          </div>
          <div class="li-card li-menu"><div class="li-menu__head">${T.t('ui_li_your_accounts')}</div>
            ${L.state.accounts.map((a) => `<a data-acct="${Number(a.id)}" class="${a.id === mine.id ? 'is-on' : ''}" title="${a.own ? '' : T.t('ui_li_shared_via', { name: esc(a.via || '') }) + (a.admin ? ` · ${T.t('ui_li_coadmin')}` : '')}">${av(a, 26)}<span class="li-trunc">${esc(a.display)}</span>${a.verified ? BADGE() : ''}${a.own ? '' : ic('people')}</a>`).join('')}
            <a data-act="addacc">${ic('plus')}${T.t('ui_li_add_account')}</a>
            ${(L.state.birdy || []).map((b) => `<a data-adopt="${esc(b.name)}" title="${T.t('ui_li_birdy_moved_short')}">${ic('plus')}<span class="li-trunc">${T.t('ui_li_birdy_fetch', { name: esc(b.name) })}</span></a>`).join('')}
            <a data-act="signup" class="${L.reg ? 'is-on' : ''}">${ic('edit')}${L.reg ? T.t('ui_li_enter_code') : T.t('ui_li_create_account')} <span class="li-sub" style="margin-left:auto">${L.reg ? '@' + esc(L.reg.name) : `${Number(L.state.created) || 0}/${Number(L.state.max) || 3}`}</span></a>
            ${mine.own || mine.admin ? `<a data-act="edit">${ic('gear')}${T.t('ui_li_edit_profile')}</a>` : ''}
            ${mine.creator || mine.admin ? `<a data-act="shares">${ic('people')}${T.t('ui_li_manage_access')}</a>` : ''}
            ${mine.own ? `<a data-act="logout">${ic('logout')}${T.t('ui_li_logout')}</a>` : ''}
          </div>` : `
          <div class="li-card li-guest"><div class="li-guest__title">${T.t('ui_li_guest_title')}</div>
            <p class="li-fine">${T.t('ui_li_guest_text')}</p>
            ${L.reg ? `<button class="li-open" data-act="signup"><b>${T.t('ui_li_reg_open', { name: esc(L.reg.name) })}</b><span>${T.t('ui_li_reg_open_sub', { email: esc(L.reg.email) })}</span></button>` : ''}
            ${L.resetName ? `<button class="li-open" data-act="reset"><b>${T.t('ui_li_reset_open', { name: esc(L.resetName) })}</b><span>${T.t('ui_li_reset_open_sub')}</span></button>` : ''}
            ${(L.state.birdy || []).map((b) => `<button class="li-open" data-adopt="${esc(b.name)}"><b>${T.t('ui_li_birdy_moved', { name: esc(b.name) })}</b><span>${T.t('ui_li_birdy_moved_sub')}</span></button>`).join('')}
            <button class="li-btn li-btn--red li-btn--block" data-act="login">${T.t('ui_li_login')}</button>
            <button class="li-btn li-btn--grey li-btn--block" data-act="signup">${L.reg ? T.t('ui_li_enter_code') : T.t('ui_li_create_account')}</button>
            <p class="li-fine">${T.t('ui_li_guest_fine')}</p>
          </div>
          <div class="li-card li-menu"><a class="${!L.profile ? 'is-on' : ''}" data-act="home">${ic('home')}${T.t('ui_li_news')}</a></div>`;

    const hud = L.state.hudAds;
    const hudSwitch = () => `<label class="li-switch"><input type="checkbox" data-hudads ${hud.on ? 'checked' : ''}><i></i>${T.t('ui_li_hudads_switch')}</label>`;
    const pref = hud ? `
          <div class="li-card li-menu li-pref"><div class="li-menu__head">${T.t('ui_li_settings')}</div>${hudSwitch()}
            <p class="li-fine">${T.t('ui_li_hudads_fine')}</p></div>` : '';
    const hint = hud && hud.hint && !prof ? `
          <div class="li-card li-hint">${ic('megaphone')}<div class="li-hint__body"><b>${T.t('ui_li_hint_title')}</b>
            <span>${T.t('ui_li_hint_text')}</span>
            <div class="li-hint__row">${hudSwitch()}</div></div>
            <button class="li-iconbtn" data-act="hint" title="${T.t('ui_li_hint_close')}">${ic('close')}</button></div>` : '';

    const compose = mine ? `
          <div class="li-card li-compose" data-write>
            <div class="li-compose__row">${av(mine, 40)}<textarea class="li-ta" maxlength="500" placeholder="${T.t('ui_li_compose_placeholder', { name: first })}" data-text>${esc(L.draft.text)}</textarea></div>
            ${L.draft.image ? `<div class="li-attach"><img src="${esc(L.draft.image)}" alt=""><button class="li-iconbtn" data-act="noimg" title="${T.t('ui_li_remove')}">${ic('close')}</button></div>` : ''}
            ${emojiBox()}
            <div class="li-compose__foot"><button type="button" class="li-tool" data-fmt="**" title="${T.t('ui_li_fmt_bold')}"><b>B</b></button><button type="button" class="li-tool" data-fmt="*" title="${T.t('ui_li_fmt_italic')}"><i>I</i></button><button type="button" class="li-tool" data-emoji title="${T.t('ui_li_emojis')}">😊</button><button class="li-btn li-btn--ghost" data-act="img" title="${T.t('ui_li_photo_gallery')}">${ic('image')}<span>${T.t('ui_li_photo_gallery')}</span></button>${mine.verified ? `<label class="li-adtoggle" title="${T.t('ui_li_ad_toggle_hint')}"><input type="checkbox" data-ad ${L.draft.ad ? 'checked' : ''}>${T.t('ui_li_ad_toggle')}</label>` : ''}<div style="flex:1"></div><button class="li-btn li-btn--red" data-act="post">${T.t('ui_li_post')}</button></div>
          </div>` : `
          <div class="li-card li-compose li-compose--guest" data-act="login"><span class="li-av li-av--guest">${ic('person')}</span><div class="li-ta li-ta--fake">${T.t('ui_li_compose_guest')}</div></div>`;

    const el = T.h(`<div class="lifi${xm.on() ? ' is-xmas' : ''}">
      <header class="li-top">
        <button class="li-logobtn" data-act="home">${LOGO}${xm.logo()}</button>${xm.header()}
        <label class="li-search">${ic('search')}<input placeholder="${T.t('ui_li_search')}" maxlength="40" value="${esc(L.q)}" data-q></label>
        <nav class="li-nav"><button class="li-navbtn ${!L.profile ? 'is-on' : ''}" title="${T.t('ui_li_home')}" data-act="home">${ic('home')}</button>
          ${mine ? `<button class="li-navbtn ${L.bell ? 'is-on' : ''}" title="${T.t('ui_li_notices')}" data-act="bell">${ic('bell')}${Number(L.state.notices) > 0 ? `<i class="li-dot">${Number(L.state.notices) > 9 ? '9+' : Number(L.state.notices)}</i>` : ''}</button>` : ''}
          ${mine ? `<button class="li-me" data-profile="${esc(mine.name)}">${av(mine, 30)}<span>${first}</span></button>` : `<button class="li-me li-me--guest" data-act="login">${ic('person')}<span>${T.t('ui_li_login')}</span></button>`}</nav>
      </header>
      ${L.bell && mine ? bellHtml() : ''}
      <div class="li-main">
        <aside class="li-col">${xm.card()}${side}${pref}
        </aside>
        <section class="li-col li-feed${L.busy ? ' is-busy' : ''}">
          ${mine && mine.needsEmail ? `<button class="li-open" data-act="email"><b>${mine.pendingEmail ? T.t('ui_li_enter_code') : T.t('ui_li_confirm_email_cta')}</b><span>${mine.pendingEmail ? T.t('ui_li_code_in_mailbox', { email: esc(mine.pendingEmail) }) : T.t('ui_li_birdy_needs_email', { name: esc(mine.name) })}</span></button>` : ''}
          ${hint}
          ${prof ? profHtml(prof, mine) : `${compose}
          <div class="li-pills">${L.single ? `<button class="is-on li-tagchip" data-act="unpost">${T.t('ui_li_single_post')} ✕</button>` : ''}<button class="${L.filter === 'all' ? 'is-on' : ''}" data-filter="all">${T.t('ui_li_filter_all')}</button>${mine ? `<button class="${L.filter === 'following' ? 'is-on' : ''}" data-filter="following">${T.t('ui_li_filter_following')}</button>` : ''}<button class="${L.filter === 'ads' ? 'is-on' : ''}" data-filter="ads">${T.t('ui_li_filter_ads')}</button><button class="${L.filter === 'verified' ? 'is-on' : ''}" data-filter="verified">${T.t('ui_li_filter_verified')}</button>${L.tag ? `<button class="is-on li-tagchip" data-act="untag">#${esc(L.tag)} ✕</button>` : ''}${L.q ? `<span class="li-sub" style="align-self:center">${T.t('ui_li_search_for', { q: esc(L.q) })}</span>` : ''}</div>`}
          ${data && data.people && data.people.length && !prof ? `<div class="li-card li-side"><div class="li-side__head">${T.t('ui_li_accounts')}</div>${data.people.map((f) => `<div class="li-firm" data-profile="${esc(f.name)}">${av(f, 34)}<div class="li-trunc" style="flex:1"><b>${esc(f.display)}</b>${f.verified ? BADGE() : ''} <span class="li-sub">@${esc(f.name)}</span></div></div>`).join('')}</div>` : ''}
          ${posts ? (posts.map((p) => postHtml(p, mine)).join('') || `<div class="li-card li-none">${L.q ? T.t('ui_li_empty_search') : prof ? T.t('ui_li_empty_profile') : L.filter === 'ads' ? T.t('ui_li_empty_ads') : L.filter === 'following' && !L.tag ? T.t('ui_li_empty_following') : T.t('ui_li_empty_all')}</div>`) : `<div class="li-card li-none">${T.t('ui_li_posts_loading')}</div>`}
          ${data && data.more ? `<button class="li-btn li-btn--grey li-btn--block" data-act="more">${T.t('ui_li_load_more')}</button>` : ''}
        </section>
        <aside class="li-col">
          <div class="li-card li-side"><div class="li-side__head">${T.t('ui_li_trends')}</div>
            ${(L.state.trends || []).map((t) => `<div class="li-trend" data-tag="${esc(t.tag)}"><b>#${esc(t.tag)}</b><span class="li-sub">${Number(t.n) === 1 ? T.t('ui_li_trend_posts_one') : T.t('ui_li_trend_posts_other', { n: Number(t.n) })}</span></div>`).join('') || `<div class="li-sub">${T.t('ui_li_trends_none')}</div>`}
          </div>
          <div class="li-card li-side"><div class="li-side__head">${T.t('ui_li_verified_firms')}</div>
            ${(L.state.firms || []).map((f) => `<div class="li-firm" data-profile="${esc(f.name)}">${av(f, 34)}<div class="li-trunc" style="flex:1"><b>${esc(f.display)}</b>${BADGE()}</div></div>`).join('') || `<div class="li-sub">${T.t('ui_li_verified_firms_none')}</div>`}
          </div>
          <p class="li-fine">${T.t('ui_li_footer')}</p>
        </aside>
      </div>
    </div>`);

    el.querySelectorAll('[data-av],[data-pic],[data-cover]').forEach((img) => img.addEventListener('error', () => { const box = img.parentNode; img.remove(); if (box.matches('.li-post__pic')) box.remove(); }));
    const text = el.querySelector('[data-text]');
    if (text) text.addEventListener('input', () => { L.draft.text = text.value; });
    el.addEventListener('change', (e) => {
      if (e.target.matches('[data-ad]')) L.draft.ad = e.target.checked;
      if (e.target.matches('[data-hudads]')) setHudAds(e.target.checked);
    });
    el.querySelector('[data-q]').addEventListener('keydown', (e) => {
      if (e.key !== 'Enter') return;
      const value = e.target.value.trim();
      xm.search(value);
      if (/^#[\p{L}\p{N}_]+$/u.test(value)) { goTag(value); return; }
      nav({ single: null, q: value, tag: '', profile: null });
    });
    el.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' || !e.target.matches('[data-cmtin]')) return;
      const post = Number(e.target.closest('[data-post]').dataset.post), value = e.target.value.trim();
      if (!value || blocked()) return;
      e.target.disabled = true;
      rpc('comment', { as: mine.id, post, text: value }).then((res) => {
        if (!res.ok) { e.target.disabled = false; say(why(res)); return; }
        loadComments(post);
      });
    });
    el.addEventListener('click', (e) => {
      if (writeTools(e, el)) return;
      if (L.bell && !e.target.closest('.li-bell, [data-act="bell"]')) {
        L.bell = false;
        const pop = el.querySelector('.li-bell'), btn = el.querySelector('[data-act="bell"]');
        if (pop) pop.remove();
        if (btn) btn.classList.remove('is-on');
      }
      const note = e.target.closest('[data-notice]');
      if (note) {
        const n = (L.notices || [])[Number(note.dataset.notice)];
        L.bell = false;
        if (!n) { T.render(); return; }
        nav(n.type === 'follow' || !n.post ? { q: '', tag: '', single: null, profile: n.from.name } : { q: '', tag: '', profile: null, single: Number(n.post) });
        if (L.single && n.type !== 'react') loadComments(L.single);
        return;
      }
      if (e.target.closest('[data-filter],[data-tag],[data-profile],[data-acct],[data-act="home"],[data-act="untag"],[data-act="unpost"]')) L.single = null;
      const f = e.target.closest('[data-filter]');
      if (f) { nav({ filter: f.dataset.filter }); return; }
      const ad = e.target.closest('[data-adopt]');
      if (ad) { adopt(ad.dataset.adopt); return; }
      const ac = e.target.closest('[data-acct]');
      if (ac) { L.me = Number(ac.dataset.acct); write('active', String(L.me)); T.render(); loadFeed(false); return; }
      const tg = e.target.closest('[data-tag]');
      if (tg) { goTag(tg.dataset.tag); return; }
      const cr = e.target.closest('[data-creact]');
      if (cr) {
        const pid = Number(cr.closest('[data-post]').dataset.post), cid = Number(cr.closest('[data-cmt]').dataset.cmt);
        const item = (L.open[pid] || []).find((x) => x.id === cid);
        if (!item || blocked()) return;
        const kind = cr.dataset.creact;
        rpc('reactComment', { as: mine.id, comment: cid, kind: kind === item.myReact ? null : kind }).then((res) => {
          if (!res.ok) { if (res.reason !== 'busy') say(why(res)); return; }
          const r = item.reacts && !Array.isArray(item.reacts) ? item.reacts : {};
          if (item.myReact && r[item.myReact]) r[item.myReact] -= 1;
          if (res.kind) r[res.kind] = (Number(r[res.kind]) || 0) + 1;
          item.reacts = r;
          item.myReact = res.kind || null;
          rerender();
        });
        return;
      }
      const rc = e.target.closest('[data-react]');
      if (rc) {
        const pid = Number(rc.closest('[data-post]').dataset.post), post = L.data && L.data.posts.find((x) => x.id === pid);
        if (!post || blocked()) return;
        const kind = rc.dataset.react;
        rpc('react', { as: mine.id, post: pid, kind: kind === post.myReact ? null : kind }).then((res) => {
          if (!res.ok) { if (res.reason !== 'busy') say(why(res)); return; }
          const r = post.reacts && !Array.isArray(post.reacts) ? post.reacts : {};
          if (post.myReact && r[post.myReact]) r[post.myReact] -= 1;
          if (res.kind) r[res.kind] = (Number(r[res.kind]) || 0) + 1;
          post.reacts = r;
          post.myReact = res.kind || null;
          rerender();
        });
        return;
      }
      const pr = e.target.closest('[data-profile]');
      if (pr) { nav({ profile: pr.dataset.profile, q: '', tag: '' }); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      if (xm.act(a.dataset.act, e)) return;
      const postEl = a.closest('[data-post]'), postId = postEl ? Number(postEl.dataset.post) : null;
      const cmtEl = a.closest('[data-cmt]'), cmtId = cmtEl ? Number(cmtEl.dataset.cmt) : null;
      switch (a.dataset.act) {
        case 'bell':
          L.bell = !L.bell;
          if (L.bell) {
            L.notices = null;
            rpc('notices').then((res) => {
              L.notices = res.ok ? res.data.items : [];
              if (res.ok && L.state) { L.state.notices = 0; rpc('noticesSeen'); }
              rerender();
            });
          }
          T.render();
          break;
        case 'hint': if (L.state.hudAds) L.state.hudAds.hint = false; rpc('hudHint'); T.render(); break;
        case 'unpost': nav(); break;
        case 'home': nav({ profile: null, q: '', tag: '' }); break;
        case 'untag': goTag(''); break;
        case 'who': whoSheet({ post: postId }); break;
        case 'cwho': whoSheet({ comment: cmtId }); break;
        case 'more': loadFeed(true); break;
        case 'img': if (!blocked()) T.photoPicker((link) => { L.draft.image = link; rerender(); }); break;
        case 'noimg': L.draft.image = null; T.render(); break;
        case 'post':
          if (blocked()) break;
          a.disabled = true;
          rpc('post', { as: mine.id, text: L.draft.text, image: L.draft.image, ad: !!(mine.verified && L.draft.ad) }).then((res) => {
            if (!res.ok) { a.disabled = false; say(why(res)); return; }
            L.draft = { text: '', image: null };
            mine.posts = (Number(mine.posts) || 0) + 1;
            loadFeed(false);
            rerender();
          });
          break;
        case 'toggle':
          if (L.open[postId]) { delete L.open[postId]; T.render(); } else loadComments(postId);
          break;
        case 'delpost': rpc('deletePost', { id: postId }).then((res) => { if (res.ok) { L.data.posts = L.data.posts.filter((p) => p.id !== postId); rerender(); } else say(why(res)); }); break;
        case 'delcmt': rpc('deleteComment', { id: cmtId }).then((res) => { if (res.ok) loadComments(postId); else say(why(res)); }); break;
        case 'report': if (!blocked()) reportSheet('post', postId); break;
        case 'repcmt': if (!blocked()) reportSheet('comment', cmtId); break;
        case 'addacc': case 'login': loginSheet(); break;
        case 'signup': signupSheet(); break;
        case 'reset': resetSheet(); break;
        case 'email': emailSheet(mine); break;
        case 'followers': case 'following': if (prof) followsSheet(prof.name, a.dataset.act); break;
        case 'follow':
          if (!prof || blocked()) break;
          a.disabled = true;
          rpc('follow', { as: mine.id, name: prof.name }).then((res) => {
            if (!res.ok) { a.disabled = false; if (res.reason !== 'busy') say(why(res)); return; }
            prof.following = res.following;
            prof.followers = res.followers;
            rerender();
          });
          break;
        case 'pin':
          if (blocked()) break;
          rpc('pin', { post: postId }).then((res) => {
            if (!res.ok) { say(why(res)); return; }
            const hit = L.data && L.data.posts.find((p) => p.id === postId);
            if (hit) L.data.posts.forEach((p) => { if (p.account.id === hit.account.id) p.pinned = p.id === postId && res.pinned; });
            say(res.pinned ? T.t('ui_li_pinned_toast') : T.t('ui_li_unpinned_toast'));
            if (L.profile) loadFeed(false); else rerender();
          });
          break;
        case 'edit': editSheet(mine); break;
        case 'shares': sharesSheet(mine); break;
        case 'logout': logout(mine); break;
        default: break;
      }
    });
    return el;
  };

  T.tick[APP] = () => {
    if (!L.state || L.loading || document.querySelector('#screen > .li-sheet')) return;
    const focus = document.activeElement;
    if (focus && focus.matches('.lifi input, .lifi textarea')) return;
    refresh();
    if (!Object.keys(L.open).length && !(L.data && L.data.posts.length > 20)) loadFeed(false);
  };
})(window);
