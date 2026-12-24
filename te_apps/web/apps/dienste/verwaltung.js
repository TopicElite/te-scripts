window.DiensteAdmin = function (D) {
  'use strict';

  const V = D.V, App = D.App, esc = D.esc, ic = D.ic, say = D.say, money = D.money, initials = D.initials;
  const CATS = () => ({ notiz: App.t('ui_services_cat_notiz'), lob: App.t('ui_services_cat_lob'), verwarnung: App.t('ui_services_cat_verwarnung'), ausbildung: App.t('ui_services_cat_ausbildung') });
  const C = { job: null, menu: null, staff: null, grades: [], candidates: null, settings: null, zones: null, akte: {}, akteSel: null, menuSel: null, draft: {} };

  const READS = new Set(['menu', 'employees', 'grades', 'candidates', 'settings', 'akte', 'zones']);
  const reset = (job) => Object.assign(C, { job, menu: null, staff: null, grades: [], candidates: null, settings: null, zones: null, akte: {}, akteSel: null, menuSel: null, draft: {} });
  const sync = () => { if (C.job !== V.job) reset(V.job); };
  const call = (op, ...args) => {
    const job = V.job;
    return D.rpc('admin', { job, op, args }).then((r) => {
      if (!r.ok && !READS.has(op)) D.fail(r);
      return r.ok && V.job === job ? r.data : null;
    });
  };
  const later = (fn, ms) => setTimeout(fn, ms || 900);
  const wide = App.device !== 'phone';
  // the server refuses these as well: a boss does not manage somebody of a higher rank
  const above = (p) => { const j = D.curJob(); return !!j && Number(p.grade) > Number(j.grade); };
  const isMe = (p) => !!(V.js && V.js.me && p.identifier === V.js.me);

  function sheet(html, onMount) {
    const scrim = document.createElement('div');
    scrim.className = 'ds-scrim';
    scrim.innerHTML = `<div class="ds-modal"><div class="sh">${html}</div></div>`;
    document.body.appendChild(scrim);
    requestAnimationFrame(() => requestAnimationFrame(() => scrim.classList.add('is-in')));
    const close = () => { scrim.classList.remove('is-in'); setTimeout(() => scrim.remove(), 180); };
    scrim.addEventListener('click', (e) => { if (e.target === scrim || e.target.closest('[data-close]')) close(); });
    if (onMount) onMount(scrim, close);
    return close;
  }

  const ask = (o) => new Promise((resolve) => {
    let answered = false;
    const rows = (o.rows || []).filter((r) => r && r[1] != null && r[1] !== '');
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${App.t('ui_common_cancel')}</button><b>${esc(o.title)}</b><span></span></div>
      <div class="sh-pad">${o.text ? `<p class="sh-text">${esc(o.text)}</p>` : ''}
      ${rows.length ? `<dl class="ds-kv">${rows.map((r) => `<dt>${esc(r[0])}</dt><dd>${esc(r[1])}</dd>`).join('')}</dl>` : ''}
      <button class="co-btn ds-block ${o.danger ? 'ds-danger' : ''}" data-ok>${esc(o.label || App.t('ui_common_confirm'))}</button></div>`,
    (box, close) => {
      box.querySelector('[data-ok]').addEventListener('click', () => { answered = true; close(); resolve(true); });
      box.addEventListener('click', (e) => { if (!answered && (e.target === box || e.target.closest('[data-close]'))) { answered = true; resolve(false); } });
    });
  });

  const loadStaff = () => call('employees').then((list) => { if (list) C.staff = Array.isArray(list) ? list : []; D.show(); });
  const loadMenu = () => call('menu').then((menu) => { C.menu = menu || C.menu; D.show(); });

  function load(key) {
    sync();
    const j = D.curJob();
    if (!wide || !j || !j.boss) return;
    if (key === 'over') { loadMenu(); loadStaff(); }
    else if (key === 'staff') { loadStaff(); call('grades').then((list) => { C.grades = Array.isArray(list) ? list : []; D.show(); }); }
    else if (key === 'akte') loadStaff();
    else if (key === 'hire') { C.candidates = null; call('candidates').then((list) => { C.candidates = Array.isArray(list) ? list : []; D.show(); }); }
    else if (key === 'menu') call('settings').then((set) => { C.settings = set || {}; D.show(); });
    else if (key === 'zones') { C.zones = null; App.post('zoneLabels').then((labels) => call('zones', labels && typeof labels === 'object' ? labels : {})).then((list) => { C.zones = Array.isArray(list) ? list : []; D.show(); }); }
  }

  function subs(j) {
    if (!wide || !j || !j.boss) return [];
    const list = [['staff', App.t('ui_services_sub_staff'), 'case'], ['hire', App.t('ui_services_hire'), 'plus'], ['akte', App.t('ui_services_sub_akte'), 'book']];
    if (j.menu) list.push(['menu', App.t('ui_services_sub_menu'), 'image']);
    if (j.crime) list.push(['zones', App.t('ui_services_sub_zones'), 'pin']);
    return list;
  }

  function overTile(j) {
    sync();
    if (!wide || !j.boss) return '';
    const logo = j.logo ? ` style="background-image:url(&quot;${esc(j.logo)}&quot;)"` : '';
    return `<div class="co-tile"><span class="co-sub">${App.t('ui_services_company_account')}</span><b class="co-big">${C.menu ? esc(money(C.menu.balance)) : '…'}</b><div class="co-tileacts"><button class="co-btn" data-adm="payin">${App.t('ui_services_deposit')}</button><button class="co-btn co-btn--line" data-adm="payout">${App.t('ui_services_withdraw')}</button></div></div>` +
      `<div class="co-tile ds-logotile"><span class="co-sub">${App.t('ui_services_company_logo')}</span><span class="ds-logoprev"${logo}>${j.logo ? '' : esc(initials(j.label || ''))}</span><span class="co-sub">${App.t('ui_services_logo_hint')}</span><button class="co-btn" data-adm="logo">${App.t('ui_services_logo_pick')}</button></div>`;
  }

  function overExtra(j) {
    if (!j.boss) return `<p class="co-fine">${App.t('ui_services_admin_boss_only')}</p>`;
    if (!wide) return `<p class="co-fine">${App.t('ui_services_admin_tablet_only')}</p>`;
    if (!C.staff) return '';
    const online = C.staff.filter((p) => p.online);
    return `<div class="co-card"><div class="co-card__h">${App.t('ui_services_present_now')}</div>${online.map((p) => `<div class="co-log"><span><span class="co-dot is-on"></span>${esc(p.name)}</span><span class="co-sub" style="margin-left:auto">${esc(p.grade_label || '')}</span></div>`).join('') || `<div class="co-sub">${App.t('ui_services_nobody_present')}</div>`}</div>`;
  }

  function paneStaff() {
    if (!C.staff) return `<div class="co-sub">${App.t('ui_services_staff_loading')}</div>`;
    if (!C.staff.length) return `<div class="co-card"><div class="co-sub">${App.t('ui_services_staff_empty')}</div></div>`;
    return `<div class="co-card co-card--flush"><table class="co-table ds-table"><thead><tr><th>${App.t('ui_services_col_name')}</th><th>${App.t('ui_services_rank')}</th><th>${App.t('ui_services_col_status')}</th><th>${App.t('ui_services_col_since')}</th><th>${App.t('ui_services_col_hours')}</th><th></th></tr></thead><tbody>${C.staff.map((p, i) => `<tr>
      <td><div class="co-who"><span class="co-av">${esc(initials(p.name))}</span>${esc(p.name)}${isMe(p) ? ` <span class="co-tag">${App.t('ui_services_you_tag')}</span>` : ''}</div></td>
      <td data-l="${App.t('ui_services_rank')}">${isMe(p) || above(p) || !C.grades.length ? esc(p.grade_label || '') : `<select class="co-in co-in--sm" data-grade="${i}">${C.grades.map((g) => `<option value="${Number(g.grade)}" ${Number(g.grade) === Number(p.grade) ? 'selected' : ''}>${esc(g.label)}</option>`).join('')}</select>`}</td>
      <td data-l="${App.t('ui_services_col_status')}"><span class="co-chip ${p.suspended ? 'co-chip--susp' : p.online ? 'co-chip--on' : ''}">${p.suspended ? App.t('ui_services_suspended') : p.online ? App.t('ui_services_present') : App.t('ui_services_absent')}</span></td>
      <td class="co-sub" data-l="${App.t('ui_services_col_since')}">${esc(D.day(p.joined_at_iso))}</td><td class="co-num" data-l="${App.t('ui_services_col_hours')}">${Number(p.total_duty_hours) || 0}</td>
      <td><div class="co-rowacts">${isMe(p) ? '' : `<button class="co-ib" title="${App.t('ui_services_bonus')}" data-do="bonus" data-i="${i}">${ic('coin')}</button>${above(p) ? '' : `<button class="co-ib" title="${p.suspended ? App.t('ui_services_unsuspend') : App.t('ui_services_suspend')}" data-do="suspend" data-i="${i}">${ic('lock')}</button><button class="co-ib" title="${App.t('ui_services_akte')}" data-do="akte" data-i="${i}">${ic('book')}</button><button class="co-ib co-ib--red" title="${App.t('ui_services_fire')}" data-do="fire" data-i="${i}">${ic('close')}</button>`}`}</div></td></tr>`).join('')}</tbody></table></div>`;
  }

  function paneHire() {
    if (!C.candidates) return `<div class="co-sub">${App.t('ui_services_hire_searching')}</div>`;
    return `<div class="co-card"><div class="co-card__h">${App.t('ui_services_hire_nearby')}<button class="co-link" data-adm="rescan" style="margin-left:auto">${App.t('ui_services_hire_rescan')}</button></div>
      ${C.candidates.map((p, i) => `<div class="co-hire"><span class="co-av">${esc(initials(p.name))}</span><div style="flex:1;min-width:0"><b>${esc(p.name)}</b></div><button class="co-btn" data-hire="${i}">${App.t('ui_services_hire')}</button></div>`).join('') || `<div class="co-sub">${App.t('ui_services_hire_none')}</div>`}
      <p class="co-fine">${App.t('ui_services_hire_note')}</p></div>`;
  }

  function paneAkte() {
    if (!C.staff) return `<div class="co-sub">${App.t('ui_services_staff_loading')}</div>`;
    const people = C.staff.filter((p) => !isMe(p) && !above(p));
    const sel = people.find((p) => p.identifier === C.akteSel) || people[0];
    if (!sel) return `<div class="co-card"><div class="co-sub">${App.t('ui_services_staff_empty')}</div></div>`;
    const entries = C.akte[sel.identifier];
    if (!entries) call('akte', sel.identifier).then((list) => { C.akte[sel.identifier] = Array.isArray(list) ? list : []; D.show(); });
    return `<label class="co-switch ds-pick ds-narrow"><span class="co-sub">${App.t('ui_services_akte_person')}</span><select class="co-in" data-akteperson>${people.map((p) => `<option value="${esc(p.identifier)}" ${p.identifier === sel.identifier ? 'selected' : ''}>${esc(p.name)}</option>`).join('')}</select></label>
      <div class="co-split"><div class="co-card co-card--flush co-pick ds-wide">${people.map((p) => `<button class="${p.identifier === sel.identifier ? 'is-on' : ''}" data-person="${esc(p.identifier)}"><span class="co-av">${esc(initials(p.name))}</span>${esc(p.name)}</button>`).join('')}</div>
      <div class="co-card"><div class="co-card__h ds-akteh">${esc(sel.name)} <span class="co-sub">${esc(sel.grade_label || '')}</span><label class="co-since">${App.t('ui_services_hired_on')} <input type="date" class="co-in co-in--sm" data-hiredate="${esc(sel.identifier)}" value="${esc(sel.joined_at_iso || '')}"></label></div>
        ${entries ? (entries.map((e) => `<div class="co-entry"><span class="co-sub"><span class="co-cat co-cat--${esc(e.cat)}">${esc(CATS()[e.cat] || App.t('ui_services_cat_entry'))}</span>${esc(D.stamp(e.created_at))} · ${esc(e.author_name || '')}<button class="co-link co-link--red" data-delakte="${esc(e.id)}" data-who="${esc(sel.identifier)}">${App.t('ui_services_delete')}</button></span><div>${esc(e.text)}</div></div>`).join('') || `<div class="co-sub" style="padding:8px 0">${App.t('ui_services_akte_empty')}</div>`) : `<div class="co-sub">${App.t('ui_services_akte_loading')}</div>`}
        <div class="co-row" style="margin-top:12px"><select class="co-in" data-draft="cat">${Object.entries(CATS()).map(([k, label]) => `<option value="${k}" ${C.draft.cat === k ? 'selected' : ''}>${esc(label)}</option>`).join('')}</select></div>
        <textarea class="co-ta" maxlength="500" placeholder="${App.t('ui_services_akte_new')}" data-draft="text">${esc(C.draft.text || '')}</textarea><button class="co-btn" data-adm="addakte" data-person="${esc(sel.identifier)}">${App.t('ui_services_akte_save')}</button></div></div>`;
  }

  const menuPages = () => {
    const set = C.settings || {};
    if (Array.isArray(set.menupages) && set.menupages.length) return set.menupages.slice();
    return set.menulink ? [set.menulink] : [];
  };
  const menuMax = () => (C.settings && Number(C.settings.maxpages)) || 10;
  const saveMenuPages = (pages, text) => {
    call('saveMenu', pages);
    C.settings = Object.assign({}, C.settings, { menupages: pages, menulink: pages[0] || '' });
    if (text) say(text);
    D.render();
  };

  function paneMenu() {
    if (!C.settings) return `<div class="co-sub">${App.t('ui_services_menu_loading')}</div>`;
    const pages = menuPages(), max = menuMax();
    if (C.menuSel == null || C.menuSel >= pages.length) C.menuSel = Math.max(0, pages.length - 1);
    const sel = pages[C.menuSel], full = pages.length >= max;
    const list = pages.map((url, i) => `<div class="co-mpage ${i === C.menuSel ? 'is-on' : ''}" data-mpage="${i}">
        <img class="co-mpage__img" src="${esc(url)}" alt=""><div class="co-mpage__t"><b>${App.t('ui_services_menu_page', { n: i + 1 })}</b><span class="co-sub co-trunc">${esc(url)}</span></div>
        <div class="co-rowacts"><button class="co-ib" title="${App.t('ui_services_move_up')}" data-mmove="${i}" data-dir="-1" ${i === 0 ? 'disabled' : ''}>${ic('up')}</button><button class="co-ib" title="${App.t('ui_services_move_down')}" data-mmove="${i}" data-dir="1" ${i === pages.length - 1 ? 'disabled' : ''}>${ic('down')}</button><button class="co-ib co-ib--red" title="${App.t('ui_services_menu_remove')}" data-mdel="${i}">${ic('trash')}</button></div></div>`).join('');
    return `<div class="co-split ds-menusplit"><div class="co-card" style="min-width:0"><div class="co-card__h">${App.t('ui_services_menu_pages')} <span class="co-sub">${App.t('ui_services_menu_count', { n: pages.length, max })}</span></div>
        <p class="co-fine" style="margin:0 0 12px">${App.t('ui_services_menu_hint')}</p>
        ${pages.length ? `<div class="co-mpages">${list}</div>` : `<div class="co-sub" style="padding:4px 0 12px">${App.t('ui_services_menu_none')}</div>`}
        ${full ? `<div class="co-sub">${App.t('ui_services_menu_full', { max })}</div>` : `<div class="co-field" style="margin-top:12px"><span class="co-sub">${App.t('ui_services_menu_link', { n: pages.length + 1 })}</span><input class="co-in" maxlength="300" placeholder="https://…" data-draft="menuurl" value="${esc(C.draft.menuurl || '')}"></div>
        <div class="co-row"><span class="co-sub" data-menustate></span><button class="co-btn" data-adm="menuup">${App.t('ui_services_menu_add')}</button></div>`}</div>
      <div class="co-card"><div class="co-card__h">${sel ? App.t('ui_services_menu_page', { n: C.menuSel + 1 }) : App.t('ui_services_preview')}</div>${sel ? `<img class="co-menuimg" src="${esc(sel)}" alt="">` : `<div class="co-sub">${App.t('ui_services_menu_no_page')}</div>`}</div></div>`;
  }

  function paneZones() {
    if (!C.zones) return `<div class="co-sub">${App.t('ui_services_zones_loading')}</div>`;
    if (!C.zones.length) return `<div class="co-card"><div class="co-sub">${App.t('ui_services_zones_empty')}</div></div>`;
    return `<div class="co-card co-card--flush"><table class="co-table ds-table"><thead><tr><th>${App.t('ui_services_zone')}</th><th>${App.t('ui_services_shared_with')}</th><th>${App.t('ui_services_last_sale')}</th><th>${App.t('ui_services_till')}</th></tr></thead><tbody>${C.zones.map((z) => `<tr>
      <td><b>${esc(z.label || '')}</b></td><td data-l="${App.t('ui_services_shared_with')}">${esc(z.sharedwith && z.sharedwith !== '—' ? z.sharedwith : App.t('ui_services_nobody'))}</td><td class="co-sub" data-l="${App.t('ui_services_last_sale')}">${esc(z.lastsell || '')}</td><td class="co-num" data-l="${App.t('ui_services_till')}">${esc(money(z.money))}</td></tr>`).join('')}</tbody></table></div>`;
  }

  function pane(key) {
    sync();
    return ({ staff: paneStaff, hire: paneHire, akte: paneAkte, menu: paneMenu, zones: paneZones }[key] || (() => ''))();
  }

  function bonusSheet(person) {
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${App.t('ui_common_cancel')}</button><b>${App.t('ui_services_bonus_title')}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${esc(App.t('ui_services_bonus_text', { name: person.name }))}</p>
      <input class="sh-in sh-in--box" placeholder="${App.t('ui_services_amount_placeholder')}" inputmode="numeric" maxlength="9" data-f="amount">
      <p class="ds-err" data-err></p><button class="co-btn ds-block" data-ok>${App.t('ui_services_pay_out')}</button></div>`,
    (box, close) => {
      box.querySelector('[data-ok]').addEventListener('click', () => {
        const amount = parseInt(box.querySelector('[data-f="amount"]').value, 10);
        if (!(amount > 0)) { box.querySelector('[data-err]').textContent = App.t('ui_services_amount_missing'); return; }
        close();
        ask({ title: App.t('ui_services_bonus_title'), text: App.t('ui_services_bonus_confirm', { name: person.name }), rows: [[App.t('ui_services_row_to'), person.name], [App.t('ui_services_amount'), money(amount)]], label: App.t('ui_services_pay_out') }).then((yes) => {
          if (yes) call('bonus', person.identifier, amount).then((ok) => { if (ok) { say(App.t('ui_services_bonus_done', { name: person.name })); loadMenu(); } });
        });
      });
    });
  }

  function moneySheet(out) {
    let bank = false;
    sheet(`<div class="sh-head"><button class="sh-link" data-close>${App.t('ui_common_cancel')}</button><b>${out ? App.t('ui_services_withdraw_title') : App.t('ui_services_deposit_title')}</b><span></span></div>
      <div class="sh-pad"><p class="sh-text">${out ? App.t('ui_services_withdraw_where') : App.t('ui_services_deposit_where')}</p>
      <div class="co-seg"><button class="is-on" data-src="cash">${App.t('ui_services_cash')}</button><button data-src="bank">${App.t('ui_services_my_bank')}</button></div>
      <input class="sh-in sh-in--box" placeholder="${App.t('ui_services_amount_placeholder')}" inputmode="numeric" maxlength="9" data-f="amount">
      <p class="ds-err" data-err></p><button class="co-btn ds-block" data-ok>${out ? App.t('ui_services_withdraw') : App.t('ui_services_deposit')}</button></div>`,
    (box, close) => {
      const options = Array.from(box.querySelectorAll('[data-src]'));
      options.forEach((b) => b.addEventListener('click', () => { bank = b.dataset.src === 'bank'; options.forEach((x) => x.classList.toggle('is-on', x === b)); }));
      box.querySelector('[data-ok]').addEventListener('click', () => {
        const amount = parseInt(box.querySelector('[data-f="amount"]').value, 10);
        if (!(amount > 0)) { box.querySelector('[data-err]').textContent = App.t('ui_services_amount_missing'); return; }
        close();
        ask({
          title: out ? App.t('ui_services_withdraw_title') : App.t('ui_services_deposit_title'),
          text: App.t(out ? (bank ? 'ui_services_withdraw_to_bank' : 'ui_services_withdraw_to_cash') : (bank ? 'ui_services_deposit_from_bank' : 'ui_services_deposit_from_cash')),
          rows: [[out ? App.t('ui_services_row_into') : App.t('ui_services_row_from'), bank ? App.t('ui_services_my_bank') : App.t('ui_services_cash')], [App.t('ui_services_amount'), money(amount)]],
          label: out ? App.t('ui_services_withdraw') : App.t('ui_services_deposit'),
        }).then((yes) => { if (yes) { call(out ? 'withdraw' : 'deposit', amount, bank); later(loadMenu, 1200); } });
      });
    });
  }

  function click(e) {
    const t = e.target;
    const del = t.closest('[data-delakte]');
    if (del) {
      const who = del.dataset.who, id = del.dataset.delakte, owner = (C.staff || []).find((p) => p.identifier === who);
      ask({ title: App.t('ui_services_akte_delete_title'), text: owner ? App.t('ui_services_akte_delete_text_of', { name: owner.name }) : App.t('ui_services_akte_delete_text'), label: App.t('ui_services_delete'), danger: true }).then((yes) => {
        if (!yes) return;
        call('delAkte', Number(id) || id);
        C.akte[who] = (C.akte[who] || []).filter((x) => String(x.id) !== String(id));
        D.render();
      });
      return true;
    }
    const mmove = t.closest('[data-mmove]');
    if (mmove) {
      if (mmove.disabled) return true;
      const pages = menuPages(), i = Number(mmove.dataset.mmove), k = i + Number(mmove.dataset.dir);
      if (k < 0 || k >= pages.length) return true;
      [pages[i], pages[k]] = [pages[k], pages[i]];
      C.menuSel = k;
      saveMenuPages(pages);
      return true;
    }
    const mdel = t.closest('[data-mdel]');
    if (mdel) {
      const i = Number(mdel.dataset.mdel);
      ask({ title: App.t('ui_services_menu_remove'), text: App.t('ui_services_menu_remove_text', { n: i + 1 }), label: App.t('ui_services_remove'), danger: true }).then((yes) => {
        if (!yes) return;
        const pages = menuPages();
        pages.splice(i, 1);
        if (C.menuSel >= pages.length) C.menuSel = Math.max(0, pages.length - 1);
        saveMenuPages(pages, pages.length ? App.t('ui_services_menu_removed') : App.t('ui_services_menu_deleted'));
      });
      return true;
    }
    const mpage = t.closest('[data-mpage]');
    if (mpage) { C.menuSel = Number(mpage.dataset.mpage); D.render(); return true; }
    const person = t.closest('.co-pick [data-person]');
    if (person) { C.akteSel = person.dataset.person; C.draft.text = ''; D.render(); return true; }
    const hire = t.closest('[data-hire]');
    if (hire) {
      const p = (C.candidates || [])[Number(hire.dataset.hire)];
      if (p) ask({ title: App.t('ui_services_hire_title'), text: App.t('ui_services_hire_text', { name: p.name }), label: App.t('ui_services_send_request') }).then((yes) => { if (yes) { call('hire', p.identifier).then((ok) => { if (ok) { say(App.t('ui_services_hire_asked', { name: p.name })); later(loadStaff, 8000); } }); } });
      return true;
    }
    const row = t.closest('[data-do]');
    if (row) {
      const p = (C.staff || [])[Number(row.dataset.i)];
      if (!p) return true;
      if (row.dataset.do === 'bonus') bonusSheet(p);
      else if (row.dataset.do === 'akte') { C.akteSel = p.identifier; D.goSub('akte'); }
      else if (row.dataset.do === 'suspend') {
        ask(p.suspended
          ? { title: App.t('ui_services_unsuspend'), text: App.t('ui_services_unsuspend_text', { name: p.name }), label: App.t('ui_services_lift') }
          : { title: App.t('ui_services_suspend_title'), text: App.t('ui_services_suspend_text', { name: p.name }), label: App.t('ui_services_suspend'), danger: true })
          .then((yes) => { if (yes) call('suspend', p.identifier, !p.suspended).then(loadStaff); });
      } else if (row.dataset.do === 'fire') {
        ask({ title: App.t('ui_services_fire_title'), text: App.t('ui_services_fire_text', { name: p.name }), rows: [[App.t('ui_services_rank'), p.grade_label || '']], label: App.t('ui_services_fire'), danger: true })
          .then((yes) => { if (yes) { call('fire', p.identifier); later(loadStaff); } });
      }
      return true;
    }
    const a = t.closest('[data-adm]');
    if (!a || a.disabled) return false;
    switch (a.dataset.adm) {
      case 'payin': moneySheet(false); break;
      case 'payout': moneySheet(true); break;
      case 'rescan': load('hire'); D.render(); break;
      case 'logo': {
        const job = V.job;
        const opened = App.photo((link) => {
          D.rpc('logo', { job, url: link }).then((r) => {
            if (!r.ok) { say(r.why === 'denied' ? App.t('ui_services_logo_denied') : App.t('ui_services_logo_failed')); return; }
            say(App.t('ui_services_logo_saved'));
            D.refresh();
          });
        });
        if (!opened) say(App.t('ui_services_gallery_tablet_only'));
        break;
      }
      case 'addakte': {
        const text = String(C.draft.text || '').trim(), cat = C.draft.cat || 'notiz', id = a.dataset.person;
        if (!text) break;
        call('addAkte', id, cat, text).then((res) => { if (res && res.entry) { (C.akte[id] = C.akte[id] || []).unshift(res.entry); C.draft.text = ''; D.render(); } });
        break;
      }
      case 'menuup': {
        const url = String(C.draft.menuurl || '').trim();
        if (!/^https?:\/\//i.test(url)) { say(App.t('ui_services_link_https')); break; }
        if (menuPages().length >= menuMax()) break;
        const ext = (url.split('?')[0].split('.').pop() || 'png').toLowerCase();
        const filename = `menucard_${V.job}_${Date.now()}.${['jpg', 'jpeg', 'png', 'webp'].includes(ext) ? ext : 'png'}`;
        a.disabled = true;
        const note = document.querySelector('[data-menustate]');
        if (note) note.textContent = App.t('ui_services_uploading');
        call('uploadMenu', url, filename).then((res) => {
          if (res && res.url) {
            const pages = menuPages();
            if (pages.length >= menuMax()) { D.render(); return; }
            pages.push(res.url);
            C.menuSel = pages.length - 1;
            C.draft.menuurl = '';
            saveMenuPages(pages, pages.length > 1 ? App.t('ui_services_menu_page_added', { n: pages.length }) : App.t('ui_services_menu_saved'));
            return;
          }
          D.render();
        });
        break;
      }
      default: break;
    }
    return true;
  }

  function change(e) {
    const t = e.target;
    if (t.matches('[data-grade]')) {
      const p = (C.staff || [])[Number(t.dataset.grade)], grade = Number(t.value), to = C.grades.find((g) => Number(g.grade) === grade);
      if (!p || Number(p.grade) === grade) return true;
      ask({ title: App.t('ui_services_grade_title'), text: App.t('ui_services_grade_text', { name: p.name }), rows: [[App.t('ui_services_before'), p.grade_label || ''], [App.t('ui_services_new'), to ? to.label : String(grade)]], label: App.t('ui_services_grade_title') })
        .then((yes) => { if (yes) { call('setGrade', p.identifier, grade); later(loadStaff); } else D.render(); });
      return true;
    }
    if (t.matches('[data-hiredate]')) {
      if (/^\d{4}-\d{2}-\d{2}$/.test(t.value)) { call('hireDate', t.dataset.hiredate, t.value); say(App.t('ui_services_hire_date_saved')); later(loadStaff); }
      return true;
    }
    if (t.matches('[data-akteperson]')) { C.akteSel = t.value; C.draft.text = ''; D.render(); return true; }
    if (t.matches('[data-draft]')) { C.draft[t.dataset.draft] = t.value; return true; }
    return false;
  }

  function input(e) {
    if (!e.target.matches('[data-draft]')) return false;
    C.draft[e.target.dataset.draft] = e.target.value;
    return true;
  }

  return { subs, load, pane, overTile, overExtra, click, change, input, ask };
};
