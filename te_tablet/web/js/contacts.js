(function (global) {
  const T = global.Tablet, esc = T.esc, ic = T.ic;
  const APP = 'contacts';
  const L = T.loader(APP, 'list');
  const V = { sel: null, q: '' };
  const REASONS = ['number', 'name', 'email', 'exists', 'image', 'nophone'];
  const reasonText = (r) => T.t(REASONS.includes(r) ? 'ui_contacts_err_' + r : 'ui_contacts_err_failed');

  const fullName = (c) => `${c.firstname} ${c.lastname}`.trim() || c.number;
  const initials = (c) => ((c.firstname[0] || '') + (c.lastname[0] || '')).toUpperCase() || '#';
  const avatar = (c, cls) => `<span class="ct-av ${cls || ''}">${esc(initials(c))}${c.image ? `<img src="${esc(c.image)}" alt="" data-av>` : ''}</span>`;
  const guardImages = (root) => root.querySelectorAll('img[data-av], img[data-photo]').forEach((img) => img.addEventListener('error', () => img.remove()));

  T.photoPicker = (onPick) => photoPicker(onPick);

  function photoPicker(onPick) {
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_contacts_pick_photo'))}</b><span></span></div>
      <div class="sh-pad"><div class="ct-linkrow"><input class="sh-in sh-in--box" placeholder="${esc(T.t('ui_contacts_link_placeholder'))}" maxlength="500" autocomplete="off" spellcheck="false" data-link><button class="ct-linkbtn" data-uselink>${esc(T.t('ui_contacts_use_link'))}</button></div>
        <p class="ct-err" data-linkerr></p>
        <div class="ct-photos" data-grid><div class="ct-sub">${esc(T.t('ui_contacts_photos_loading'))}</div></div></div>`,
    (root, close) => {
      const grid = root.querySelector('[data-grid]');
      const input = root.querySelector('[data-link]'), err = root.querySelector('[data-linkerr]');
      const hosts = Array.isArray(T.st.photoHosts) ? T.st.photoHosts : [];
      const useLink = () => {
        const link = input.value.trim();
        let url = null;
        try { url = new URL(link); } catch (e) { url = null; }
        const host = url ? url.hostname.toLowerCase() : '';
        if (!url || url.protocol !== 'https:' || !hosts.some((h) => host === h || host.endsWith('.' + h))) { err.textContent = T.t('ui_contacts_link_host', { hosts: hosts.join(', ') || T.t('ui_contacts_link_hosts_any') }); return; }
        if (!/\.(png|jpe?g|webp|gif)$/i.test(url.pathname)) { err.textContent = T.t('ui_contacts_link_type'); return; }
        err.textContent = T.t('ui_contacts_link_checking');
        const probe = new Image();
        probe.onload = () => { onPick(link); close(); };
        probe.onerror = () => { err.textContent = T.t('ui_contacts_link_broken'); };
        probe.src = link;
      };
      root.querySelector('[data-uselink]').addEventListener('click', useLink);
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter') useLink(); });
      T.rpc(APP, 'photos').then((res) => {
        const list = res.ok && Array.isArray(res.data) ? res.data : [];
        grid.innerHTML = list.length ? list.map((link, i) => `<button class="ct-photo" data-i="${i}"><img src="${esc(link)}" alt="" data-photo></button>`).join('') : `<div class="ct-sub">${esc(T.t('ui_contacts_photos_none'))}</div>`;
        guardImages(grid);
        grid.addEventListener('click', (e) => {
          const b = e.target.closest('[data-i]');
          if (!b) return;
          onPick(list[Number(b.dataset.i)]);
          close();
        });
      });
    }, 'ct-sheet');
  }

  const sortKey = (c) => (c.lastname || c.firstname || '').toLocaleLowerCase();

  function editSheet(contact) {
    const isNew = !contact;
    const c = contact || { number: '', firstname: '', lastname: '', email: '', address: '', favourite: false, image: '' };
    let image = c.image || '';
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t(isNew ? 'ui_contacts_new' : 'ui_contacts_edit_title'))}</b><button class="sh-link" data-save style="font-weight:700">${esc(T.t('ui_contacts_done'))}</button></div>
      <div class="ct-pic"><span data-preview></span><div><button class="sh-link" data-pick>${esc(T.t('ui_contacts_pick_photo'))}</button><button class="sh-link sh-link--red" data-unpick>${esc(T.t('ui_contacts_remove_photo'))}</button></div></div>
      <div class="sh-row"><span>${esc(T.t('ui_contacts_firstname'))}</span><input class="sh-in" data-f="firstname" maxlength="50" value="${esc(c.firstname)}"></div>
      <div class="sh-row"><span>${esc(T.t('ui_contacts_lastname'))}</span><input class="sh-in" data-f="lastname" maxlength="50" value="${esc(c.lastname)}"></div>
      <div class="sh-row"><span>${esc(T.t('ui_contacts_phone'))}</span><input class="sh-in" data-f="number" maxlength="15" inputmode="numeric" value="${esc(c.number)}"></div>
      <div class="sh-row"><span>${esc(T.t('ui_contacts_email'))}</span><input class="sh-in" data-f="email" maxlength="50" placeholder="name@mail.example" value="${esc(c.email)}"></div>
      <div class="sh-row" style="border-bottom:none"><span>${esc(T.t('ui_contacts_address'))}</span><input class="sh-in" data-f="address" maxlength="50" value="${esc(c.address)}"></div>
      <p class="ct-err" data-err></p><div style="height:10px"></div>`,
    (root, close) => {
      const v = (f) => root.querySelector(`[data-f="${f}"]`).value.trim();
      const preview = () => {
        root.querySelector('[data-preview]').innerHTML = avatar({ firstname: v('firstname'), lastname: v('lastname'), image }, 'ct-av--lg');
        root.querySelector('[data-unpick]').style.display = image ? '' : 'none';
        guardImages(root);
      };
      preview();
      root.querySelector('[data-pick]').addEventListener('click', () => photoPicker((link) => { image = link; preview(); }));
      root.querySelector('[data-unpick]').addEventListener('click', () => { image = ''; preview(); });
      root.querySelector('[data-save]').addEventListener('click', () => {
        const args = { original: isNew ? undefined : c.number, number: v('number'), firstname: v('firstname'), lastname: v('lastname'), email: v('email'), address: v('address'), favourite: c.favourite, image };
        T.rpc(APP, 'save', args).then((res) => {
          if (!res.ok) { root.querySelector('[data-err]').textContent = reasonText(res.reason); return; }
          V.sel = res.number;
          close();
          L.refresh();
        });
      });
    }, 'ct-sheet');
  }

  T.views[APP] = () => {
    L.ensure(30000);
    if (!L.data) {
      if (L.failed) return T.h('<div class="ct" style="display:flex"></div>').appendChild(T.state(L.reason === 'nophone' ? `${esc(T.t('ui_contacts_nophone_1'))}<br>${esc(T.t('ui_contacts_nophone_2'))}` : esc(T.t('ui_contacts_load_failed')), L.retry)).parentNode;
      return T.h('<div class="ct" style="display:flex"></div>').appendChild(T.state(esc(T.t('ui_contacts_loading')))).parentNode;
    }
    const all = L.data.contacts;
    const q = V.q.toLowerCase();
    const list = all.filter((c) => !q || fullName(c).toLowerCase().includes(q) || c.number.includes(q) || c.email.toLowerCase().includes(q))
      .sort((a, b) => sortKey(a).localeCompare(sortKey(b)));
    const sel = all.find((c) => c.number === V.sel) || list[0] || null;
    const groups = {};
    list.forEach((c) => { const letter = (sortKey(c)[0] || '#').toUpperCase(); (groups[letter] = groups[letter] || []).push(c); });
    const favs = all.filter((c) => c.favourite);

    const el = T.h(`<div class="ct">
      <aside class="ct-side">
        <div class="ct-top"><div class="ct-title">${esc(T.t('ui_contacts_title'))}</div><button class="ct-plus" data-act="new" title="${esc(T.t('ui_contacts_new'))}">${ic('plus')}</button></div>
        <label class="ct-search">${ic('search')}<input placeholder="${esc(T.t('ui_contacts_search'))}" value="${esc(V.q)}" data-q></label>
        <div class="ct-sub ct-sync">${ic('repeat')}${esc(T.t('ui_contacts_synced'))}</div>
        <div class="ct-list">
          ${!q && favs.length ? `<div class="ct-favs">${favs.map((c) => `<button class="ct-fav" data-c="${esc(c.number)}">${avatar(c)}<span>${esc(c.firstname || c.lastname)}</span></button>`).join('')}</div>` : ''}
          ${Object.keys(groups).map((letter) => `<div class="ct-letter">${esc(letter)}</div>${groups[letter].map((c) => `<div class="ct-item ${sel && c.number === sel.number ? 'is-on' : ''}" data-c="${esc(c.number)}">${avatar(c, 'ct-av--sm')}<span>${esc(c.firstname)} <b>${esc(c.lastname)}</b></span>${c.email ? `<span class="ct-mailmark">${ic('mail')}</span>` : ''}</div>`).join('')}`).join('') || `<div class="ct-sub" style="padding:20px">${esc(T.t(all.length ? 'ui_contacts_no_match' : 'ui_contacts_empty'))}</div>`}
        </div>
      </aside>
      <section class="ct-main">${sel ? `
        <div class="ct-head"><button class="ct-link" data-act="edit">${esc(T.t('ui_contacts_edit'))}</button></div>
        <div class="ct-hero">${avatar(sel, 'ct-av--xl')}<div class="ct-name">${esc(fullName(sel))}</div>
          <div class="ct-actions"><button class="ct-act ${sel.favourite ? 'is-on' : ''}" data-act="fav">${ic('star')}<span>${esc(T.t('ui_contacts_favourite'))}</span></button><button class="ct-act" data-act="edit">${ic('edit')}<span>${esc(T.t('ui_contacts_edit'))}</span></button></div></div>
        <div class="ct-card">
          <div class="ct-field"><span>${esc(T.t('ui_contacts_phone'))}</span><b>${esc(sel.number)}</b></div>
          <div class="ct-field"><span>${esc(T.t('ui_contacts_email'))}</span>${sel.email ? `<b>${esc(sel.email)}</b>${T.appById('mail') ? `<button class="ct-link" data-act="mail" style="text-align:left">${esc(T.t('ui_contacts_write_mail'))}</button>` : ''}` : `<button class="ct-link" data-act="edit" style="text-align:left">${esc(T.t('ui_contacts_add_email'))}</button>`}</div>
          <div class="ct-field"><span>${esc(T.t('ui_contacts_address'))}</span><b>${esc(sel.address || '—')}</b></div>
        </div>
        <div class="ct-card"><button class="ct-row ct-red" data-act="del">${esc(T.t('ui_contacts_delete'))}</button></div>
        <p class="ct-note">${esc(T.t('ui_contacts_note'))}</p>` : `<div class="app-state"><div>${esc(T.t('ui_contacts_first_hint'))}</div></div>`}
      </section>
    </div>`);

    guardImages(el);

    el.addEventListener('input', (e) => {
      if (!e.target.matches('[data-q]')) return;
      V.q = e.target.value;
      const pos = e.target.selectionStart;
      T.render();
      const input = document.querySelector('.ct [data-q]');
      if (input) { input.focus(); input.setSelectionRange(pos, pos); }
    });
    el.addEventListener('click', (e) => {
      const c = e.target.closest('[data-c]');
      if (c) { V.sel = c.dataset.c; T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      if (a.dataset.act === 'new') editSheet(null);
      else if (!sel) return;
      else if (a.dataset.act === 'edit') editSheet(sel);
      else if (a.dataset.act === 'mail' && T.mailTo) T.mailTo(sel.email);
      else if (a.dataset.act === 'fav') {
        sel.favourite = !sel.favourite;
        T.render();
        T.rpc(APP, 'save', Object.assign({ original: sel.number }, sel));
      } else if (a.dataset.act === 'del') {
        T.modal(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_common_cancel'))}</button><b>${esc(T.t('ui_contacts_delete'))}</b><span></span></div>
          <div class="sh-pad"><p class="sh-text">${esc(T.t('ui_contacts_delete_text', { name: fullName(sel) }))}</p><button class="sh-link sh-link--red" data-ok style="font-weight:700">${esc(T.t('ui_contacts_delete_ok'))}</button></div>`,
        (root, close) => {
          root.querySelector('[data-ok]').addEventListener('click', () => {
            close();
            T.rpc(APP, 'remove', { number: sel.number }).then(() => { V.sel = null; L.refresh(); });
          });
        }, 'ct-sheet');
      }
    });
    return el;
  };
})(window);
