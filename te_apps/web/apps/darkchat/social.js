(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const COLORS = ['#d7262e', '#2d6cdf', '#2f9e5b', '#8e44ad', '#e67e22', '#16a085', '#34495e', '#c0392b'];
  const BASE = ['wrong', 'locked', 'busy', 'photo', 'empty', 'gone', 'session', 'nophone', 'taken', 'badname', 'short', 'error'];
  const tx = (k, v) => esc(T.t(k, v));

  T.social = (cfg) => {
    const p = cfg.prefix;
    const S = { app: cfg.app, token: null, me: null, owner: null, loading: false, failed: false, checked: false, accounts: null, menu: false, dm: { list: null, sel: null, thread: null, draft: '' } };
    const key = () => `te_apps:${st.me.key || 'x'}:${cfg.app}:token`;

    S.active = () => st.open && st.app === cfg.app;
    S.rerender = () => { if (S.active()) T.render(); };
    S.say = (text, icon) => T.toast(cfg.name, text, icon || cfg.icon || 'globe');
    S.why = (res) => {
      const reason = res && res.reason, own = typeof cfg.reasons === 'function' ? cfg.reasons() : cfg.reasons;
      return (own && own[reason]) || T.t('ui_social_reason_' + (BASE.includes(reason) ? reason : 'error'));
    };
    S.store = (token) => { S.token = token; try { if (token) global.localStorage.setItem(key(), token); else global.localStorage.removeItem(key()); } catch (e) { S.volatile = true; } };

    S.drop = () => { S.store(null); S.me = null; S.checked = true; S.dm = { list: null, sel: null, thread: null, draft: '' }; if (cfg.onReset) cfg.onReset(); S.rerender(); };
    S.rpc = (op, args) => T.rpc(cfg.app, op, Object.assign({ token: S.token }, args || {})).then((res) => {
      if (!res.ok && res.reason === 'session' && S.token) S.drop();
      return res;
    });

    S.sync = () => {
      if (S.owner === st.me.key) return;
      S.owner = st.me.key;
      S.me = null;
      S.loading = false;
      S.failed = false;
      S.checked = false;
      S.accounts = null;
      S.menu = false;
      S.dm = { list: null, sel: null, thread: null, draft: '' };
      try { S.token = global.localStorage.getItem(key()); } catch (e) { S.token = null; }
      if (cfg.onReset) cfg.onReset();
    };

    const resumed = (res) => {
      if (res.token !== S.token) S.store(res.token);
      S.me = res.me;
      S.failed = false;
      if (cfg.onLogin) cfg.onLogin();
    };

    S.ensure = () => {
      if (S.me || S.loading || S.failed || S.checked) return;
      S.loading = true;
      T.rpc(cfg.app, 'resume', { token: S.token }).then((res) => {
        S.loading = false;
        if (!res.ok) S.failed = true;
        else if (res.token) resumed(res);
        else { S.checked = true; if (S.token) S.store(null); }
        S.rerender();
      });
    };

    S.recheck = () => {
      if (S.me || S.loading || !S.checked) return;
      const focus = document.activeElement;
      if (focus && focus.matches('input, textarea')) return;
      T.rpc(cfg.app, 'resume', { token: S.token }).then((res) => {
        if (!res.ok || !res.token || S.me) return;
        resumed(res);
        S.rerender();
      });
    };

    S.bindLogin = (root) => {
      const err = root.querySelector('[data-err]'), disp = root.querySelector('[data-f="display"]'), signup = !!disp || root.hasAttribute('data-signup');
      let busy = false;
      const go = () => {
        const username = root.querySelector('[data-f="username"]').value.trim().replace(/^@/, ''), password = root.querySelector('[data-f="password"]').value;
        if (!username || !password) { err.textContent = T.t('ui_social_need_login'); return; }
        if (busy) return;
        busy = true;
        const args = disp ? { username, password, display: disp.value.trim() } : { username, password };
        T.rpc(cfg.app, signup ? 'register' : 'login', args).then((res) => {
          busy = false;
          if (!res.ok) { err.textContent = S.why(res); return; }
          S.checked = false;
          resumed(res);
          S.rerender();
        });
      };
      root.querySelector('[data-login]').addEventListener('click', go);
      root.querySelector('[data-f="password"]').addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); });
    };

    const clear = () => { S.accounts = null; S.menu = false; S.dm = { list: null, sel: null, thread: null, draft: '' }; if (cfg.onReset) cfg.onReset(); };

    S.logout = () => {
      const token = S.token;
      S.store(null);
      S.me = null;
      clear();
      S.checked = false;
      S.loading = true;
      S.rerender();
      T.rpc(cfg.app, 'logout', { token }).then(() => T.rpc(cfg.app, 'resume', { token: null })).then((res) => {
        S.loading = false;
        if (res && res.ok && res.token) resumed(res); else S.checked = true;
        S.rerender();
      });
    };

    S.loadAccounts = () => S.rpc('accounts').then((res) => { if (res.ok) { S.accounts = res.data; S.rerender(); } });
    S.switchTo = (username) => {
      if (!S.me || username === S.me.username) { S.menu = false; S.rerender(); return; }
      T.rpc(cfg.app, 'switch', { token: S.token, username }).then((res) => {
        if (!res.ok) { S.say(T.t('ui_social_switch_gone')); S.accounts = null; S.loadAccounts(); return; }
        clear();
        S.store(res.token);
        S.me = res.me;
        if (cfg.onLogin) cfg.onLogin();
        S.rerender();
      });
    };
    S.addAccount = () => {
      S.menu = false;
      S.rerender();
      T.modal(`<div class="sh-head"><button class="sh-link" data-close>${tx('ui_common_cancel')}</button><b>${tx('ui_social_add_account')}</b><span></span></div>
        <div class="sh-pad soc-add"><p class="soc-add__sub">${T.t('ui_social_add_account_sub', { app: esc(cfg.name) })}</p>
          <input class="sh-in sh-in--box" placeholder="${tx('ui_social_username')}" maxlength="21" autocomplete="off" data-f="username">
          <input class="sh-in sh-in--box" type="password" placeholder="${tx('ui_social_password')}" maxlength="100" autocomplete="off" data-f="password">
          <p class="bk-err" data-err></p><button class="soc-add__go" data-login>${tx('ui_social_login')}</button></div>`, (root, close) => {
        const err = root.querySelector('[data-err]');
        const go = () => {
          const username = root.querySelector('[data-f="username"]').value.trim().replace(/^@/, ''), password = root.querySelector('[data-f="password"]').value;
          if (!username || !password) { err.textContent = T.t('ui_social_need_login'); return; }
          T.rpc(cfg.app, 'login', { username, password }).then((res) => {
            if (!res.ok) { err.textContent = S.why(res); return; }
            close();
            clear();
            resumed(res);
            S.rerender();
          });
        };
        root.querySelector('[data-login]').addEventListener('click', go);
        root.querySelector('[data-f="password"]').addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); });
        root.querySelector('[data-f="username"]').focus();
      }, cfg.sheet || `${p}-sheet`);
    };

    // own profile: shown name, bio and picture (picture from the gallery or a link)
    S.editProfile = (done) => {
      if (!S.me) return;
      let avatar = S.me.avatar || '';
      T.modal(`<div class="sh-head"><button class="sh-link" data-close>${tx('ui_common_cancel')}</button><b>${tx('ui_social_edit_profile')}</b><button class="sh-link" data-ok><b>${tx('ui_social_save')}</b></button></div>
        <div class="sh-pad soc-edit"><div class="soc-edit__pic" data-pic></div>
          <div class="soc-edit__btns"><button class="sh-link" data-photo>${tx('ui_social_pick_photo')}</button><button class="sh-link" data-nophoto>${tx('ui_social_remove_photo')}</button></div>
          <input class="sh-in sh-in--box" placeholder="${tx('ui_social_name')}" maxlength="30" autocomplete="off" data-f="display" value="${esc(S.me.display || '')}">
          <textarea class="sh-in sh-in--box soc-edit__bio" placeholder="${tx('ui_social_about')}" maxlength="${cfg.bioMax || 500}" data-f="bio">${esc(S.me.bio || '')}</textarea>
          <p class="bk-err" data-err></p></div>`, (root, close) => {
        const pic = root.querySelector('[data-pic]'), err = root.querySelector('[data-err]');
        const draw = () => { pic.innerHTML = S.av(Object.assign({}, S.me, { avatar }), 84); S.guard(pic); };
        draw();
        let busy = false;
        root.addEventListener('click', (e) => {
          if (e.target.closest('[data-photo]')) { T.photoPicker((link) => { avatar = link; draw(); }); return; }
          if (e.target.closest('[data-nophoto]')) { avatar = ''; draw(); return; }
          if (!e.target.closest('[data-ok]') || busy) return;
          const display = root.querySelector('[data-f="display"]').value.trim();
          if (!display) { err.textContent = T.t('ui_social_need_name'); return; }
          busy = true;
          S.rpc('edit', { display, bio: root.querySelector('[data-f="bio"]').value, avatar }).then((res) => {
            busy = false;
            if (!res.ok) { err.textContent = res.reason === 'noname' ? T.t('ui_social_need_name') : S.why(res); return; }
            if (res.me) S.me = res.me;
            close();
            if (done) done(res.me);
            S.rerender();
          });
        });
      }, cfg.sheet || `${p}-sheet`);
    };

    S.accountHtml = () => {
      const list = S.accounts || [Object.assign({ current: true }, S.me)];
      return `<div class="soc-fill"></div><button class="soc-acc ${S.menu ? 'is-open' : ''}" data-acc="toggle">${S.av(S.me, 30)}<span class="soc-acc__t"><b>${esc(S.me.display || S.me.username)}</b><small>@${esc(S.me.username)}</small></span>${ic('up')}</button>
        ${S.menu ? `<div class="soc-pop"><div class="soc-pop__h">${tx('ui_social_accounts')}</div>
          ${list.map((x) => `<button class="soc-pop__row" data-acc="switch" data-name="${esc(x.username)}">${S.av(x, 34)}<span class="soc-acc__t"><b>${esc(x.display || x.username)}</b><small>@${esc(x.username)}</small></span>${x.current ? ic('check') : ''}</button>`).join('')}
          <div class="soc-pop__line"></div>
          <button class="soc-pop__row" data-acc="add"><span class="soc-pop__ico">${ic('plus')}</span><span class="soc-acc__t"><b>${tx('ui_social_add_account')}</b></span></button>
          <button class="soc-pop__row soc-pop__row--red" data-acc="logout"><span class="soc-pop__ico">${ic('logout')}</span><span class="soc-acc__t"><b>${tx('ui_social_logout_user', { user: S.me.username })}</b></span></button></div>` : ''}`;
    };
    S.accountClick = (e) => {
      const a = e.target.closest('[data-acc]');
      if (!a) {
        if (S.menu && !e.target.closest('.soc-pop')) { S.menu = false; S.rerender(); }
        return false;
      }
      if (a.dataset.acc === 'toggle') { S.menu = !S.menu; if (S.menu) S.loadAccounts(); S.rerender(); }
      else if (a.dataset.acc === 'switch') S.switchTo(a.dataset.name);
      else if (a.dataset.acc === 'add') S.addAccount();
      else if (a.dataset.acc === 'logout') S.logout();
      return true;
    };

    S.av = (acc, size, cls) => {
      const s = size || 40, name = String((acc && (acc.display || acc.username)) || '?');
      if (acc && acc.avatar) return `<span class="${p}-av ${cls || ''}" style="width:${s}px;height:${s}px"><img src="${esc(acc.avatar)}" alt="" data-av></span>`;
      let n = 0;
      for (const c of name) n += c.charCodeAt(0);
      const init = name.split(/\s+/).filter(Boolean).map((x) => x[0]).join('').slice(0, 2).toUpperCase();
      return `<span class="${p}-av ${cls || ''}" style="width:${s}px;height:${s}px;background:${COLORS[n % COLORS.length]};font-size:${Math.round(s * 0.36)}px">${esc(init)}</span>`;
    };
    S.guard = (root) => root.querySelectorAll('img[data-av]').forEach((img) => img.addEventListener('error', () => { const box = img.parentNode; img.remove(); box.style.background = '#8a8f98'; }));
    S.ago = (ts) => {
      const d = Math.max(0, Math.floor(Date.now() / 1000) - (Number(ts) || 0));
      if (d < 60) return T.t('ui_social_ago_now');
      if (d < 3600) return T.t('ui_social_ago_min', { n: Math.floor(d / 60) });
      if (d < 86400) return T.t('ui_social_ago_hour', { n: Math.floor(d / 3600) });
      if (d < 604800) return T.t('ui_social_ago_day', { n: Math.floor(d / 86400) });
      return T.date(new Date(ts * 1000), { day: '2-digit', month: '2-digit', year: '2-digit' });
    };
    S.clock = (ts) => T.date(new Date((Number(ts) || 0) * 1000), { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });

    S.loadDms = () => S.rpc('dms').then((res) => { if (res.ok) { S.dm.list = res.data; S.rerender(); } });
    S.loadThread = (username) => {
      S.dm.sel = username;
      return S.rpc('thread', { username }).then((res) => {
        if (S.dm.sel !== username) return;
        if (res.ok) S.dm.thread = res.data; else { S.dm.sel = null; S.dm.thread = null; S.say(S.why(res)); }
        S.rerender();
      });
    };
    S.openDm = (username) => { S.dm.thread = null; S.dm.draft = ''; S.loadThread(username); if (!S.dm.list) S.loadDms(); };

    S.dmHtml = () => {
      const d = S.dm, th = d.thread && d.thread.partner.username === d.sel ? d.thread : null;
      S.dm.had = !!(document.activeElement && document.activeElement.matches('[data-dmin]'));
      if (!d.list) S.loadDms();
      return `<section class="${p}-dmlist"><div class="${p}-head"><b>${tx('ui_social_messages')}</b></div>
        ${d.list ? (d.list.map((c) => `<div class="${p}-dm ${c.username === d.sel ? 'is-on' : ''}" data-dm="${esc(c.username)}">${S.av(c, 40)}<div style="flex:1;min-width:0"><div class="${p}-dm__top"><b class="${p}-trunc">${esc(c.display || c.username)}</b><span class="${p}-sub">· ${S.ago(c.ts)}</span></div><div class="${p}-sub ${p}-trunc">${c.mine ? tx('ui_social_dm_mine', { text: c.last }) : esc(c.last)}</div></div></div>`).join('') || `<div class="${p}-none">${tx('ui_social_no_messages')}</div>`) : `<div class="${p}-none">${tx('ui_social_loading')}</div>`}
      </section>
      <section class="${p}-chat">${d.sel ? `<div class="${p}-head">${th ? S.av(th.partner, 30) : ''}<b data-user="${esc(d.sel)}" style="cursor:pointer">${esc(th ? th.partner.display || th.partner.username : d.sel)}</b></div>
        <div class="${p}-msgs" data-msgs>${th ? th.messages.map((m) => `<div class="${p}-msg ${m.mine ? p + '-msg--me' : ''}">${m.images.map((u) => `<img src="${esc(u)}" alt="" data-pic>`).join('')}${esc(m.text)}</div><div class="${p}-msgt ${m.mine ? p + '-msgt--me' : ''}">${S.clock(m.ts)}</div>`).join('') || `<div class="${p}-none">${tx('ui_social_first_message')}</div>` : `<div class="${p}-none">${tx('ui_social_loading')}</div>`}</div>
        <div class="${p}-input"><input maxlength="1000" placeholder="${tx('ui_social_new_message')}" value="${esc(d.draft)}" data-dmin><button class="${p}-ico" data-dmphoto title="${tx('ui_social_send_photo')}">${ic('image')}</button><button class="${p}-ico" data-dmsend title="${tx('ui_social_send')}">${ic('send')}</button></div>` : `<div class="${p}-none ${p}-none--big">${tx('ui_social_pick_chat')}</div>`}</section>`;
    };

    S.dmBind = (root) => {
      const msgs = root.querySelector('[data-msgs]');
      if (msgs) msgs.scrollTop = msgs.scrollHeight;
      root.querySelectorAll('img[data-pic]').forEach((img) => img.addEventListener('error', () => img.remove()));
      const input = root.querySelector('[data-dmin]');
      const send = (images) => {
        const text = input ? input.value.trim() : '';
        if (!text && !(images && images.length)) return;
        const to = S.dm.sel;
        S.rpc('send', { username: to, text: images ? '' : text, images: images || [] }).then((res) => {
          if (!res.ok) { S.say(S.why(res)); return; }
          if (!images) S.dm.draft = '';
          S.loadThread(to);
          S.loadDms();
        });
      };
      if (input) {
        input.addEventListener('input', () => { S.dm.draft = input.value; });
        input.addEventListener('keydown', (e) => { if (e.key === 'Enter') send(); });
        if (S.dm.had) requestAnimationFrame(() => { input.focus(); input.setSelectionRange(input.value.length, input.value.length); });
      }
      root.addEventListener('click', (e) => {
        const dm = e.target.closest('[data-dm]');
        if (dm) { S.openDm(dm.dataset.dm); T.render(); return; }
        if (e.target.closest('[data-dmsend]')) { send(); return; }
        if (e.target.closest('[data-dmphoto]')) T.photoPicker((link) => send([link]));
      });
    };

    S.dmTick = () => {
      S.loadDms();
      if (S.dm.sel) S.loadThread(S.dm.sel);
    };

    return S;
  };
})(window);
