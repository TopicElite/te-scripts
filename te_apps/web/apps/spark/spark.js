(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'spark';
  const REASONS = ['nophone', 'noaccount', 'name', 'dob', 'interest', 'nophoto', 'photo', 'busy', 'gone', 'empty', 'error'];

  const P = { owner: null, me: null, block: null, loading: false, tab: 'deck', deck: null, at: 0, photo: 0, matches: null, sel: null, chat: null, draft: '', form: null };
  const blank = () => ({ name: '', dob: '', male: true, men: false, women: true, bio: '', photos: [], err: '', busy: false });
  const active = () => st.open && st.app === APP;
  const rerender = () => { if (active()) T.render(); };
  const why = (res) => T.t('ui_spark_err_' + (REASONS.indexOf(res && res.reason) >= 0 ? res.reason : 'error'));
  const say = (text) => T.toast('Spark', text, 'heart');
  const ago = (ts) => {
    const d = Math.max(0, Math.floor(Date.now() / 1000) - (Number(ts) || 0));
    if (d < 60) return T.t('ui_spark_now');
    if (d < 3600) return T.t('ui_spark_ago_min', { n: Math.floor(d / 60) });
    if (d < 86400) return T.t('ui_spark_ago_hours', { n: Math.floor(d / 3600) });
    return T.date(ts * 1000, { day: '2-digit', month: '2-digit' });
  };
  const clock = (ts) => T.date(new Date((Number(ts) || 0) * 1000), { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
  const face = (url, size, name) => `<span class="sk-av" style="width:${size}px;height:${size}px">${url ? `<img src="${esc(url)}" alt="" data-pic>` : esc(String(name || '?')[0].toUpperCase())}</span>`;

  const loadDeck = () => T.rpc(APP, 'deck').then((res) => { if (res.ok) { P.deck = res.data; P.at = 0; P.photo = 0; rerender(); } });
  const loadMatches = () => T.rpc(APP, 'matches').then((res) => { if (res.ok) { P.matches = res.data; rerender(); } });
  const loadChat = (id) => {
    P.sel = id;
    T.rpc(APP, 'messages', { id }).then((res) => {
      if (P.sel !== id) return;
      if (res.ok) { P.chat = res.data; const m = (P.matches || []).find((x) => x.id === id); if (m) m.unread = false; } else { P.sel = null; P.chat = null; say(why(res)); }
      rerender();
    });
  };
  const start = () => {
    if (P.loading) return;
    P.loading = true;
    T.rpc(APP, 'me').then((res) => {
      P.loading = false;
      if (res.ok) { P.me = res.data; P.block = null; loadDeck(); loadMatches(); } else if (res.reason === 'noaccount') { P.block = null; P.form = blank(); } else P.block = why(res);
      rerender();
    });
  };

  function deckHtml() {
    if (!P.deck) return `<div class="sk-none">${T.t('ui_spark_deck_loading')}</div>`;
    const c = P.deck[P.at];
    if (!c) return `<div class="sk-none"><div class="sk-flame">${ic('heart')}</div>${T.t('ui_spark_deck_empty')}<br><button class="sk-btn" data-act="reload">${T.t('ui_spark_search_again')}</button></div>`;
    const photo = c.photos[Math.min(P.photo, c.photos.length - 1)];
    return `<div class="sk-stage"><div class="sk-card" data-card>
        ${photo ? `<img src="${esc(photo)}" alt="" data-pic>` : `<div class="sk-card__empty">${ic('person')}</div>`}
        ${c.photos.length > 1 ? `<div class="sk-bars">${c.photos.map((x, i) => `<i class="${i === P.photo ? 'is-on' : ''}"></i>`).join('')}</div><button class="sk-side sk-side--l" data-photo="-1"></button><button class="sk-side sk-side--r" data-photo="1"></button>` : ''}
        <div class="sk-card__info"><b>${esc(c.name)}${c.age != null ? `<span>${Number(c.age)}</span>` : ''}</b>${c.bio ? `<p>${esc(c.bio)}</p>` : ''}</div></div>
      <div class="sk-acts"><button class="sk-round sk-round--no" data-act="no" title="${T.t('ui_spark_no')}">${ic('close')}</button><button class="sk-round sk-round--yes" data-act="yes" title="${T.t('ui_spark_like')}">${ic('heart')}</button></div></div>`;
  }

  function matchesHtml() {
    const chat = P.chat && P.sel ? P.chat : null;
    const cur = (P.matches || []).find((m) => m.id === P.sel);
    return `<div class="sk-split"><section class="sk-list">${P.matches ? (P.matches.map((m) => `<div class="sk-row ${m.id === P.sel ? 'is-on' : ''}" data-match="${esc(m.id)}">${face(m.photo, 48, m.name)}<div style="flex:1;min-width:0"><div class="sk-row__top"><b class="sk-trunc">${esc(m.name)}</b><span class="sk-sub">${m.last ? ago(m.ts) : ''}</span></div><div class="sk-sub sk-trunc ${m.unread ? 'sk-unread' : ''}">${m.last ? (m.mine ? T.t('ui_spark_you_said', { text: esc(m.last) }) : esc(m.last)) : T.t('ui_spark_new_match')}</div></div>${m.unread ? '<i class="sk-dot"></i>' : ''}</div>`).join('') || `<div class="sk-none">${T.t('ui_spark_no_matches')}</div>`) : `<div class="sk-none">${T.t('ui_spark_matches_loading')}</div>`}</section>
      <section class="sk-chat">${P.sel ? `<div class="sk-head">${face(cur && cur.photo, 36, cur && cur.name)}<div><b>${esc(cur ? cur.name : '')}</b>${chat && chat.partner && chat.partner.age != null ? `<span class="sk-sub"> · ${Number(chat.partner.age)}</span>` : ''}${chat && chat.partner && chat.partner.bio ? `<div class="sk-sub sk-trunc" style="max-width:420px">${esc(chat.partner.bio)}</div>` : ''}</div></div>
          <div class="sk-msgs" data-msgs>${chat ? (chat.messages.map((m) => `<div class="sk-msg ${m.mine ? 'sk-msg--me' : ''}">${m.images.map((u) => `<img src="${esc(u)}" alt="" data-pic>`).join('')}${esc(m.text)}</div><div class="sk-msgt ${m.mine ? 'sk-msgt--me' : ''}">${clock(m.ts)}</div>`).join('') || `<div class="sk-none">${T.t('ui_spark_match_first')}</div>`) : `<div class="sk-none">${T.t('ui_spark_loading')}</div>`}</div>
          <div class="sk-input"><input maxlength="1000" placeholder="${T.t('ui_spark_message_placeholder')}" value="${esc(P.draft)}" data-in><button class="sk-send" data-act="send">${ic('send')}</button></div>` : `<div class="sk-none sk-none--big">${T.t('ui_spark_pick_match')}</div>`}</section></div>`;
  }

  function formView() {
    const f = P.form, edit = !!P.me;
    const chip = (key, on, label) => `<button class="sk-chip ${on ? 'is-on' : ''}" data-set="${key}">${label}</button>`;
    const el = T.h(`<div class="sk sk--form"><div class="sk-form">
      <div class="sk-logo">${ic('heart')}<span>Spark</span></div>
      <p class="sk-sub">${edit ? T.t('ui_spark_form_edit_lead') : T.t('ui_spark_form_new_lead')}</p>
      <div class="sk-photos">${f.photos.map((u, i) => `<span class="sk-ph"><img src="${esc(u)}" alt="" data-pic><button data-un="${i}" title="${T.t('ui_spark_remove')}">${ic('close')}</button></span>`).join('')}${f.photos.length < 6 ? `<button class="sk-ph sk-ph--add" data-add>${ic('plus')}<span>${T.t('ui_spark_photo')}</span></button>` : ''}</div>
      <label class="sk-field"><span>${T.t('ui_spark_name')}</span><input maxlength="50" autocomplete="off" value="${esc(f.name)}" data-f="name"></label>
      <label class="sk-field"><span>${T.t('ui_spark_dob')}</span><input type="date" value="${esc(f.dob)}" data-f="dob"></label>
      <div class="sk-field"><span>${T.t('ui_spark_i_am')}</span><div class="sk-chips">${chip('male', f.male, T.t('ui_spark_man'))}${chip('female', !f.male, T.t('ui_spark_woman'))}</div></div>
      <div class="sk-field"><span>${T.t('ui_spark_interested')}</span><div class="sk-chips">${chip('men', f.men, T.t('ui_spark_men'))}${chip('women', f.women, T.t('ui_spark_women'))}</div></div>
      <label class="sk-field"><span>${T.t('ui_spark_about')}</span><textarea maxlength="500" rows="3" data-f="bio">${esc(f.bio)}</textarea></label>
      <p class="sk-err">${esc(f.err)}</p>
      <div class="sk-formacts">${edit ? `<button class="sk-btn sk-btn--line" data-cancel>${T.t('ui_common_cancel')}</button>` : ''}<button class="sk-btn" data-save>${edit ? T.t('ui_spark_save') : T.t('ui_spark_create_profile')}</button></div>
    </div></div>`);
    el.querySelectorAll('img[data-pic]').forEach((img) => img.addEventListener('error', () => { img.closest('.sk-ph').classList.add('is-broken'); }));
    el.querySelectorAll('[data-f]').forEach((n) => n.addEventListener('input', () => { f[n.dataset.f] = n.value; }));
    el.addEventListener('click', (e) => {
      const set = e.target.closest('[data-set]');
      if (set) {
        const k = set.dataset.set;
        if (k === 'male') f.male = true; else if (k === 'female') f.male = false; else f[k] = !f[k];
        T.render();
        return;
      }
      const un = e.target.closest('[data-un]');
      if (un) { f.photos.splice(Number(un.dataset.un), 1); T.render(); return; }
      if (e.target.closest('[data-add]')) { T.photoPicker((link) => { if (P.form === f && !f.photos.includes(link) && f.photos.length < 6) { f.photos.push(link); rerender(); } }); return; }
      if (e.target.closest('[data-cancel]')) { P.form = null; T.render(); return; }
      if (!e.target.closest('[data-save]') || f.busy) return;
      f.busy = true;
      T.rpc(APP, 'save', { name: f.name, dob: f.dob, male: f.male, men: f.men, women: f.women, bio: f.bio, photos: f.photos }).then((res) => {
        f.busy = false;
        if (P.form !== f) return;
        if (!res.ok) { f.err = why(res); rerender(); return; }
        const first = !P.me;
        P.me = res.data;
        P.form = null;
        if (first) { say(T.t('ui_spark_created')); loadDeck(); loadMatches(); } else say(T.t('ui_spark_saved'));
        rerender();
      });
    });
    return el;
  }

  T.views[APP] = () => {
    if (P.owner !== st.me.key) { Object.assign(P, { owner: st.me.key, me: null, block: null, loading: false, tab: 'deck', deck: null, at: 0, photo: 0, matches: null, sel: null, chat: null, draft: '', form: null }); }
    if (P.form) return formView();
    if (!P.me) {
      if (!P.block) start();
      const wait = T.h(`<div class="sk sk--wait"><div class="sk-wait"><div class="sk-logo">${ic('heart')}<span>Spark</span></div><p>${P.block ? esc(P.block) : T.t('ui_spark_app_loading')}</p>${P.block ? `<button class="sk-btn" data-retry>${T.t('ui_common_retry')}</button>` : ''}</div></div>`);
      const retry = wait.querySelector('[data-retry]');
      if (retry) retry.addEventListener('click', () => { P.block = null; T.render(); });
      return wait;
    }
    const unread = (P.matches || []).filter((m) => m.unread).length;
    const had = document.activeElement && document.activeElement.matches('.sk [data-in]');
    const el = T.h(`<div class="sk">
      <header class="sk-top"><div class="sk-logo">${ic('heart')}<span>Spark</span></div>
        <nav class="sk-tabs"><button class="${P.tab === 'deck' ? 'is-on' : ''}" data-tab="deck">${T.t('ui_spark_tab_deck')}</button><button class="${P.tab === 'matches' ? 'is-on' : ''}" data-tab="matches">${T.t('ui_spark_tab_matches')}${unread ? `<i>${unread}</i>` : ''}</button></nav>
        <button class="sk-mine" data-act="profile" title="${T.t('ui_spark_edit_profile')}">${face(P.me.photos[0], 34, P.me.name)}<b>${esc(P.me.name)}</b></button></header>
      <div class="sk-body">${P.tab === 'deck' ? deckHtml() : matchesHtml()}</div>
    </div>`);

    el.querySelectorAll('img[data-pic]').forEach((img) => img.addEventListener('error', () => img.remove()));
    const msgs = el.querySelector('[data-msgs]');
    if (msgs) requestAnimationFrame(() => { msgs.scrollTop = msgs.scrollHeight; });
    const input = el.querySelector('[data-in]');
    const send = () => {
      const text = P.draft.trim(), id = P.sel;
      if (!text || !id) return;
      T.rpc(APP, 'send', { id, text }).then((res) => {
        if (!res.ok) { say(why(res)); return; }
        P.draft = '';
        loadChat(id);
        loadMatches();
      });
    };
    if (input) {
      input.addEventListener('input', () => { P.draft = input.value; });
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter') send(); });
      if (had) requestAnimationFrame(() => { input.focus(); input.setSelectionRange(input.value.length, input.value.length); });
    }
    const swipe = (liked) => {
      const c = P.deck && P.deck[P.at];
      if (!c) return;
      const card = el.querySelector('[data-card]');
      if (card) card.classList.add(liked ? 'is-yes' : 'is-no');
      T.rpc(APP, 'swipe', { id: c.id, liked }).then((res) => {
        if (!res.ok) { say(why(res)); rerender(); return; }
        if (res.match) { say(T.t('ui_spark_match_with', { name: c.name })); loadMatches(); }
        P.at += 1; P.photo = 0;
        if (P.at >= P.deck.length) { P.deck = null; loadDeck(); }
        setTimeout(rerender, 180);
      });
    };
    el.addEventListener('click', (e) => {
      const tab = e.target.closest('[data-tab]');
      if (tab) { P.tab = tab.dataset.tab; if (P.tab === 'matches') loadMatches(); T.render(); return; }
      const ph = e.target.closest('[data-photo]');
      if (ph) { const c = P.deck[P.at]; P.photo = Math.max(0, Math.min(c.photos.length - 1, P.photo + Number(ph.dataset.photo))); T.render(); return; }
      const m = e.target.closest('[data-match]');
      if (m) { P.chat = null; P.draft = ''; loadChat(m.dataset.match); T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      if (a.dataset.act === 'yes') swipe(true);
      else if (a.dataset.act === 'no') swipe(false);
      else if (a.dataset.act === 'reload') { P.deck = null; loadDeck(); T.render(); }
      else if (a.dataset.act === 'send') send();
      else if (a.dataset.act === 'profile') { const m = P.me; P.form = Object.assign(blank(), { name: m.name || '', dob: m.dob || '', male: m.male !== false, men: !!m.men, women: !!m.women, bio: m.bio || '', photos: (m.photos || []).slice() }); T.render(); }
    });
    return el;
  };

  T.tick[APP] = () => {
    if (!P.me || P.form) return;
    loadMatches();
    if (P.tab === 'matches' && P.sel) loadChat(P.sel);
  };
})(window);
