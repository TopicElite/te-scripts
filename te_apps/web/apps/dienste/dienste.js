(function () {
  'use strict';

  const App = window.App, esc = App.esc, APP = 'dienste';
  const root = document.getElementById('app');
  const V = { tab: 'firms', jobTab: 'over', firms: null, inbox: [], number: null, chats: null, js: null, job: null, members: null, inboxRows: null, chat: null, target: null, rows: [], info: null, staff: false, place: false, q: '' };
  const WHY = ['flight', 'signal', 'wait', 'company', 'empty', 'unreachable', 'busy', 'busy_self', 'nophone', 'none', 'denied', 'error', 'suspended', 'noduty', 'noshop', 'deskduty', 'wrongjob', 'auto', 'rank', 'member', 'funds', 'amount', 'absent', 'far', 'hasjob', 'asked', 'link'];
  const SUBS = () => [['over', App.t('ui_services_sub_over')], ['team', App.t('ui_services_sub_team')], ['inbox', App.t('ui_services_sub_inbox')]];
  const PATHS = {
    case: '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V4h6v3M3 12h18"/>',
    firms: '<path d="M4 20V9l8-5 8 5v11"/><path d="M9 20v-6h6v6"/>',
    chats: '<path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12Z"/>',
    job: '<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 4-6 8-6s8 2 8 6"/>',
    over: '<rect x="3" y="3" width="8" height="8" rx="1.5"/><rect x="13" y="3" width="8" height="8" rx="1.5"/><rect x="3" y="13" width="8" height="8" rx="1.5"/><rect x="13" y="13" width="8" height="8" rx="1.5"/>',
    team: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c0-3.5 3-5.5 6.5-5.5s6.5 2 6.5 5.5"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18 14.8c2 .7 3.5 2.4 3.5 5.2"/>',
    inbox: '<path d="M3 13l3-8h12l3 8v6H3z"/><path d="M3 13h5l1 3h6l1-3h5"/>',
    trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6"/>',
    leave: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5M21 12H9"/>',
    phone: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2Z"/>',
    back: '<path d="M15 5l-7 7 7 7"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>',
    pin: '<path d="M12 21s-6-5.5-6-10.5a6 6 0 0 1 12 0C18 15.5 12 21 12 21Z"/><circle cx="12" cy="10.5" r="2.2"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    book: '<path d="M4 4h6a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4Z"/><path d="M20 4h-4a3 3 0 0 0-3 3v13a2 2 0 0 1 2-2h5Z"/>',
    image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/>',
    coin: '<circle cx="12" cy="12" r="8.5"/><path d="M14.5 9.2c-.5-.8-1.4-1.2-2.5-1.2-1.6 0-2.7.8-2.7 2s1.1 1.7 2.7 2 2.7.8 2.7 2-1.1 2-2.7 2c-1.2 0-2.1-.4-2.6-1.2M12 6.5v11"/>',
    lock: '<rect x="5" y="11" width="14" height="9" rx="1.5"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
    close: '<path d="M6 6l12 12M18 6L6 18"/>',
    up: '<path d="M6 15l6-6 6 6"/>',
    down: '<path d="M6 9l6 6 6-6"/>',
    trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>',
  };
  const ic = (name) => `<svg viewBox="0 0 24 24">${PATHS[name] || ''}</svg>`;
  const rpc = (op, args) => App.rpc(APP, op, args);
  const say = (text) => App.toast(App.t('ui_services_title'), text);
  // The server sends Unix seconds; the page shows them in the player's time zone.
  const DAY = { day: '2-digit', month: '2-digit', year: 'numeric' }, CLOCK = { hour: '2-digit', minute: '2-digit' };
  const at = (ts, opts) => (Number(ts) > 0 ? App.date(new Date(Number(ts) * 1000), opts) : '');
  const stamp = (ts) => at(ts, Object.assign({}, DAY, CLOCK));
  const day = (iso) => (iso ? App.date(new Date(iso + 'T12:00:00'), DAY) : '');
  const short = (ts) => (at(ts, DAY) === at(Date.now() / 1000, DAY) ? at(ts, CLOCK) : at(ts, { day: '2-digit', month: '2-digit' }));
  const fail = (r) => say(App.t('ui_services_why_' + (WHY.indexOf(r && r.why) >= 0 ? r.why : 'error')));
  const money = App.money;
  const firm = (job) => (V.firms || []).find((f) => f.job === job) || null;
  const curJob = () => (V.js ? V.js.jobs.find((j) => j.name === V.job) || V.js.jobs[0] || null : null);
  const inChat = () => !!(V.chat || V.target);
  const initials = (name) => (/^[A-Za-zÄÖÜäöü]/.test(String(name || '')) ? String(name).split(' ').map((x) => x[0] || '').join('').slice(0, 2).toUpperCase() : '#');
  const logo = (f, round) => (f && f.icon
    ? `<span class="co-av ds-logo${round ? '' : ' ds-logo--sq'}"><img src="${esc(f.icon)}" alt="${esc(initials(f.name))}"></span>`
    : `<span class="co-av${round ? '' : ' ds-logo--sq'}">${esc(initials(f && f.name))}</span>`);

  // A logo that does not load gives way to the initials; `error` does not bubble, so it is caught on the way down.
  root.addEventListener('error', (e) => {
    const box = e.target.closest && e.target.closest('.ds-logo');
    if (!box) return;
    box.classList.remove('ds-logo');
    box.textContent = e.target.alt;
  }, true);

  const load = () => rpc('list').then((r) => {
    if (!r.ok) { V.firms = []; return; }
    V.firms = r.firms; V.inbox = r.inbox; V.number = r.number;
  });
  const loadChats = () => rpc('chats').then((r) => { V.chats = r.ok ? r.rows : []; });
  const loadJob = () => rpc('job').then((r) => {
    V.js = r.ok && r.state ? r.state : { jobs: [] };
    if (!V.js.jobs.some((j) => j.name === V.job)) V.job = (V.js.jobs.find((j) => j.active) || V.js.jobs[0] || {}).name || null;
  });
  const loadMembers = () => {
    const job = V.job;
    if (!job) { V.members = []; return Promise.resolve(); }
    return rpc('members', { job }).then((r) => { if (V.job === job) V.members = r.ok ? r.rows : []; });
  };
  const loadInbox = () => {
    const job = V.job;
    if (!job || V.inbox.indexOf(job) < 0) { V.inboxRows = []; return Promise.resolve(); }
    return rpc('chats', { company: job }).then((r) => { if (V.job === job) V.inboxRows = r.ok ? r.rows : []; });
  };
  const typing = () => { const f = document.activeElement; return !!(f && f.matches && f.matches('.co-main input, .co-main textarea, .co-main select')); };
  const show = () => { if (!inChat() && !typing()) render(); };
  const D = { V, App, esc, ic, stamp, day, rpc, say, fail, money, initials, curJob, show, render: () => render(), refresh: () => { load(); enterJob(); }, goSub: (key) => { V.tab = 'job'; V.jobTab = key; render(); enterJob(); } };
  const ADM = window.DiensteAdmin(D);
  const subsFor = (j) => SUBS().concat(ADM.subs(j));
  const loadSub = () => {
    if (!subsFor(curJob()).some((x) => x[0] === V.jobTab)) V.jobTab = 'over';
    if (V.jobTab === 'team') return loadMembers();
    if (V.jobTab === 'inbox') return loadInbox();
    ADM.load(V.jobTab);
    return Promise.resolve();
  };
  const enterJob = () => loadJob().then(() => { show(); return loadSub(); }).then(show);
  const bottom = () => { const box = root.querySelector('.ds-chat'); if (box) box.scrollTop = box.scrollHeight; };
  const openChat = (id) => {
    V.chat = id; V.target = null; V.rows = []; V.info = null; V.place = false; render();
    rpc('messages', { chat: id }).then((r) => { if (r.ok && V.chat === id) { V.rows = r.rows; V.info = r.chat; V.staff = r.staff; render(); bottom(); } });
  };

  function side() {
    const on = (tab, jobTab) => (V.tab === tab && (!jobTab || V.jobTab === jobTab) ? 'is-on' : '');
    return `<aside class="co-side">
      <div class="co-job"><span class="co-jobic">${ic('case')}</span><div style="min-width:0"><b class="co-trunc">${App.t('ui_services_title')}</b><span class="co-sub">${V.number ? esc(App.number(V.number)) : App.t('ui_services_side_sub')}</span></div></div>
      <nav class="co-nav">
        <button class="${on('firms')}" data-act="tab" data-t="firms">${ic('firms')}${App.t('ui_services_nav_firms')}</button>
        <button class="${on('chats')}" data-act="tab" data-t="chats">${ic('chats')}${App.t('ui_services_nav_chats')}</button>
        <button class="ds-narrow ${on('job')}" data-act="tab" data-t="job">${ic('job')}${App.t('ui_services_nav_job')}</button>
        <span class="co-sub ds-wide ds-navh">${App.t('ui_services_nav_job')}</span>
        ${subsFor(curJob()).map((x) => `<button class="ds-wide ${on('job', x[0])}" data-act="job" data-t="${x[0]}">${ic(x[2] || x[0])}${x[1]}</button>`).join('')}
      </nav>
    </aside>`;
  }

  function firmsPane() {
    const search = `<label class="ds-search">${ic('search')}<input data-in="q" value="${esc(V.q)}" placeholder="${App.t('ui_services_firms_search')}" maxlength="40" autocomplete="off"></label>`;
    if (!V.firms) return `${search}<div class="co-sub">${App.t('ui_services_firms_loading')}</div>`;
    if (!V.firms.length) return `${search}<div class="co-card"><div class="co-sub">${App.t('ui_services_firms_empty')}</div></div>`;
    return `${search}<div class="ds-firms" id="firms">${V.firms.map((f) => `<div class="co-card ds-firm" data-name="${esc((f.name + ' ' + (f.place || '')).toLowerCase())}">${logo(f)}
      <div class="ds-firm__main"><b class="co-trunc">${esc(f.name)}</b><span class="co-sub co-trunc">${esc(f.place || '')}</span></div>
      <span class="co-chip ${f.open ? 'co-chip--on' : ''}">${f.open ? App.t('ui_services_open') : App.t('ui_services_closed')}</span>
      <span class="co-rowacts">${f.call ? `<button class="co-ib" data-act="call" data-j="${esc(f.job)}" title="${esc(App.t('ui_services_call_name', { name: f.name }))}">${ic('phone')}</button>` : ''}${f.message ? `<button class="co-ib" data-act="write" data-j="${esc(f.job)}" title="${esc(App.t('ui_services_write_name', { name: f.name }))}">${ic('chats')}</button>` : ''}</span></div>`).join('')}</div>`;
  }

  const chatRow = (c, who, round) => `<button data-act="open" data-id="${Number(c.id)}">${logo(who, round)}<span class="ds-firm__main"><b class="co-trunc">${esc(who.name)}</b><span class="co-sub co-trunc">${esc(c.last || '')}</span></span><span class="co-sub">${esc(short(c.at))}</span></button>`;

  function chatsPane() {
    if (!V.chats) return `<div class="co-sub">${App.t('ui_services_chats_loading')}</div>`;
    if (!V.chats.length) return `<div class="co-card"><div class="co-card__h">${App.t('ui_services_chats_empty_title')}</div><div class="co-sub">${App.t('ui_services_chats_empty_text')}</div></div>`;
    return `<div class="co-card co-card--flush co-pick">${V.chats.map((c) => chatRow(c, firm(c.company) || { name: c.company })).join('')}</div>`;
  }

  function overPane(j) {
    const duty = j.autoDuty
      ? `<div class="co-duty ds-duty ds-static ${j.active ? 'is-on' : ''}"><i></i>${App.t('ui_services_duty_auto')}<span class="co-sub">${j.active ? App.t('ui_services_duty_auto_on') : App.t('ui_services_duty_auto_off')}</span></div>`
      : `<button class="co-duty ds-duty ${j.duty ? 'is-on' : ''}" data-act="duty"><i></i>${j.duty ? App.t('ui_services_on_duty') : App.t('ui_services_off_duty')}<span class="co-sub">${j.duty ? App.t('ui_services_duty_tap_off') : j.active ? App.t('ui_services_duty_tap_on') : App.t('ui_services_duty_tap_switch')}</span></button>`;
    const tiles = [
      ADM.overTile(j),
      `<div class="co-tile"><span class="co-sub">${App.t('ui_services_your_rank')}</span><b class="co-big ds-rank">${esc(j.gradeLabel || '')}</b><span class="co-sub">${esc(App.t('ui_services_salary', { amount: money(j.salary) }))}</span></div>`,
      `<div class="co-tile"><span class="co-sub">${App.t('ui_services_on_duty')}</span><b class="co-big">${Number(j.onDuty) || 0}</b><span class="co-sub">${j.duty ? App.t('ui_services_you_on_duty') : App.t('ui_services_you_off_duty')}</span></div>`,
    ];
    if (j.shop) tiles.push(`<div class="co-tile"><span class="co-sub">${App.t('ui_services_shop')}</span><b class="co-big ${j.open ? 'co-green' : ''}">${j.open ? App.t('ui_services_open') : App.t('ui_services_closed')}</b>${j.active ? `<button class="co-btn ${j.open ? 'co-btn--line' : ''}" data-act="shop">${j.open ? App.t('ui_services_close_action') : App.t('ui_services_open_action')}</button>` : `<span class="co-sub">${App.t('ui_services_shop_need_active')}</span>`}</div>`);
    if (j.active && (j.duty || j.autoDuty)) {
      const desk = j.desk;
      const others = desk && desk.names ? desk.names : [];
      const who = desk ? (desk.mine ? (others.length ? App.t('ui_services_desk_you_plus', { n: others.length }) : App.t('ui_services_desk_you')) : (others.length === 1 ? esc(others[0]) : App.t('ui_services_desk_people', { n: others.length }))) : App.t('ui_services_desk_free');
      const names = others.map(esc).join(', ');
      const list = others.length ? `<span class="co-sub">${desk.mine ? App.t('ui_services_desk_also', { names }) : names}</span>` : '';
      tiles.push(`<div class="co-tile"><span class="co-sub">${App.t('ui_services_desk')}</span><b class="co-big ${desk && desk.mine ? 'co-green' : ''}">${who}</b>${list}<span class="co-sub">${desk ? App.t('ui_services_desk_on_text') : App.t('ui_services_desk_off_text')}</span><button class="co-btn ${desk && desk.mine ? 'co-btn--line' : ''}" data-act="desk" data-on="${desk && desk.mine ? '0' : '1'}">${desk && desk.mine ? App.t('ui_services_desk_leave') : App.t('ui_services_desk_join')}</button></div>`);
      const firm = V.js.firmCalls;
      if (firm === true || firm === false) tiles.push(`<div class="co-tile"><span class="co-sub">${App.t('ui_services_firm_calls')}</span><b class="co-big ${firm ? 'co-green' : ''}">${firm ? App.t('ui_services_firm_calls_on') : App.t('ui_services_firm_calls_off')}</b><span class="co-sub">${firm ? App.t('ui_services_firm_calls_on_text') : App.t('ui_services_firm_calls_off_text')}</span><button class="co-btn ${firm ? 'co-btn--line' : ''}" data-act="firmCalls" data-on="${firm ? '0' : '1'}">${firm ? App.t('ui_services_firm_calls_stop') : App.t('ui_services_firm_calls_resume')}</button></div>`);
    }
    if (j.mdt && App.device !== 'phone') tiles.push(`<div class="co-tile"><span class="co-sub">${App.t('ui_services_mdt')}</span><b class="co-big">MDT</b><button class="co-btn" data-act="mdt">${App.t('ui_services_open_action')}</button></div>`);
    const ban = V.js.frakBan ? `<div class="co-card ds-warn"><div class="co-card__h">${App.t('ui_services_frak_ban')}</div><div class="co-sub">${V.js.frakBanUntil ? esc(App.t('ui_services_frak_ban_until', { until: V.js.frakBanUntil })) : App.t('ui_services_frak_ban_text')}</div></div>` : '';
    return `${duty}<div class="co-tiles">${tiles.join('')}</div>${ban}${ADM.overExtra(j)}`;
  }

  function teamPane() {
    if (!V.members) return `<div class="co-sub">${App.t('ui_services_team_loading')}</div>`;
    if (!V.members.length) return `<div class="co-card"><div class="co-sub">${App.t('ui_services_team_empty')}</div></div>`;
    const duty = V.members.filter((m) => m.duty).length;
    return `<div class="co-sub ds-count">${V.members.length === 1 ? App.t('ui_services_team_count_one', { duty }) : App.t('ui_services_team_count_other', { n: V.members.length, duty })}</div>
      <div class="co-card co-card--flush ds-mems">${V.members.map((m) => `<div class="ds-mem">${logo({ name: m.name }, true)}
        <div class="ds-firm__main"><b class="co-trunc">${esc(m.name)}${m.me ? ` <span class="co-tag">${App.t('ui_services_you_tag')}</span>` : ''}</b><span class="co-sub co-trunc">${esc(m.rank || '')}${m.number ? ` · <span class="ds-tel">${esc(App.number(m.number))}</span>` : ''}</span></div>
        <span class="co-chip ${m.duty ? 'co-chip--on' : ''}">${m.duty ? App.t('ui_services_on_duty') : App.t('ui_services_chip_off_duty')}</span>
        <span class="co-rowacts">${m.number && !m.me ? `<button class="co-ib" data-act="dial" data-n="${esc(m.number)}" title="${esc(App.t('ui_services_call_name', { name: m.name }))}">${ic('phone')}</button>${App.device === 'phone' ? `<button class="co-ib" data-act="text" data-n="${esc(m.number)}" title="${esc(App.t('ui_services_write_name', { name: m.name }))}">${ic('chats')}</button>` : ''}` : ''}</span></div>`).join('')}</div>`;
  }

  function inboxPane(j) {
    if (V.inbox.indexOf(j.name) < 0) return `<div class="co-card"><div class="co-card__h">${App.t('ui_services_inbox_none_title')}</div><div class="co-sub">${App.t('ui_services_inbox_none_text')}</div></div>`;
    if (!V.inboxRows) return `<div class="co-sub">${App.t('ui_services_inbox_loading')}</div>`;
    if (!V.inboxRows.length) return `<div class="co-card"><div class="co-card__h">${App.t('ui_services_inbox_empty_title')}</div><div class="co-sub">${App.t('ui_services_inbox_empty_text')}</div></div>`;
    return `<div class="co-card co-card--flush co-pick">${V.inboxRows.map((c) => { const name = c.name || App.number(c.number); return `<div class="ds-inrow">${chatRow(c, { name }, true)}<button class="ds-indel" data-act="inboxDel" data-id="${Number(c.id)}" title="${esc(App.t('ui_services_inbox_remove_name', { name }))}">${ic('trash')}</button></div>`; }).join('')}</div>`;
  }

  function jobPane() {
    const j = curJob(), subs = subsFor(j);
    if (!subs.some((x) => x[0] === V.jobTab)) V.jobTab = 'over';
    const seg = `<div class="co-seg ds-segs ds-narrow">${subs.map((x) => `<button class="${V.jobTab === x[0] ? 'is-on' : ''}" data-act="job" data-t="${x[0]}">${x[1]}</button>`).join('')}</div>`;
    if (!V.js) return `${seg}<div class="co-sub">${App.t('ui_services_job_loading')}</div>`;
    if (!j) return `<div class="co-card"><div class="co-card__h">${App.t('ui_services_no_job_title')}</div><div class="co-sub">${App.t('ui_services_no_job_text')}</div></div>`;
    const pick = V.js.jobs.length > 1 ? `<label class="co-switch ds-pick"><span class="co-sub">${App.t('ui_services_job')}</span><select class="co-in" data-in="jobpick">${V.js.jobs.map((x) => `<option value="${esc(x.name)}" ${x.name === j.name ? 'selected' : ''}>${esc(x.label)}${x.gradeLabel ? ' – ' + esc(x.gradeLabel) : ''}</option>`).join('')}</select></label>` : '';
    const head = `<div class="ds-jobhead"><span class="co-jobic">${ic('case')}</span><div class="ds-firm__main"><b class="co-trunc">${esc(j.label)}</b><span class="co-sub co-trunc">${esc(j.gradeLabel || '')}</span></div><button class="co-ib co-ib--red ds-leave" data-act="leave" title="${App.t('ui_services_leave_title')}">${ic('leave')}</button>${j.active ? `<span class="co-chip co-chip--on">${App.t('ui_services_active_job')}</span>` : `<button class="co-btn co-btn--line" data-act="activate">${App.t('ui_services_switch_job')}</button>`}</div>`;
    const body = V.jobTab === 'team' ? teamPane() : V.jobTab === 'inbox' ? inboxPane(j) : V.jobTab === 'over' ? overPane(j) : ADM.pane(V.jobTab);
    return `${seg}${pick}${head}${body}`;
  }

  function chatMain() {
    const job = V.info ? V.info.company : V.target, f = firm(job) || { name: job || App.t('ui_services_company') };
    const title = V.staff && V.info ? App.number(V.info.number) : f.name;
    let day = '', out = '';
    V.rows.forEach((m) => {
      const sent = at(m.at, DAY);
      if (sent !== day) { day = sent; out += `<span class="ds-day">${esc(day)}</span>`; }
      const mine = V.staff ? !!m.staff : !m.staff;
      out += `<span class="ds-bub ${mine ? 'ds-bub--me' : ''}">${esc(m.content)}${m.x != null && m.y != null ? `<button class="ds-way" data-act="way" data-x="${Number(m.x)}" data-y="${Number(m.y)}">${ic('pin')}${App.t('ui_services_set_waypoint')}</button>` : ''}<span class="ds-bub__t">${esc(at(m.at, CLOCK))}</span></span>`;
    });
    const right = V.staff && V.info ? `<button class="co-ib" data-act="dial" data-n="${esc(V.info.number)}" title="${App.t('ui_services_call')}">${ic('phone')}</button>` : (f.call ? `<button class="co-ib" data-act="call" data-j="${esc(job)}" title="${App.t('ui_services_call')}">${ic('phone')}</button>` : '');
    return `<section class="co-main ds-chatmain">
      <div class="ds-chathead"><button class="co-link ds-back" data-act="back">${ic('back')}${App.t('ui_services_back')}</button><h2 class="co-h co-trunc">${esc(title)}</h2><span class="ds-chathead__r">${right}</span></div>
      <div class="ds-chat">${out || `<span class="co-sub ds-sys">${V.staff ? App.t('ui_services_no_messages') : esc(App.t('ui_services_chat_intro', { name: f.name }))}</span>`}</div>
      <form class="ds-compose" data-form="send"><button type="button" class="co-ib ${V.place ? 'is-on' : ''}" data-act="place" title="${App.t('ui_services_send_location')}">${ic('pin')}</button><input class="co-in" name="t" maxlength="1000" placeholder="${App.t('ui_services_message')}" autocomplete="off"><button class="co-btn">${App.t('ui_services_send')}</button></form>
    </section>`;
  }

  let drawn = null;
  function render() {
    if (inChat()) {
      const old = root.querySelector('.ds-compose input'), text = old ? old.value : '', focus = old && document.activeElement === old;
      drawn = null;
      root.innerHTML = `<div class="co is-chat">${side()}${chatMain()}</div>`;
      const input = root.querySelector('.ds-compose input');
      if (input && text) input.value = text;
      if (input && focus) input.focus();
      return;
    }
    const sub = subsFor(curJob()).find((x) => x[0] === V.jobTab);
    const title = V.tab === 'firms' ? App.t('ui_services_nav_firms') : V.tab === 'chats' ? App.t('ui_services_my_requests') : (sub && sub[0] !== 'over' ? sub[1] : App.t('ui_services_nav_job'));
    const pane = V.tab === 'firms' ? firmsPane() : V.tab === 'chats' ? chatsPane() : jobPane();
    const main = root.querySelector('.co-main:not(.ds-chatmain)'), top = main ? main.scrollTop : 0;
    const html = `<div class="co">${side()}<section class="co-main"><h2 class="co-h">${title}</h2>${pane}</section></div>`;
    if (html === drawn && root.firstElementChild) return;
    drawn = html;
    root.innerHTML = html;
    const next = root.querySelector('.co-main');
    if (next) next.scrollTop = top;
  }

  const jobAction = (op, done) => {
    const job = V.job;
    if (!job) return;
    rpc('jobAction', { job, op }).then((r) => {
      if (!r.ok) return fail(r);
      say(done(r));
      load();
      setTimeout(enterJob, 700);
    });
  };

  const ACT = {
    tab: (d) => { V.tab = d.t; if (d.t === 'firms') load().then(show); if (d.t === 'chats') loadChats().then(show); if (d.t === 'job') enterJob(); },
    job: (d) => { V.tab = 'job'; V.jobTab = d.t; enterJob(); },
    duty: () => { jobAction('duty', (r) => (r.onDuty ? App.t('ui_services_toast_duty_on') : App.t('ui_services_toast_duty_off'))); return true; },
    activate: () => { jobAction('activate', () => App.t('ui_services_toast_switched')); return true; },
    desk: (d) => {
      const job = V.job;
      if (!job) return true;
      rpc('desk', { job, on: d.on === '1' }).then((r) => {
        if (!r.ok) return fail(r);
        say(r.on ? App.t('ui_services_toast_desk_on') : App.t('ui_services_toast_desk_off'));
        load();
        setTimeout(enterJob, 400);
      });
      return true;
    },
    firmCalls: (d) => {
      rpc('firmCalls', { on: d.on === '1' }).then((r) => {
        if (!r.ok) return fail(r);
        V.js.firmCalls = r.on;
        say(r.on ? App.t('ui_services_toast_firm_calls_on') : App.t('ui_services_toast_firm_calls_off'));
        show();
      });
      return true;
    },
    leave: () => {
      const j = curJob();
      if (!j) return true;
      const ban = Number(j.leaveBan) || 0;
      ADM.ask({
        title: App.t('ui_services_leave_title'), danger: true, label: App.t('ui_services_leave_label'),
        text: App.t('ui_services_leave_text', { job: j.label }),
        rows: [[App.t('ui_services_job'), j.label], [App.t('ui_services_rank'), j.gradeLabel], j.active ? [App.t('ui_services_after'), App.t('ui_services_unemployed')] : null, ban ? [App.t('ui_services_frak_ban'), ban === 1 ? App.t('ui_services_days_one') : App.t('ui_services_days_other', { n: ban })] : null],
      }).then((yes) => {
        if (!yes) return;
        rpc('leave', { job: j.name }).then((r) => {
          if (!r.ok) return fail(r);
          say(r.ban ? App.t('ui_services_toast_left_ban', { job: j.label }) : App.t('ui_services_toast_left', { job: j.label }));
          V.job = null; V.members = null; V.inboxRows = null; V.jobTab = 'over';
          load();
          enterJob();
        });
      });
      return true;
    },
    shop: () => { jobAction('shop', (r) => (r.open ? App.t('ui_services_toast_shop_open') : App.t('ui_services_toast_shop_closed'))); return true; },
    call: (d) => { rpc('call', { company: d.j }).then((r) => { if (!r.ok) return fail(r); if (App.device === 'tablet') App.close(); }); return true; },
    dial: (d) => { App.call(d.n); return true; },
    mdt: () => { const j = curJob(); if (j && j.mdt) App.open(j.mdt); return true; },
    text: (d) => { App.message(d.n); return true; },
    write: (d) => {
      const have = (V.chats || []).find((c) => c.company === d.j);
      if (have) { openChat(have.id); return true; }
      V.chat = null; V.target = d.j; V.rows = []; V.info = null; V.staff = false; V.place = false;
    },
    open: (d) => { openChat(Number(d.id)); return true; },
    back: () => { V.chat = null; V.target = null; V.place = false; if (V.tab === 'chats') loadChats().then(show); if (V.tab === 'job') loadSub().then(show); },
    place: () => { V.place = !V.place; },
    inboxDel: (d) => {
      const id = Number(d.id);
      rpc('inboxDel', { chat: id }).then((r) => {
        if (!r.ok) return fail(r);
        V.inboxRows = (V.inboxRows || []).filter((c) => Number(c.id) !== id);
        say(App.t('ui_services_toast_inbox_removed'));
        show();
      });
      return true;
    },
    way: (d) => { App.waypoint(Number(d.x), Number(d.y)); say(App.t('ui_services_toast_waypoint')); return true; },
  };
  root.addEventListener('click', (e) => {
    if (V.tab === 'job' && !inChat() && ADM.click(e)) return;
    const el = e.target.closest('[data-act]');
    if (!el || el.disabled) return;
    const fn = ACT[el.dataset.act];
    if (fn && fn(el.dataset) !== true) render();
  });
  root.addEventListener('submit', (e) => {
    e.preventDefault();
    const input = e.target.elements.t, text = input.value.trim();
    if (!text && !V.place) return;
    input.value = '';
    const payload = { text, location: !!V.place };
    if (V.chat) payload.chat = V.chat; else payload.company = V.target;
    rpc('send', payload).then((r) => {
      if (!r.ok) return fail(r);
      V.place = false;
      if (!V.chat) { V.chats = null; loadChats(); openChat(r.chat); }
    });
  });
  root.addEventListener('input', (e) => {
    if (ADM.input(e)) return;
    if (e.target.dataset.in !== 'q') return;
    V.q = e.target.value;
    const q = V.q.toLowerCase(), box = document.getElementById('firms');
    if (box) box.querySelectorAll('.ds-firm').forEach((row) => { row.style.display = !q || row.dataset.name.indexOf(q) >= 0 ? '' : 'none'; });
  });
  root.addEventListener('change', (e) => {
    if (ADM.change(e)) return;
    if (e.target.dataset.in !== 'jobpick') return;
    V.job = e.target.value; V.members = null; V.inboxRows = null;
    render();
    loadSub().then(show);
  });

  App.on((d, app) => {
    if (app !== APP || !d) return;
    if (d.job) { load().then(() => { if (V.tab === 'firms') show(); }); if (V.tab === 'job') enterJob(); return; }
    if (V.chat === d.chat) { V.rows.push(d.message); render(); bottom(); }
    else if (!inChat()) { if (V.tab === 'chats') loadChats().then(show); if (V.tab === 'job' && V.jobTab === 'inbox') loadInbox().then(show); }
  });

  const light = App.theme === 'light';
  document.body.classList.toggle('theme-light', light);
  App.tone(!light, light ? '#f5f6fa' : '#101218');
  App.ready.then(() => {
    render();
    load().then(() => { show(); loadChats(); loadJob().then(show); });
  });
})();
