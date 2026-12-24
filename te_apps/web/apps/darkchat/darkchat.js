(function (global) {
  const T = global.Tablet, esc = T.esc, ic = T.ic;
  const APP = 'darkchat';
  const REASONS = () => ({
    name: T.t('ui_darkchat_reason_name'),
    password: T.t('ui_darkchat_reason_password'),
    limit: T.t('ui_darkchat_reason_limit'),
  });
  const tx = (k, v) => esc(T.t(k, v));

  const D = {};
  const reset = () => Object.assign(D, { channels: null, sel: null, msgs: null, draft: '' });
  reset();

  const S = T.social({ app: APP, name: 'DarkChat', prefix: 'dc', icon: 'chat', reasons: REASONS, onReset: reset, onLogin: () => loadChannels() });

  function loadChannels() {
    S.rpc('channels').then((res) => {
      if (!res.ok) return;
      D.channels = res.data;
      if (D.sel && !res.data.some((c) => c.name === D.sel)) { D.sel = null; D.msgs = null; }
      S.rerender();
    });
  }
  function loadMessages(name) {
    D.sel = name;
    S.rpc('messages', { channel: name }).then((res) => {
      if (D.sel !== name) return;
      if (res.ok) D.msgs = res.data.messages; else { D.sel = null; D.msgs = null; S.say(S.why(res)); loadChannels(); }
      S.rerender();
    });
  }

  function joinSheet(preset) {
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${tx('ui_common_cancel')}</button><b>${tx('ui_darkchat_join_title')}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${tx('ui_darkchat_join_hint')}</p>
      <input class="sh-in sh-in--box" maxlength="50" placeholder="${tx('ui_darkchat_channel_name')}" autocomplete="off" value="${esc(preset || '')}" data-f="name">
      <input class="sh-in sh-in--box" type="password" maxlength="64" placeholder="${tx('ui_darkchat_password_optional')}" style="margin-top:10px" autocomplete="off" data-f="password">
      <p class="bk-err" data-err></p><button class="dc-btn dc-btn--wide" data-ok>${tx('ui_darkchat_join')}</button></div>`,
    (root, close) => {
      root.querySelector('[data-ok]').addEventListener('click', () => {
        S.rpc('join', { name: root.querySelector('[data-f="name"]').value, password: root.querySelector('[data-f="password"]').value }).then((res) => {
          if (!res.ok) { root.querySelector('[data-err]').textContent = S.why(res); return; }
          close();
          D.msgs = null;
          loadMessages(res.name);
          loadChannels();
          if (res.created) S.say(T.t('ui_darkchat_created', { name: res.name }));
        });
      });
    }, 'dc-sheet');
  }

  let signup = false;
  function loginView() {
    const el = T.h(`<div class="dc dc--login" ${signup ? 'data-signup' : ''}><div class="dc-login"><div class="dc-logo">${ic('chat')}<span>DarkChat</span></div>
      <p class="dc-sub">${tx(signup ? 'ui_darkchat_signup_hint' : 'ui_darkchat_login_hint')}</p>
      <input placeholder="${tx('ui_social_username')}" maxlength="20" autocomplete="off" data-f="username"><input type="password" placeholder="${tx('ui_social_password')}" maxlength="100" autocomplete="off" data-f="password">
      <p class="dc-err" data-err></p><button class="dc-btn dc-btn--wide" data-login>${tx(signup ? 'ui_darkchat_register' : 'ui_social_login')}</button>
      <p class="dc-sub dc-login__switch">${signup ? `${tx('ui_darkchat_have_account')} <a data-mode>${tx('ui_social_login')}</a>` : `${tx('ui_darkchat_no_account')} <a data-mode>${tx('ui_darkchat_register')}</a>`}</p></div></div>`);
    S.bindLogin(el);
    el.querySelector('[data-mode]').addEventListener('click', () => { signup = !signup; T.render(); });
    return el;
  }

  T.views[APP] = () => {
    S.sync();
    if (!S.me && S.checked) return loginView();
    if (!S.me) {
      S.ensure();
      return T.h('<div class="dc dc--login"></div>').appendChild(S.failed ? T.state(tx('ui_darkchat_load_failed'), () => { S.failed = false; S.ensure(); T.render(); }) : T.state(tx('ui_darkchat_loading'))).parentNode;
    }
    if (!D.channels) loadChannels();
    const cur = D.sel && D.channels ? D.channels.find((c) => c.name === D.sel) : null;
    const had = document.activeElement && document.activeElement.matches('.dc [data-in]');
    const el = T.h(`<div class="dc">
      <aside class="dc-side"><div class="dc-top"><div class="dc-logo">${ic('chat')}<span>DarkChat</span></div><button class="dc-ico" data-act="join" title="${tx('ui_darkchat_join_title')}">${ic('plus')}</button></div>
        <div class="dc-list">${D.channels ? (D.channels.map((c) => `<div class="dc-ch ${c.name === D.sel ? 'is-on' : ''}" data-ch="${esc(c.name)}"><span class="dc-hash">${c.locked ? ic('lock') : '#'}</span><div style="flex:1;min-width:0"><div class="dc-ch__top"><b class="dc-trunc">${esc(c.name)}</b><span class="dc-sub">${c.ts ? S.ago(c.ts) : ''}</span></div><div class="dc-sub dc-trunc">${c.last ? `${esc(c.sender || '')}: ${esc(c.last)}` : tx('ui_darkchat_no_messages')}</div></div></div>`).join('') || `<div class="dc-none">${tx('ui_darkchat_no_channels')}</div>`) : `<div class="dc-none">${tx('ui_darkchat_channels_loading')}</div>`}</div>
        <div class="dc-me"><span class="dc-hash">@</span><b class="dc-trunc" style="flex:1">${esc(S.me.username)}</b><button class="dc-ico" data-act="logout" title="${tx('ui_darkchat_logout')}">${ic('logout')}</button></div>
      </aside>
      <section class="dc-chat">${D.sel ? `<div class="dc-head"><span class="dc-hash">#</span><div style="flex:1;min-width:0"><b class="dc-trunc" style="display:block">${esc(D.sel)}</b><span class="dc-sub">${cur ? `${tx(Number(cur.members) === 1 ? 'ui_darkchat_members_one' : 'ui_darkchat_members_other', { n: T.num(Number(cur.members) || 0) })}${cur.locked ? ` · ${tx('ui_darkchat_locked')}` : ''}` : ''}</span></div><button class="dc-btn dc-btn--line" data-act="leave">${tx('ui_darkchat_leave')}</button></div>
          <div class="dc-msgs" data-msgs>${D.msgs ? (D.msgs.map((m) => `<div class="dc-msg ${m.mine ? 'dc-msg--me' : ''}"><div class="dc-msg__who">${esc(m.sender)} <span>${S.clock(m.ts)}</span></div><div class="dc-msg__text">${esc(m.text)}</div></div>`).join('') || `<div class="dc-none">${tx('ui_darkchat_quiet')}</div>`) : `<div class="dc-none">${tx('ui_darkchat_messages_loading')}</div>`}</div>
          <div class="dc-input"><input maxlength="1000" placeholder="${tx('ui_darkchat_message_to', { channel: D.sel })}" value="${esc(D.draft)}" data-in><button class="dc-ico" data-act="send">${ic('send')}</button></div>` : `<div class="dc-none dc-none--big">${tx('ui_darkchat_pick_channel')}</div>`}</section>
    </div>`);

    const msgs = el.querySelector('[data-msgs]');
    if (msgs) requestAnimationFrame(() => { msgs.scrollTop = msgs.scrollHeight; });
    const input = el.querySelector('[data-in]');
    const send = () => {
      const text = D.draft.trim(), ch = D.sel;
      if (!text || !ch) return;
      S.rpc('send', { channel: ch, text }).then((res) => {
        if (!res.ok) { S.say(S.why(res)); return; }
        D.draft = '';
        loadMessages(ch);
        loadChannels();
      });
    };
    if (input) {
      input.addEventListener('input', () => { D.draft = input.value; });
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter') send(); });
      if (had) requestAnimationFrame(() => { input.focus(); input.setSelectionRange(input.value.length, input.value.length); });
    }
    el.addEventListener('click', (e) => {
      const ch = e.target.closest('[data-ch]');
      if (ch) { D.msgs = null; D.draft = ''; loadMessages(ch.dataset.ch); T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      if (a.dataset.act === 'join') joinSheet();
      else if (a.dataset.act === 'send') send();
      else if (a.dataset.act === 'logout') S.logout();
      else if (a.dataset.act === 'leave') {
        const name = D.sel;
        S.rpc('leave', { name }).then((res) => { if (res.ok) { D.sel = null; D.msgs = null; loadChannels(); S.rerender(); } });
      }
    });
    return el;
  };

  T.tick[APP] = () => {
    if (!S.me) { S.recheck(); return; }
    if (document.querySelector('#screen > .dc-sheet')) return;
    loadChannels();
    if (D.sel) loadMessages(D.sel);
  };
})(window);
