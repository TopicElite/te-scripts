(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'mail';
  const REASON_CODES = ['wrong', 'locked', 'full', 'name', 'password', 'taken', 'limit', 'busy', 'empty', 'norecipient', 'toomany', 'photo', 'owner', 'unknown', 'self', 'notablet', 'session', 'gone', 'error', 'duty', 'readonly'];
  const FOLDERS = ['inbox', 'sent'];
  const DUTY = '#duty';
  const DUTY_FOLDERS = ['inbox', 'sent', 'archive'];
  const folderName = (f) => T.t('ui_mail_folder_' + f);
  const DUTY_ICONS = { inbox: 'inbox', sent: 'send', archive: 'case' };

  const M = { owner: null, tokens: [], state: null, box: null, folder: 'inbox', mails: null, more: false, sel: null, mail: null, q: '', loading: false, failed: false, contacts: null, threads: null, tmore: false, tsel: null, thread: null };

  const key = () => `te_apps:${st.me.key || 'x'}:mail:tokens`;
  const loadTokens = () => { try { const v = JSON.parse(global.localStorage.getItem(key()) || '[]'); return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : []; } catch (e) { return []; } };
  const storeTokens = () => { try { global.localStorage.setItem(key(), JSON.stringify(M.tokens)); } catch (e) { M.volatile = true; } };

  const active = () => st.open && st.app === APP;
  const rerender = () => { if (active()) T.render(); };
  const say = (text, icon) => T.toast('Mail', text, icon || 'mail');
  const why = (res) => { const r = res && res.reason; return T.t('ui_mail_err_' + (REASON_CODES.includes(r) ? r : 'error')); };
  const missingText = (res) => T.t('ui_mail_err_unknown_list', { list: res.missing.join(', ') });
  const sheet = (html, onMount) => T.modal(html, onMount, 'ml-sheet');
  const same = (a, b) => String(a || '').toLowerCase() === String(b || '').toLowerCase();
  const rpc = (op, args) => T.rpc(APP, op, Object.assign({ tokens: M.tokens }, args || {}));

  const nameOf = (address) => {
    const a = String(address || '');
    const hit = (M.contacts || []).find((c) => same(c.email, a));
    if (hit && hit.name) return hit.name;
    const at = a.indexOf('@');
    return at > 0 ? a.slice(0, at) : a;
  };
  const initials = (address) => nameOf(address).replace(/[^A-Za-zÄÖÜäöü0-9 .]/g, '').split(/[ .]+/).filter(Boolean).map((x) => x[0]).join('').slice(0, 2).toUpperCase() || '@';
  const when = (ts, long) => {
    const d = new Date((Number(ts) || 0) * 1000);
    if (isNaN(d.getTime()) || !ts) return '';
    const time = T.date(d, { hour: '2-digit', minute: '2-digit' });
    if (long) return T.date(d, { day: '2-digit', month: '2-digit', year: 'numeric' }) + ', ' + time;
    return d.toDateString() === new Date().toDateString() ? time : T.date(d, { day: '2-digit', month: '2-digit' });
  };

  const reset = () => { M.tokens = []; M.state = null; M.box = null; M.folder = 'inbox'; M.mails = null; M.more = false; M.sel = null; M.mail = null; M.q = ''; M.loading = false; M.failed = false; M.contacts = null; M.threads = null; M.tmore = false; M.tsel = null; M.thread = null; };
  const sync = () => {
    if (M.owner === st.me.key) return;
    reset();
    M.owner = st.me.key;
    M.tokens = loadTokens();
  };
  const box = () => (M.state ? M.state.boxes.find((b) => same(b.address, M.box)) : null);
  const onDuty = () => M.box === DUTY && Boolean(M.state && M.state.duty);
  const tsDate = (iso) => { const t = Date.parse(iso || ''); return isNaN(t) ? 0 : Math.floor(t / 1000); };

  const loadThreads = (append) => {
    const want = M.folder;
    const offset = append && M.threads ? M.threads.length : 0;
    rpc('dutyList', { folder: M.folder, offset }).then((res) => {
      if (M.box !== DUTY || want !== M.folder) return;
      if (!res.ok) { if (res.reason === 'duty') loadState(); else { M.threads = M.threads || []; rerender(); } return; }
      M.threads = append && M.threads ? M.threads.concat(res.data.threads) : res.data.threads;
      M.tmore = res.data.more;
      rerender();
    });
  };

  const openThread = (id) => {
    M.tsel = id;
    M.thread = null;
    rerender();
    rpc('dutyOpen', { id }).then((res) => {
      if (M.tsel !== id) return;
      if (!res.ok) { say(why(res)); M.tsel = null; loadThreads(false); rerender(); return; }
      M.thread = res.data;
      rerender();
    });
  };

  const loadList = (append) => {
    if (M.box === DUTY) { loadThreads(append); return; }
    if (!M.box) return;
    const want = M.box + '|' + M.folder;
    const before = append && M.mails && M.mails.length ? M.mails[M.mails.length - 1].id : null;
    rpc('list', { box: M.box, folder: M.folder, before }).then((res) => {
      if (want !== M.box + '|' + M.folder) return;
      if (!res.ok) { if (res.reason === 'session') loadState(); return; }
      M.mails = append && M.mails ? M.mails.concat(res.data.mails) : res.data.mails;
      M.more = res.data.more;
      rerender();
    });
  };

  const loadState = () => {
    if (M.loading) return;
    M.loading = true;
    rpc('state').then((res) => {
      M.loading = false;
      if (!res.ok) { M.failed = true; rerender(); return; }
      M.failed = false;
      M.state = res.data;
      const alive = res.data.boxes.filter((b) => b.own && b.token).map((b) => b.token);
      if (alive.join() !== M.tokens.join()) { M.tokens = alive; storeTokens(); }
      if (!box() && !onDuty()) { M.box = res.data.boxes.length ? res.data.boxes[0].address : res.data.duty ? DUTY : null; M.folder = 'inbox'; M.mails = null; M.sel = null; M.mail = null; M.threads = null; M.tsel = null; M.thread = null; }
      rerender();
      loadList(false);
      flushPending();
      if (!M.contacts) T.rpc(APP, 'contacts').then((r) => { M.contacts = r.ok && Array.isArray(r.data) ? r.data : []; rerender(); });
    });
  };

  const addToken = (token, address) => {
    if (!M.tokens.includes(token)) M.tokens.push(token);
    storeTokens();
    M.box = address;
    M.folder = 'inbox';
    M.mails = null;
    M.sel = null;
    M.mail = null;
    M.state = null;
    loadState();
    rerender();
  };

  const openMail = (id) => {
    M.sel = id;
    M.mail = null;
    rerender();
    rpc('open', { box: M.box, id }).then((res) => {
      if (M.sel !== id) return;
      if (!res.ok) { say(why(res)); M.sel = null; loadList(false); rerender(); return; }
      M.mail = res.data;
      const item = (M.mails || []).find((m) => m.id === id);
      const b = box();
      if (item && !item.read && res.data.incoming) { item.read = true; if (b && b.unread > 0) b.unread -= 1; }
      rerender();
    });
  };

  function loginForm(root, done) {
    const err = root.querySelector('[data-err]');
    const go = () => {
      const address = root.querySelector('[data-f="address"]').value.trim(), password = root.querySelector('[data-f="password"]').value;
      if (!address || !password) { err.textContent = T.t('ui_mail_err_login_fields'); return; }
      T.rpc(APP, 'login', { address, password }).then((res) => {
        if (!res.ok) { err.textContent = why(res); return; }
        done();
        addToken(res.token, res.address);
      });
    };
    root.querySelector('[data-ok]').addEventListener('click', go);
    root.querySelector('[data-f="password"]').addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); });
  }

  function loginSheet() {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_mail_add_box'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_mail_add_box_text'))}</p>
      <input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_mail_address'))}" maxlength="100" autocomplete="off" data-f="address">
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password'))}" maxlength="100" style="margin-top:10px" autocomplete="off" data-f="password">
      <p class="bk-err" data-err></p><button class="ml-btn ml-btn--blue ml-btn--wide" data-ok>${esc(T.t('ui_mail_login'))}</button></div>`,
    (root, close) => loginForm(root, close));
  }

  function createSheet() {
    const domain = (M.state && M.state.domain) || 'mail.example';
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_mail_new_box'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_mail_new_box_text'))}</p>
      <div class="ml-addr"><input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_mail_name_placeholder'))}" maxlength="30" autocomplete="off" data-f="name"><span>@${esc(domain)}</span></div>
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password'))}" maxlength="64" style="margin-top:10px" autocomplete="off" data-f="a">
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password_repeat'))}" maxlength="64" style="margin-top:10px" autocomplete="off" data-f="b">
      <p class="bk-err" data-err></p><button class="ml-btn ml-btn--blue ml-btn--wide" data-ok>${esc(T.t('ui_mail_create_box'))}</button></div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]');
      root.querySelector('[data-ok]').addEventListener('click', () => {
        const name = root.querySelector('[data-f="name"]').value.trim().toLowerCase(), a = root.querySelector('[data-f="a"]').value, b = root.querySelector('[data-f="b"]').value;
        if (a !== b) { err.textContent = T.t('ui_mail_password_mismatch'); return; }
        T.rpc(APP, 'create', { name, password: a }).then((res) => {
          if (!res.ok) { err.textContent = why(res); return; }
          close();
          addToken(res.token, res.address);
          say(T.t('ui_mail_toast_created', { address: res.address }));
        });
      });
    });
  }

  function passwordSheet(b) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_mail_change_password'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_mail_change_password_text', { address: b.address }))}</p>
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password_old'))}" maxlength="100" autocomplete="off" data-f="old">
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password_new'))}" maxlength="64" style="margin-top:10px" autocomplete="off" data-f="a">
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password_new_repeat'))}" maxlength="64" style="margin-top:10px" autocomplete="off" data-f="b">
      <p class="bk-err" data-err></p><button class="ml-btn ml-btn--blue ml-btn--wide" data-ok>${esc(T.t('ui_mail_save'))}</button></div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]');
      root.querySelector('[data-ok]').addEventListener('click', () => {
        const old = root.querySelector('[data-f="old"]').value, a = root.querySelector('[data-f="a"]').value, c = root.querySelector('[data-f="b"]').value;
        if (a !== c) { err.textContent = T.t('ui_mail_password_mismatch'); return; }
        rpc('password', { box: b.address, old, new: a }).then((res) => {
          if (!res.ok) { err.textContent = why(res); return; }
          M.tokens = M.tokens.filter((t) => t !== b.token).concat(res.token);
          storeTokens();
          close();
          loadState();
          say(T.t('ui_mail_toast_password_changed'), 'key');
        });
      });
    });
  }

  function sharesSheet(b) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_mail_done'))}</button><b>${esc(T.t('ui_mail_shares'))}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_mail_shares_text', { address: b.address }))}</p>
      <div data-list><div class="ml-sub">${esc(T.t('ui_mail_shares_loading'))}</div></div>
      <div class="sh-add"><input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_mail_share_placeholder'))}" maxlength="100" autocomplete="off" data-f="address"><button class="ml-btn ml-btn--blue" data-add>${esc(T.t('ui_mail_share'))}</button></div>
      <p class="bk-err" data-err></p>
      <div class="ml-rule"></div>
      <p class="sh-text">${esc(T.t('ui_mail_transfer_text'))}</p>
      <div class="sh-add"><input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_mail_transfer_placeholder'))}" maxlength="100" autocomplete="off" data-f="target"><button class="ml-btn ml-btn--line" data-give>${esc(T.t('ui_mail_transfer'))}</button></div>
      <p class="bk-err" data-err2></p></div>`,
    (root, close) => {
      const list = root.querySelector('[data-list]'), err = root.querySelector('[data-err]'), err2 = root.querySelector('[data-err2]');
      const draw = (rows) => {
        list.innerHTML = rows.length ? rows.map((r) => `<div class="sh-li"><span class="ml-av">${esc(initials(r.grantee))}</span><div style="flex:1;min-width:0"><div class="ml-trunc">${esc(r.grantee)}</div></div><button class="sh-link sh-link--red" data-drop="${esc(r.grantee)}">${esc(T.t('ui_mail_revoke'))}</button></div>`).join('') : `<div class="ml-sub">${esc(T.t('ui_mail_shares_empty'))}</div>`;
      };
      const load = () => rpc('shares', { box: b.address }).then((res) => { if (res.ok) draw(res.data); else list.innerHTML = `<div class="ml-sub">${esc(why(res))}</div>`; });
      load();
      root.addEventListener('click', (e) => {
        const drop = e.target.closest('[data-drop]');
        if (drop) { rpc('unshare', { box: b.address, address: drop.dataset.drop }).then(load); return; }
        if (e.target.closest('[data-add]')) {
          const input = root.querySelector('[data-f="address"]');
          err.textContent = '';
          rpc('share', { box: b.address, address: input.value.trim() }).then((res) => {
            if (!res.ok) { err.textContent = why(res); return; }
            input.value = '';
            load();
          });
          return;
        }
        if (e.target.closest('[data-give]')) {
          err2.textContent = '';
          rpc('transfer', { box: b.address, address: root.querySelector('[data-f="target"]').value.trim() }).then((res) => {
            if (!res.ok) { err2.textContent = why(res); return; }
            close();
            loadState();
            say(T.t('ui_mail_toast_transferred'), 'people');
          });
        }
      });
    });
  }

  function compose(mode, mail) {
    const boxes = M.state.boxes;
    const draft = { to: '', subject: '', text: '', files: [], fwd: null };
    if (mail && mode === 'reply') {
      draft.to = mail.incoming ? mail.sender : mail.recipient;
      draft.subject = /^re:/i.test(mail.subject) ? mail.subject : 'Re: ' + mail.subject;
      draft.text = `\n\n${T.t('ui_mail_quote_header', { date: when(mail.ts, true), sender: mail.sender })}\n${mail.content}`;
    } else if (mail && mode === 'fwd') {
      draft.subject = /^fwd:/i.test(mail.subject) ? mail.subject : 'Fwd: ' + mail.subject;
      draft.text = `\n\n${T.t('ui_mail_fwd_header')}\n${T.t('ui_mail_from')}: ${mail.sender}\n${T.t('ui_mail_to')}: ${mail.recipient}\n${T.t('ui_mail_on')}: ${when(mail.ts, true)}\n\n${mail.content}`;
      draft.files = (mail.attachments || []).slice(0, 4);
      draft.fwd = { box: M.box, id: mail.id };
    } else if (typeof mail === 'string') {
      draft.to = mail;
    }
    const sender = (boxes.find((b) => same(b.address, M.box)) || boxes[0] || {}).address || '';
    T.rpc(APP, 'contacts').then((r) => { if (r.ok && Array.isArray(r.data)) M.contacts = r.data; });
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t(mode === 'reply' ? 'ui_mail_reply' : mode === 'fwd' ? 'ui_mail_forward' : 'ui_mail_compose_new'))}</b><button class="sh-link" data-send><b>${esc(T.t('ui_mail_send'))}</b></button></div>
      <div class="sh-row ml-pickrow"><span>${esc(T.t('ui_mail_from'))}</span>${boxes.length > 1 ? `<button type="button" class="sh-in ml-sel" data-fromtoggle><b data-fromlabel>${esc(sender)}</b>${ic('down')}</button>` : `<span class="sh-in ml-sel ml-sel--fixed">${esc(sender)}</span>`}<input type="hidden" value="${esc(sender)}" data-f="from">
        <div class="ml-pop" hidden data-frompop>${boxes.map((b) => `<button type="button" class="${same(b.address, sender) ? 'is-on' : ''}" data-fromopt="${esc(b.address)}"><b>${esc(b.address)}</b></button>`).join('')}</div></div>
      <div class="sh-row ml-pickrow"><span>${esc(T.t('ui_mail_to'))}</span><input class="sh-in" maxlength="1200" autocomplete="off" value="${esc(draft.to)}" data-f="to"><div class="ml-pop" hidden data-topop></div></div>
      <label class="sh-row"><span>${esc(T.t('ui_mail_subject'))}</span><input class="sh-in" maxlength="100" autocomplete="off" value="${esc(draft.subject)}" data-f="subject"></label>
      <textarea class="sh-ta" maxlength="4000" placeholder="${esc(T.t('ui_mail_message'))}" data-f="text">${esc(draft.text)}</textarea>
      <div class="ml-files" data-files></div>
      <div class="ml-foot"><button class="ml-btn ml-btn--line" data-photo>${ic('image')}${esc(T.t('ui_mail_attach_photo'))}</button><span class="bk-err" data-err></span></div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]'), files = root.querySelector('[data-files]');
      const draw = () => { files.innerHTML = draft.files.map((f, i) => `<span class="ml-file"><img src="${esc(f)}" alt=""><button data-unfile="${i}" title="${esc(T.t('ui_mail_remove'))}">${ic('close')}</button></span>`).join(''); global.TabletIcons.mount(files); };
      draw();
      const text = root.querySelector('[data-f="text"]');
      const from = root.querySelector('[data-f="from"]'), fromPop = root.querySelector('[data-frompop]');
      const to = root.querySelector('[data-f="to"]'), toPop = root.querySelector('[data-topop]');
      const known = () => {
        const map = new Map();
        (M.contacts || []).forEach((c) => { if (c.email) map.set(c.email.toLowerCase(), { email: c.email, name: c.name || '' }); });
        (M.mails || []).forEach((x) => [x.sender, x.recipient].forEach((a) => {
          const key = String(a || '').toLowerCase();
          if (key.includes('@') && !map.has(key) && !boxes.some((b) => same(b.address, key))) map.set(key, { email: String(a), name: '' });
        }));
        return Array.from(map.values());
      };
      const suggest = () => {
        const parts = to.value.split(/[,;\s]+/);
        const last = parts[parts.length - 1].toLowerCase(), used = parts.slice(0, -1).map((x) => x.toLowerCase());
        const list = known().filter((k) => !used.includes(k.email.toLowerCase()) && k.email.toLowerCase() !== last && (!last || k.email.toLowerCase().includes(last) || k.name.toLowerCase().includes(last))).slice(0, 6);
        toPop.innerHTML = list.map((k) => `<button type="button" data-toopt="${esc(k.email)}"><b>${esc(k.name || k.email)}</b>${k.name ? `<span>${esc(k.email)}</span>` : ''}</button>`).join('');
        toPop.hidden = !list.length;
      };
      const take = (email) => {
        const head = to.value.match(/^(.*[,;\s])?[^,;\s]*$/);
        to.value = ((head && head[1]) || '') + email;
        toPop.hidden = true;
        to.focus();
      };
      to.addEventListener('input', suggest);
      to.addEventListener('focus', suggest);
      to.addEventListener('blur', () => setTimeout(() => { toPop.hidden = true; }, 150));
      to.addEventListener('keydown', (e) => {
        const first = !toPop.hidden && toPop.querySelector('[data-toopt]');
        if (first && (e.key === 'Enter' || e.key === 'Tab')) { e.preventDefault(); take(first.dataset.toopt); }
        else if (e.key === 'Escape' && !toPop.hidden) { e.stopPropagation(); toPop.hidden = true; }
      });
      toPop.addEventListener('mousedown', (e) => {
        const opt = e.target.closest('[data-toopt]');
        if (!opt) return;
        e.preventDefault();
        take(opt.dataset.toopt);
      });
      if (mode === 'new' && !draft.to) to.focus(); else { text.focus(); text.setSelectionRange(0, 0); }
      let busy = false;
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-fromtoggle]')) { fromPop.hidden = !fromPop.hidden; return; }
        const pick = e.target.closest('[data-fromopt]');
        if (pick) {
          from.value = pick.dataset.fromopt;
          root.querySelector('[data-fromlabel]').textContent = pick.dataset.fromopt;
          fromPop.querySelectorAll('[data-fromopt]').forEach((b) => b.classList.toggle('is-on', b === pick));
          fromPop.hidden = true;
          return;
        }
        if (fromPop && !fromPop.hidden) fromPop.hidden = true;
        const un = e.target.closest('[data-unfile]');
        if (un) { draft.files.splice(Number(un.dataset.unfile), 1); draw(); return; }
        if (e.target.closest('[data-photo]')) {
          if (draft.files.length >= 4) { err.textContent = T.t('ui_mail_err_max_attachments'); return; }
          T.photoPicker((link) => { if (!draft.files.includes(link)) draft.files.push(link); draw(); });
          return;
        }
        if (!e.target.closest('[data-send]') || busy) return;
        busy = true;
        err.textContent = '';
        rpc('send', {
          from: from.value,
          to: to.value,
          subject: root.querySelector('[data-f="subject"]').value,
          text: text.value,
          attachments: draft.files,
          fwd: draft.fwd,
        }).then((res) => {
          busy = false;
          if (!res.ok) { err.textContent = res.reason === 'unknown' && res.missing ? missingText(res) : why(res); return; }
          close();
          say(res.sent < res.total ? T.t('ui_mail_toast_sent_partial', { sent: res.sent, total: res.total }) : T.t('ui_mail_toast_sent'), 'send');
          loadState();
        });
      });
    });
  }

  function dutyReplySheet(thread) {
    const duty = M.state.duty;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_mail_reply'))}</b><button class="sh-link" data-send><b>${esc(T.t('ui_mail_send'))}</b></button></div>
      <div class="sh-row ml-pickrow"><span>${esc(T.t('ui_mail_from'))}</span><span class="sh-in ml-sel ml-sel--fixed">${esc(duty.address)}</span></div>
      <div class="sh-row"><span>${esc(T.t('ui_mail_subject'))}</span><span class="sh-in ml-sel ml-sel--fixed">${esc(thread.subject)}</span></div>
      <textarea class="sh-ta" maxlength="4000" placeholder="${esc(T.t('ui_mail_message'))}" data-f="text"></textarea>
      <div class="ml-foot"><span class="ml-sub">${esc(T.t('ui_mail_duty_reply_hint'))}</span><span class="bk-err" data-err></span></div>`,
    (root, close) => {
      const err = root.querySelector('[data-err]'), text = root.querySelector('[data-f="text"]');
      text.focus();
      let busy = false;
      root.querySelector('[data-send]').addEventListener('click', () => {
        if (busy) return;
        busy = true;
        err.textContent = '';
        rpc('dutyReply', { id: thread.id, text: text.value }).then((res) => {
          busy = false;
          if (!res.ok) { err.textContent = why(res); return; }
          close();
          say(T.t('ui_mail_toast_reply_sent'), 'send');
          openThread(thread.id);
          loadThreads(false);
        });
      });
    });
  }

  function dutyRead() {
    const data = M.thread && M.thread.thread && M.thread.thread.id === M.tsel ? M.thread : null;
    if (!data) return `<div class="ml-none ml-none--big">${esc(T.t(M.tsel ? 'ui_mail_thread_loading' : 'ui_mail_pick'))}</div>`;
    const t = data.thread;
    return `<div class="ml-tools">${t.canReply ? `<button class="ml-tool" data-act="dreply" title="${esc(T.t('ui_mail_reply'))}">${ic('reply')}</button>` : ''}</div>
      <h2 class="ml-subj">${esc(t.subject)}</h2>
      <div class="ml-sub ml-thread__to">${esc(T.t('ui_mail_to'))}: ${esc(t.recipients || '')}</div>
      ${data.messages.map((m) => `<article class="ml-msg">
        <div class="ml-from"><span class="ml-av">${esc(initials(m.from))}</span><div style="flex:1;min-width:0"><div class="ml-trunc"><b>${esc(m.from)}</b>${m.email ? ` <span class="ml-sub">&lt;${esc(m.email)}&gt;</span>` : ''}</div></div><span class="ml-sub">${when(tsDate(m.at), true)}</span></div>
        <div class="ml-body">${esc(m.text)}</div>
        ${m.attachments ? `<p class="ml-hint">${esc(T.t(Number(m.attachments) === 1 ? 'ui_mail_mdt_attachments_one' : 'ui_mail_mdt_attachments_other', { n: Number(m.attachments) }))}</p>` : ''}
      </article>`).join('')}
      ${t.canReply ? `<div class="ml-quick"><button class="ml-btn ml-btn--line" data-act="dreply">${ic('reply')}${esc(T.t('ui_mail_reply'))}</button></div>` : ''}`;
  }

  function loginView() {
    const el = T.h(`<div class="ml ml--login"><div class="ml-login">
      <div class="ml-login__mark">${ic('mail')}</div><div class="ml-login__title">Mail</div>
      <p class="ml-sub">${esc(T.t('ui_mail_login_text'))}</p>
      <input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_mail_address'))}" maxlength="100" autocomplete="off" data-f="address">
      <input class="sh-in sh-in--box" type="password" placeholder="${esc(T.t('ui_mail_password'))}" maxlength="100" autocomplete="off" data-f="password">
      <p class="bk-err" data-err></p>
      <button class="ml-btn ml-btn--blue ml-btn--wide" data-ok>${esc(T.t('ui_mail_login'))}</button>
      <button class="sh-link" data-new style="justify-self:center;align-self:center">${esc(T.t('ui_mail_create_new_box'))}</button>
      ${M.volatile ? `<p class="ml-sub">${esc(T.t('ui_mail_volatile'))}</p>` : ''}
    </div></div>`);
    loginForm(el, () => {});
    el.querySelector('[data-new]').addEventListener('click', createSheet);
    return el;
  }

  T.views[APP] = () => {
    sync();
    if (!M.state) {
      if (!M.loading && !M.failed) loadState();
      if (!M.state) return T.h('<div class="ml ml--login"></div>').appendChild(M.failed ? T.state(esc(T.t('ui_mail_load_failed')), () => { M.failed = false; loadState(); T.render(); }) : T.state(esc(T.t('ui_mail_loading')))).parentNode;
    }
    const duty = M.state.duty;
    if (!M.state.boxes.length && !duty) return loginView();

    const isDuty = onDuty();
    const b = isDuty ? null : box() || M.state.boxes[0] || null;
    const q = M.q.trim().toLowerCase();
    const mails = isDuty ? [] : (M.mails || []).filter((m) => !q || [m.sender, m.recipient, m.subject, m.preview].some((x) => String(x || '').toLowerCase().includes(q)));
    const threads = isDuty ? (M.threads || []).filter((t) => !q || [t.from, t.recipients, t.subject, t.preview].some((x) => String(x || '').toLowerCase().includes(q))) : [];
    const sent = M.folder === 'sent';
    const mail = !isDuty && M.mail && M.mail.id === M.sel ? M.mail : null;
    const items = isDuty
      ? (M.threads ? (threads.map((t) => `<div class="ml-item ${t.id === M.tsel ? 'is-on' : ''}" data-thread="${esc(t.id)}">
          <div class="ml-item__top"><span class="ml-item__from">${t.important ? '<i class="ml-dot ml-dot--red"></i>' : ''}<span class="ml-trunc">${esc(sent ? T.t('ui_mail_to') + ': ' + (t.recipients || '') : t.from || '')}</span></span><span class="ml-item__time">${when(tsDate(t.at))}</span></div>
          <div class="ml-item__subj">${esc(t.subject)}</div><div class="ml-item__prev">${esc(String(t.preview || '').replace(/\s+/g, ' '))}</div></div>`).join('') || `<div class="ml-none">${esc(T.t(q ? 'ui_mail_no_results' : sent ? 'ui_mail_sent_empty' : M.folder === 'archive' ? 'ui_mail_archive_empty' : 'ui_mail_inbox_empty'))}</div>`) : `<div class="ml-none">${esc(T.t('ui_mail_mails_loading'))}</div>`)
        + (M.tmore && !q ? `<button class="ml-more" data-act="more">${esc(T.t('ui_mail_load_older'))}</button>` : '')
      : (M.mails ? (mails.map((m) => `<div class="ml-item ${m.id === M.sel ? 'is-on' : ''} ${!sent && !m.read ? 'is-unread' : ''}" data-mail="${Number(m.id)}">
          <div class="ml-item__top"><span class="ml-item__from">${!sent && !m.read ? '<i class="ml-dot"></i>' : ''}<span class="ml-trunc">${esc(sent ? T.t('ui_mail_to') + ': ' + nameOf(m.recipient) : nameOf(m.sender))}</span></span><span class="ml-item__time">${when(m.ts)}</span></div>
          <div class="ml-item__subj">${esc(m.subject)}</div><div class="ml-item__prev">${esc(String(m.preview || '').replace(/\s+/g, ' '))}</div></div>`).join('') || `<div class="ml-none">${esc(T.t(q ? 'ui_mail_no_results' : sent ? 'ui_mail_sent_empty' : 'ui_mail_inbox_empty'))}</div>`) : `<div class="ml-none">${esc(T.t('ui_mail_mails_loading'))}</div>`)
        + (M.more && !q ? `<button class="ml-more" data-act="more">${esc(T.t('ui_mail_load_older'))}</button>` : '');

    const el = T.h(`<div class="ml">
      <aside class="ml-side">
        ${M.state.boxes.length ? `<button class="ml-btn ml-btn--blue ml-btn--block" data-act="new">${ic('edit')}${esc(T.t('ui_mail_compose_new'))}</button>` : ''}
        ${M.state.boxes.map((x) => `<div class="ml-box">
          <div class="ml-box__head">${ic(x.own ? 'person' : 'people')}<span class="ml-trunc" title="${esc(x.address)}">${esc(x.address)}</span></div>
          ${x.own ? '' : `<div class="ml-box__note">${esc(T.t('ui_mail_shared_for', { name: x.via }))}</div>`}
          ${FOLDERS.map((f) => `<a class="ml-folder ${b && same(x.address, b.address) && M.folder === f ? 'is-on' : ''}" data-box="${esc(x.address)}" data-folder="${f}">${ic(f === 'inbox' ? 'inbox' : 'send')}${esc(folderName(f))}${f === 'inbox' && x.unread ? `<span class="ml-count">${Number(x.unread)}</span>` : ''}</a>`).join('')}
        </div>`).join('')}
        ${duty ? `<div class="ml-box ml-box--duty">
          <div class="ml-box__head">${ic('shield')}<span class="ml-trunc" title="${esc(duty.address)}">${esc(duty.address)}</span></div>
          <div class="ml-box__note">${esc(T.t('ui_mail_duty_box'))}${duty.agency ? ' · ' + esc(duty.agency) : ''}</div>
          ${DUTY_FOLDERS.map((f) => `<a class="ml-folder ${isDuty && M.folder === f ? 'is-on' : ''}" data-box="${DUTY}" data-folder="${f}">${ic(DUTY_ICONS[f])}${esc(folderName(f))}</a>`).join('')}
        </div>` : ''}
        <div style="flex:1;min-height:14px"></div>
        <a class="ml-link" data-act="addbox">${ic('plus')}${esc(T.t('ui_mail_add_box'))}</a>
        <a class="ml-link" data-act="create">${ic('mail')}${esc(T.t('ui_mail_create_new_box'))}</a>
        ${b && b.owner ? `<a class="ml-link" data-act="shares">${ic('people')}${esc(T.t('ui_mail_manage_shares'))}</a>` : ''}
        ${b && b.own ? `<a class="ml-link" data-act="password">${ic('key')}${esc(T.t('ui_mail_change_password'))}</a><a class="ml-link" data-act="logout">${ic('logout')}${esc(T.t('ui_mail_logout'))}</a>` : ''}
      </aside>
      <section class="ml-list">
        <div class="ml-list__head"><div style="min-width:0"><div class="ml-h">${esc(folderName(M.folder))}</div><div class="ml-sub ml-trunc">${esc(isDuty ? duty.address : b ? b.address : '')}</div></div></div>
        <label class="ml-search">${ic('search')}<input placeholder="${esc(T.t('ui_mail_search'))}" value="${esc(M.q)}" data-q></label>
        <div class="ml-items">${items}</div>
      </section>
      <section class="ml-read">${isDuty ? dutyRead() : mail ? `
        <div class="ml-tools"><button class="ml-tool" data-act="reply" title="${esc(T.t('ui_mail_reply'))}">${ic('reply')}</button><button class="ml-tool" data-act="fwd" title="${esc(T.t('ui_mail_forward'))}">${ic('forward')}</button>${mail.incoming ? `<button class="ml-tool" data-act="unread" title="${esc(T.t('ui_mail_mark_unread'))}">${ic('mail')}</button>` : ''}<button class="ml-tool" data-act="del" title="${esc(T.t('ui_mail_delete'))}">${ic('trash')}</button></div>
        <h2 class="ml-subj">${esc(mail.subject)}</h2>
        <div class="ml-from"><span class="ml-av">${esc(initials(mail.sender))}</span><div style="flex:1;min-width:0"><div class="ml-trunc"><b>${esc(nameOf(mail.sender))}</b> <span class="ml-sub">&lt;${esc(mail.sender)}&gt;</span></div><div class="ml-sub ml-trunc">${esc(T.t('ui_mail_to'))}: ${esc(mail.recipient)}</div></div><span class="ml-sub">${when(mail.ts, true)}</span></div>
        <div class="ml-body">${esc(mail.content)}</div>
        ${mail.attachments.length ? `<div class="ml-atts">${mail.attachments.map((a) => `<img src="${esc(a)}" alt="" data-att>`).join('')}</div>` : ''}
        ${mail.buttons ? `<p class="ml-hint">${esc(T.t('ui_mail_buttons_hint'))}</p>` : ''}
        <div class="ml-quick"><button class="ml-btn ml-btn--line" data-act="reply">${ic('reply')}${esc(T.t('ui_mail_reply'))}</button><button class="ml-btn ml-btn--line" data-act="fwd">${ic('forward')}${esc(T.t('ui_mail_forward'))}</button></div>` : `<div class="ml-none ml-none--big">${esc(T.t(M.sel ? 'ui_mail_mail_loading' : 'ui_mail_pick'))}</div>`}
      </section>
    </div>`);

    el.querySelectorAll('[data-att]').forEach((img) => img.addEventListener('error', () => img.remove()));
    el.querySelector('[data-q]').addEventListener('input', (e) => {
      M.q = e.target.value;
      const at = e.target.selectionStart;
      T.render();
      const again = document.querySelector('.ml [data-q]');
      if (again) { again.focus(); again.setSelectionRange(at, at); }
    });
    el.addEventListener('click', (e) => {
      const f = e.target.closest('[data-folder]');
      if (f) {
        M.box = f.dataset.box; M.folder = f.dataset.folder; M.mails = null; M.more = false; M.sel = null; M.mail = null; M.q = '';
        M.threads = null; M.tmore = false; M.tsel = null; M.thread = null;
        T.render();
        loadList(false);
        return;
      }
      const th = e.target.closest('[data-thread]');
      if (th) { openThread(th.dataset.thread); return; }
      const m = e.target.closest('[data-mail]');
      if (m) { openMail(Number(m.dataset.mail)); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      switch (a.dataset.act) {
        case 'new': if (M.state.boxes.length) compose('new'); break;
        case 'dreply': if (M.thread && M.thread.thread.canReply) dutyReplySheet(M.thread.thread); break;
        case 'reply': if (mail) compose('reply', mail); break;
        case 'fwd': if (mail) compose('fwd', mail); break;
        case 'more': loadList(true); break;
        case 'addbox': loginSheet(); break;
        case 'create': createSheet(); break;
        case 'shares': sharesSheet(b); break;
        case 'password': passwordSheet(b); break;
        case 'unread':
          if (!mail) break;
          rpc('mark', { box: M.box, id: mail.id, read: false }).then((res) => {
            if (!res.ok) return;
            const item = (M.mails || []).find((x) => x.id === mail.id);
            if (item && item.read) { item.read = false; b.unread = (Number(b.unread) || 0) + 1; }
            M.sel = null; M.mail = null;
            rerender();
          });
          break;
        case 'del':
          if (!mail) break;
          rpc('remove', { box: M.box, id: mail.id }).then((res) => {
            if (!res.ok) { say(why(res)); return; }
            M.mails = (M.mails || []).filter((x) => x.id !== mail.id);
            M.sel = null; M.mail = null;
            rerender();
          });
          break;
        case 'logout':
          M.tokens = M.tokens.filter((t) => t !== b.token);
          storeTokens();
          M.box = null; M.state = null;
          M.loading = true;
          rerender();
          T.rpc(APP, 'logout', { token: b.token }).then(() => { M.loading = false; loadState(); });
          break;
        default: break;
      }
    });
    return el;
  };

  const flushPending = () => {
    if (!M.pending || !active() || !M.state || !M.state.boxes.length) return;
    if (M.box === DUTY) { M.box = M.state.boxes[0].address; M.folder = 'inbox'; M.mails = null; loadList(false); }
    const to = M.pending;
    M.pending = null;
    compose('new', to);
  };

  T.mailTo = (address) => {
    M.pending = address;
    T.go(APP);
    setTimeout(flushPending, 400);
  };

  const currentTokens = () => (M.owner === st.me.key ? M.tokens : loadTokens());
  T.mailApi = {
    boxes: () => {
      const tokens = currentTokens();
      return T.rpc(APP, 'state', { tokens }).then((res) => (res.ok ? res.data.boxes.map((b) => b.address) : []));
    },
    send: (from, to, subject, text) => T.rpc(APP, 'send', { tokens: currentTokens(), from, to, subject, text, attachments: [] }),
    why: (res) => (res && res.reason === 'unknown' && res.missing ? missingText(res) : why(res)),
  };

  const seenKey = () => `te_apps:${st.me.key || 'x'}:mail:seen`;
  T.poll.push(() => {
    if (!T.appById(APP)) return;
    const owner = st.me.key;
    const tokens = M.owner === owner ? M.tokens : loadTokens();
    let after = null;
    try { const v = global.localStorage.getItem(seenKey()); after = v == null ? null : Number(v); } catch (e) { after = null; }
    T.rpc(APP, 'news', { tokens, after }).then((res) => {
      if (!res.ok || owner !== st.me.key) return;
      if (res.data.logged === false) { T.badge(APP, 0); return; }
      T.badge(APP, res.data.unread);
      try { global.localStorage.setItem(seenKey(), String(res.data.top || 0)); } catch (e) { M.volatile = true; }
      const fresh = (res.data.mails || []).slice().reverse();
      if (!fresh.length) return;
      fresh.forEach((mail) => {
        T.toast(nameOf(mail.sender), mail.subject || T.t('ui_mail_new_mail'), 'mail', () => {
          sync();
          M.box = mail.box; M.folder = 'inbox'; M.mails = null; M.q = '';
          if (st.app !== APP) T.go(APP); else T.render();
          if (M.state) { loadList(false); openMail(mail.id); }
        });
      });
      if (active() && M.state) loadState();
    });
  });

  T.tick[APP] = () => {
    if (!M.state || M.loading || document.querySelector('#screen > .ml-sheet') || (document.activeElement && document.activeElement.matches('[data-q]'))) return;
    if (M.state.boxes.length || M.state.duty) { loadState(); return; }
    rpc('state').then((res) => { if (res.ok && res.data.boxes.length && M.state && !M.state.boxes.length) { M.state = null; loadState(); } });
  };
})(window);
