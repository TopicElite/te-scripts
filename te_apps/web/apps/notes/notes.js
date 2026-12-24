(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'notes';
  const REASON_CODES = ['nophone', 'limit', 'gone', 'busy', 'error'];
  const N = { owner: null, list: null, sel: null, q: '', loading: false, error: '', timer: null, saving: false, again: false, confirm: null, seq: 0 };

  const why = (res) => { const r = res && res.reason; return T.t('ui_notes_err_' + (REASON_CODES.includes(r) ? r : 'error')); };
  const active = () => st.open && st.app === APP;
  const say = (text) => T.toast(T.t('ui_notes_title'), text, 'edit');
  const when = (ts) => {
    const d = new Date((Number(ts) || 0) * 1000);
    if (!ts || isNaN(d.getTime())) return '';
    return d.toDateString() === new Date().toDateString() ? T.date(d, { hour: '2-digit', minute: '2-digit' }) : T.date(d, { day: '2-digit', month: '2-digit', year: '2-digit' });
  };
  const preview = (n) => String(n.text || '').replace(/\s+/g, ' ').trim().slice(0, 70) || T.t('ui_notes_no_text');
  const current = () => (N.list || []).find((n) => n.key === N.sel) || null;

  const sync = () => {
    if (N.owner === st.me.key) return;
    N.owner = st.me.key;
    N.list = null; N.sel = null; N.q = ''; N.loading = false; N.error = ''; N.confirm = null;
  };

  const load = () => {
    if (N.loading) return;
    N.loading = true;
    T.rpc(APP, 'list').then((res) => {
      N.loading = false;
      if (!res.ok) { N.error = why(res); N.list = N.list || []; }
      else { N.error = ''; N.list = res.data.map((n) => Object.assign({ key: 'n' + n.id }, n)); if (!current()) N.sel = N.list.length ? N.list[0].key : null; }
      if (active()) T.render();
    });
  };

  const push = (note) => {
    if (N.saving) { N.again = true; return; }
    N.saving = true;
    T.rpc(APP, 'save', { id: note.id || null, title: note.title, text: note.text }).then((res) => {
      N.saving = false;
      if (res.ok) { note.id = res.id; note.ts = res.ts; note.dirty = N.again; }
      else if (res.reason !== 'busy') say(why(res));
      const mark = document.querySelector('.nt [data-state]');
      if (mark) mark.textContent = T.t(res.ok ? 'ui_notes_saved' : 'ui_notes_not_saved');
      if (N.again || res.reason === 'busy') { N.again = false; setTimeout(() => push(note), 300); }
    });
  };
  const queue = (note) => {
    note.dirty = true;
    clearTimeout(N.timer);
    N.timer = setTimeout(() => push(note), 700);
  };
  const flush = () => {
    clearTimeout(N.timer);
    const note = (N.list || []).find((n) => n.dirty);
    if (note) push(note);
  };

  T.views[APP] = () => {
    sync();
    if (!N.list && !N.loading) load();
    const list = N.list || [];
    const q = N.q.trim().toLowerCase();
    const shown = list.filter((n) => !q || (n.title + ' ' + n.text).toLowerCase().includes(q));
    const note = current();

    const el = T.h(`<div class="nt">
      <aside class="nt-side">
        <div class="nt-top"><div class="nt-title">${esc(T.t('ui_notes_title'))}</div><button class="nt-new" title="${esc(T.t('ui_notes_new'))}" data-act="new">${ic('edit')}</button></div>
        <label class="nt-search">${ic('search')}<input placeholder="${esc(T.t('ui_notes_search'))}" maxlength="40" value="${esc(N.q)}" data-q></label>
        <div class="nt-list" data-list>${N.error ? `<div class="nt-none">${esc(N.error)}</div>` : !N.list ? `<div class="nt-none">${esc(T.t('ui_notes_loading'))}</div>` : shown.map((n) => `<button class="nt-item ${n.key === N.sel ? 'is-on' : ''}" data-key="${esc(n.key)}"><b>${esc(n.title || T.t('ui_notes_new'))}</b><span><i>${esc(when(n.ts))}</i> ${esc(preview(n))}</span></button>`).join('') || `<div class="nt-none">${esc(T.t(q ? 'ui_notes_no_results' : 'ui_notes_empty'))}</div>`}</div>
        <div class="nt-count">${esc(T.t(list.length === 1 ? 'ui_notes_count_one' : 'ui_notes_count_other', { n: list.length }))}</div>
      </aside>
      <section class="nt-main">${note ? `
        <div class="nt-bar"><span data-state>${esc(T.t(note.id ? 'ui_notes_saved' : 'ui_notes_new_state'))}</span><div style="flex:1"></div><button class="nt-del" data-act="del">${ic('trash')}<span>${N.confirm === note.key ? esc(T.t('ui_notes_confirm_delete')) : ''}</span></button></div>
        <input class="nt-head" maxlength="50" placeholder="${esc(T.t('ui_notes_title_placeholder'))}" value="${esc(note.title)}" data-title>
        <textarea class="nt-text" maxlength="10000" placeholder="${esc(T.t('ui_notes_text_placeholder'))}" data-text>${esc(note.text)}</textarea>` : `<div class="nt-empty">${ic('edit')}<p>${esc(T.t('ui_notes_pick'))}</p><button class="nt-btn" data-act="new">${esc(T.t('ui_notes_new'))}</button></div>`}
      </section></div>`);

    el.addEventListener('input', (e) => {
      if (e.target.matches('[data-q]')) {
        N.q = e.target.value;
        const at = e.target.selectionStart;
        T.render();
        const again = document.querySelector('.nt [data-q]');
        if (again) { again.focus(); again.setSelectionRange(at, at); }
        return;
      }
      if (!note) return;
      if (e.target.matches('[data-title]')) note.title = e.target.value;
      else if (e.target.matches('[data-text]')) note.text = e.target.value;
      else return;
      const item = el.querySelector(`.nt-item[data-key="${note.key}"]`);
      if (item) { item.querySelector('b').textContent = note.title || T.t('ui_notes_new'); item.querySelector('span').lastChild.textContent = ' ' + preview(note); }
      el.querySelector('[data-state]').textContent = T.t('ui_notes_saving');
      queue(note);
    });
    el.addEventListener('click', (e) => {
      const item = e.target.closest('[data-key]');
      if (item) { flush(); N.sel = item.dataset.key; N.confirm = null; T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      if (a.dataset.act === 'new') {
        flush();
        N.seq += 1;
        const fresh = { key: 'x' + N.seq, id: null, title: '', text: '', ts: Math.floor(Date.now() / 1000) };
        N.list = [fresh].concat(list);
        N.sel = fresh.key;
        N.q = '';
        N.confirm = null;
        T.render();
        const head = document.querySelector('.nt [data-title]');
        if (head) head.focus();
      } else if (a.dataset.act === 'del' && note) {
        if (N.confirm !== note.key) { N.confirm = note.key; T.render(); return; }
        clearTimeout(N.timer);
        const drop = () => { N.list = N.list.filter((n) => n !== note); N.sel = N.list.length ? N.list[0].key : null; N.confirm = null; if (active()) T.render(); };
        if (!note.id) { drop(); return; }
        T.rpc(APP, 'remove', { id: note.id }).then((res) => { if (res.ok) drop(); else say(why(res)); });
      }
    });
    return el;
  };

  T.onOpen.push(() => { sync(); if (N.list && st.app !== APP) N.list = N.list.some((n) => n.dirty) ? N.list : null; });
})(window);
