(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic, money = T.money;
  const APP = 'workshop';
  const L = T.loader(APP, 'list');
  const V = { tab: 'active', sel: null, mode: 'mine', board: false, tuner: null, tune: null, tuneKey: '' };
  const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  const LEVEL = { open: 0, accepted: 1, working: 2, done: 3, billed: 4, cancelled: -1 };
  const stateLabel = (s) => (has(LEVEL, s) ? T.t('ui_workshop_state_' + s) : s);
  const TYPES = ['tuning', 'repair', 'tow'];
  const typeLabel = (t) => (TYPES.includes(t) ? T.t('ui_workshop_type_' + t) : null);
  const flow = () => ['open', 'accepted', 'working', 'done', 'billed'].map(stateLabel);
  const STEP_KIND = { done: 'done', active: 'working', pending: 'open', blocked: 'open', skipped: 'open' };
  const stepOf = (s) => { const k = has(STEP_KIND, s) ? s : 'pending'; return [STEP_KIND[k], T.t('ui_workshop_step_' + k)]; };

  // te_mechanic refuses once work is done; until the first step is finished the customer may back out.
  const canCancel = (o) => ['open', 'accepted', 'working'].includes(o.state) && !o.steps.some((s) => s.state === 'done');
  // After the workshop accepted, a deposit stays there when its settings say so.
  const cancelText = (o) => (!o.deposit ? T.t('ui_workshop_cancel_text')
    : o.state !== 'open' && L.data && L.data.keepsDeposit ? T.t('ui_workshop_cancel_keep', { amount: money(o.deposit) })
      : T.t('ui_workshop_cancel_refund', { amount: money(o.deposit) }));
  const isActive = (o) => ['open', 'accepted', 'working', 'done'].includes(o.state);
  const PAY = { pending: 'invoice', paid: 'finished', declined: 'cancelled', recalled: 'cancelled' };
  const payOf = (o) => (o.state === 'billed' && has(PAY, o.payment) ? [T.t('ui_workshop_pay_' + o.payment), PAY[o.payment]] : null);
  const stateOf = (o) => { const p = payOf(o); return p ? [p[0], o.payment === 'paid' ? 5 : 4] : has(LEVEL, o.state) ? [stateLabel(o.state), LEVEL[o.state]] : [o.state, 0]; };
  const chipOf = (o) => { const p = payOf(o); return p ? p[1] : o.state === 'done' ? 'finished' : o.state; };
  // Names of the models as the game shows them, asked from the client once per model. A bare model hash is never shown.
  const names = {}, askedNames = {};
  const askNames = (list) => {
    const models = [...new Set(list.map((o) => String(o.model || '')).filter((m) => m && !askedNames[m]))].slice(0, 250);
    if (!models.length) return Promise.resolve(false);
    models.forEach((m) => { askedNames[m] = true; });
    return T.post('vehicleLabels', { models }).then((found) => { if (found && typeof found === 'object') Object.assign(names, found); return true; });
  };
  const modelName = (model) => names[model] || (/^-?\d+$/.test(String(model || '')) ? null : model) || null;
  const car = (o) => o.nick || modelName(o.model) || T.t('ui_workshop_vehicle');
  const plate = (p) => `<span class="ws-plate"><i>San Andreas</i>${esc(p)}</span>`;
  const created = (o) => { const d = T.dateOf(o.created); return d ? T.date(d, { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : ''; };

  T.workshopSelect = (id) => { V.sel = id; V.tab = 'active'; V.mode = 'mine'; };
  T.workshopBoard = () => { V.mode = 'board'; };
  T.workshopTuning = () => { V.mode = 'tuning'; V.tuner = true; V.tuneAt = 0; };
  T.boardReady = () => {
    if (!T.RES) return Promise.resolve(null);
    return T.post('mechBoard').then((res) => {
      if (res && res.ok && res.data) { V.board = true; return res; }
      V.mode = 'mine';
      T.toast(T.t('ui_workshop_title'), T.t('ui_workshop_board_unreachable'), 'wrench');
      if (st.open && st.app === APP) T.render();
      return null;
    });
  };
  const leave = () => { if (V.board) { V.board = false; T.post('mechLeave'); } };
  T.leave[APP] = leave;
  const modes = () => `<div class="ws-tabs ws-mode"><button class="${V.mode === 'mine' ? 'is-on' : ''}" data-wmode="mine">${esc(T.t('ui_workshop_mine'))}</button><button class="${V.mode === 'board' ? 'is-on' : ''}" data-wmode="board">${esc(T.t('ui_workshop_board'))}</button>${V.tuner ? `<button class="${V.mode === 'tuning' ? 'is-on' : ''}" data-wmode="tuning">${esc(T.t('ui_workshop_tuning'))}</button>` : ''}${L.data && L.data.boss === true ? `<button class="ws-mode__x" data-wexport title="${esc(T.t('ui_workshop_export_hint'))}">${ic('receipt')}</button>` : ''}</div>`;

  const NEON = ['#ffffff', '#00d020', '#1e7bff', '#9b5cff', '#ff8fc4', '#ffd21f', '#ff2d95', '#e0182d'];
  const REASONS = ['not_installed', 'workshop_only', 'needs_controlunit', 'installed', 'order_open', 'no_module'];
  const reasonText = (r) => (REASONS.includes(r) ? T.t('ui_workshop_reason_' + r) : null);
  const OFFER = { pick: {}, target: null, people: null };
  const TILE_IC = { stancer: 'car', purge: 'up', burst: 'star', exhaust: 'pin' };
  const hex2 = (n) => Math.max(0, Math.min(255, Math.round(+n || 0))).toString(16).padStart(2, '0');
  const toHex = (c) => (c ? `#${hex2(c.r)}${hex2(c.g)}${hex2(c.b)}` : '#ffffff');
  const toRgb = (h) => ({ r: parseInt(h.slice(1, 3), 16), g: parseInt(h.slice(3, 5), 16), b: parseInt(h.slice(5, 7), 16) });

  const askTuner = () => { V.tuneAt = Date.now(); return T.post('mechTuner').then((res) => {
    const data = res && res.ok && res.data ? res.data : null;
    const was = V.tuner, key = JSON.stringify(data);
    V.tuner = !!(data && data.tuner);
    V.tune = data;
    if (!V.tuner && V.mode === 'tuning') V.mode = 'mine';
    const changed = was !== V.tuner || (V.mode === 'tuning' && key !== V.tuneKey);
    V.tuneKey = key;
    const focused = document.activeElement && document.activeElement.closest && document.activeElement.closest('.wt-hex');
    if (changed && !focused && st.open && st.app === APP) T.render();
  }); };

  function tuningView() {
    if (!V.tuneAt || Date.now() - V.tuneAt > 3000) askTuner();
    clearTimeout(V.tuneTimer);
    V.tuneTimer = setTimeout(function again() {
      if (!st.open || st.app !== APP || V.mode !== 'tuning') return;
      askTuner();
      V.tuneTimer = setTimeout(again, 5000);
    }, 5000);
    const d = V.tune || {};
    const veh = d.vehicle;
    const el = T.h(`<div class="ws">
      <aside class="ws-side">
        ${modes()}
        <div class="ws-brand">${ic('wrench')}<b>${esc(T.t('ui_workshop_tuning'))}</b></div>
        ${veh ? `<div class="ws-card is-on"><div class="ws-card__top">${plate(veh.plate)}<span class="ws-chip ${d.atWorkshop ? 'ws-chip--finished' : 'ws-chip--working'}">${esc(T.t(d.atWorkshop ? 'ui_workshop_at_workshop' : 'ui_workshop_on_road'))}</span></div><b>${esc(names[veh.model] || veh.label || T.t('ui_workshop_vehicle'))}</b></div>
        <div class="wt-mods">${(d.modules || []).map((m) => `<div class="wt-mod ${m.installed ? 'is-on' : ''}"><span>${m.installed ? ic('check') : ''}</span>${esc(m.label)}</div>`).join('')}</div>` : ''}
        <p class="ws-fine">${esc(T.t('ui_workshop_tuning_fine'))}</p>
      </aside>
      <section class="ws-main">${veh ? tuningMain(d) : `<div class="app-state"><div>${esc(T.t('ui_workshop_tuning_sit'))}</div></div>`}</section>
    </div>`);
    el.addEventListener('click', (e) => {
      const m = e.target.closest('[data-wmode]');
      if (m) { if (m.dataset.wmode !== 'tuning') { V.mode = m.dataset.wmode; T.render(); } return; }
      const t = e.target.closest('[data-tedit]');
      if (t && !t.disabled) { T.post('mechTunerEdit', { mode: t.dataset.tedit }); return; }
      const c = e.target.closest('[data-tcolor]');
      if (c && !c.disabled) { setNeon(c.dataset.tcolor); return; }
      if (e.target.closest('[data-thex]')) { const i = el.querySelector('.wt-hex'); setNeon(i ? i.value : ''); return; }
      const inst = e.target.closest('[data-tinstall]');
      if (inst) { const [orderId, index] = inst.dataset.tinstall.split(':').map(Number); T.post('mechTunerInstall', { orderId, index }); return; }
      const off = e.target.closest('[data-toffer]');
      if (off && !off.disabled) { if (OFFER.pick[off.dataset.toffer]) delete OFFER.pick[off.dataset.toffer]; else OFFER.pick[off.dataset.toffer] = true; T.render(); return; }
      if (e.target.closest('[data-tpeople]')) {
        T.post('mechTunerNearby').then((res) => { OFFER.people = res && res.ok ? res.players : []; if (!OFFER.people.some((p) => p.source === OFFER.target)) OFFER.target = null; T.render(); });
        return;
      }
      const tg = e.target.closest('[data-ttarget]');
      if (tg) { OFFER.target = Number(tg.dataset.ttarget); T.render(); return; }
      const send = e.target.closest('[data-tsend]');
      if (send && !send.disabled) {
        send.disabled = true;
        T.post('mechTunerOffer', { services: Object.keys(OFFER.pick), target: OFFER.target }).then((res) => {
          if (res && res.ok) { T.toast(T.t('ui_workshop_title'), T.t('ui_workshop_toast_offer_sent'), 'check'); OFFER.pick = {}; OFFER.target = null; OFFER.people = null; }
          askTuner();
          T.render();
        });
      }
    });
    el.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target.closest('.wt-hex')) { e.preventDefault(); setNeon(e.target.value); } });
    return el;
  }

  function tuningMain(d) {
    const veh = d.vehicle, neon = d.neon || {};
    const hex = toHex(neon.color);
    return `<div class="ws-head"><div>${plate(veh.plate)}<h2>${esc(names[veh.model] || veh.label || T.t('ui_workshop_vehicle'))}</h2><span class="ws-sub">${esc(T.t(d.atWorkshop ? 'ui_workshop_you_at_workshop' : 'ui_workshop_you_on_road'))}</span></div></div>
      <div class="wt-tiles">${(d.editors || []).map((x) => `<button class="wt-tile" data-tedit="${esc(x.mode)}" ${x.ok ? '' : 'disabled'}>${ic(TILE_IC[x.mode] || 'wrench')}<b>${esc(x.label)}</b><span>${esc(x.ok ? T.t('ui_workshop_adjust') : reasonText(x.reason) || T.t('ui_workshop_not_possible'))}</span></button>`).join('')}</div>
      <div class="ws-box wt-neon ${neon.ok ? '' : 'is-off'}"><div class="ws-box__h">${esc(T.t(neon.rgb ? 'ui_workshop_neon' : 'ui_workshop_neon_fixed'))}<span class="ws-sub">${esc(neon.ok ? T.t(neon.rgb ? 'ui_workshop_neon_rgb' : 'ui_workshop_neon_switch') : reasonText(neon.reason) || T.t('ui_workshop_not_possible'))}</span></div>
        <div class="wt-neon__row"><span class="wt-now" style="background:${hex}"></span>${NEON.map((c) => `<button class="wt-sw ${c === hex ? 'is-on' : ''}" data-tcolor="${c}" style="background:${c}" ${neon.ok ? '' : 'disabled'}></button>`).join('')}
          <input class="wt-hex" maxlength="7" spellcheck="false" placeholder="#RRGGBB" value="${esc(hex.toUpperCase())}" ${neon.ok ? '' : 'disabled'}><button class="ws-btn" data-thex ${neon.ok ? '' : 'disabled'}>${esc(T.t('ui_workshop_apply'))}</button></div></div>
      ${mobileBox(d.mobile || {})}`;
  }

  function mobileBox(m) {
    const steps = m.steps || [], offers = m.offers || [];
    if (steps.length) {
      return `<div class="ws-box wt-mobile"><div class="ws-box__h">${esc(T.t('ui_workshop_mobile'))}<span class="ws-sub">${esc(T.t('ui_workshop_mobile_steps'))}</span></div>
        ${steps.map((x) => `<div class="wt-row"><div><b>${esc(x.label)}</b><span class="ws-sub">${esc(T.t('ui_workshop_order_no', { id: Number(x.orderId) }))} · ${esc(T.t(Number(x.have) === 1 ? 'ui_workshop_modules_one' : 'ui_workshop_modules_other', { n: Number(x.have) }))}</span></div>
          ${x.ok ? `<button class="ws-btn" data-tinstall="${Number(x.orderId)}:${Number(x.index)}">${esc(T.t('ui_workshop_install'))}</button>` : `<span class="ws-sub">${esc(reasonText(x.reason) || T.t('ui_workshop_not_possible'))}</span>`}</div>`).join('')}</div>`;
    }
    const valid = offers.filter((o) => o.ok).map((o) => o.service);
    Object.keys(OFFER.pick).forEach((k) => { if (!valid.includes(k)) delete OFFER.pick[k]; });
    const picked = Object.keys(OFFER.pick);
    const people = OFFER.people;
    return `<div class="ws-box wt-mobile"><div class="ws-box__h">${esc(T.t('ui_workshop_mobile'))}<span class="ws-sub">${esc(T.t('ui_workshop_mobile_offer'))}</span></div>
      <div class="wt-offers">${offers.map((o) => `<button class="wt-pick ${OFFER.pick[o.service] ? 'is-on' : ''}" data-toffer="${esc(o.service)}" ${o.ok ? '' : 'disabled'}><b>${esc(o.label)}</b><span>${esc(o.ok ? (Number(o.have) ? T.t('ui_workshop_have', { n: Number(o.have) }) : T.t('ui_workshop_no_module')) : reasonText(o.reason) || '')}</span></button>`).join('')}</div>
      <div class="wt-row"><div><b>${esc(T.t('ui_workshop_customer'))}</b><span class="ws-sub">${esc(T.t(people === null ? 'ui_workshop_people_hint' : people.length ? 'ui_workshop_people_pick' : 'ui_workshop_people_none'))}</span></div><button class="ws-btn ws-btn--line" data-tpeople>${esc(T.t(people === null ? 'ui_workshop_search' : 'ui_workshop_search_again'))}</button></div>
      ${people && people.length ? `<div class="wt-offers">${people.map((p) => `<button class="wt-pick ${OFFER.target === p.source ? 'is-on' : ''}" data-ttarget="${Number(p.source)}"><b>${esc(p.name)}</b><span>${esc(T.t('ui_workshop_distance', { m: T.num(p.distance) }))}</span></button>`).join('')}</div>` : ''}
      <div class="ws-actions"><button class="ws-btn" data-tsend ${picked.length && OFFER.target !== null ? '' : 'disabled'}>${esc(T.t('ui_workshop_send_offer'))}</button></div></div>`;
  }

  function setNeon(raw) {
    const t = String(raw || '').trim();
    const hex = (t.startsWith('#') ? t : '#' + t).toLowerCase();
    if (!/^#[0-9a-f]{6}$/.test(hex)) { T.toast(T.t('ui_workshop_title'), T.t('ui_workshop_err_color'), 'wrench'); return; }
    T.post('mechTunerNeon', { color: toRgb(hex) }).then((res) => {
      if (res && res.ok) T.toast(T.t('ui_workshop_title'), T.t('ui_workshop_toast_neon_set'), 'check');
      else T.toast(T.t('ui_workshop_title'), reasonText(res && res.reason) || T.t('ui_workshop_err_neon'), 'wrench');
      if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
      askTuner();
    });
  }

  const X = { days: 7, format: 'json' };
  const EXPORT_CAP = 4000;
  const csvCell = (v) => { const t = v == null ? '' : String(v); return /[";\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t; };
  const exportText = (data) => {
    const orders = data.orders.map((o) => ({
      auftrag: Number(o.id), kennzeichen: o.plate, fahrzeug: modelName(o.model), kunde: o.customer || null, mechaniker: o.mechanic || null,
      art: typeLabel(o.type) || o.type, stand: stateLabel(o.state), eilauftrag: !!o.rush, rabatt: !!o.discount,
      preis: Number(o.price) || 0, anzahlung: Number(o.deposit) || 0, abgerechnet: Number(o.billed) || 0, erstellt: o.created, geaendert: o.updated,
      schritte: (o.steps || []).map((s) => ({ schritt: s.label, variante: s.variant || null, stand: stepOf(s.state)[1] })),
    }));
    if (X.format === 'csv') {
      const head = ['order', 'plate', 'vehicle', 'customer', 'mechanic', 'type', 'state', 'rush', 'discount', 'price', 'deposit', 'billed', 'created', 'updated', 'steps'].map((k) => T.t('ui_workshop_csv_' + k));
      const lines = orders.map((o) => [o.auftrag, o.kennzeichen, o.fahrzeug, o.kunde, o.mechaniker, o.art, o.stand, T.t(o.eilauftrag ? 'ui_workshop_csv_yes' : 'ui_workshop_csv_no'), T.t(o.rabatt ? 'ui_workshop_csv_yes' : 'ui_workshop_csv_no'), o.preis, o.anzahlung, o.abgerechnet, o.erstellt, o.geaendert,
        o.schritte.map((s) => `${s.schritt}${s.variante ? ` (${s.variante})` : ''}: ${s.stand}`).join(' | ')].map(csvCell).join(';'));
      return [head.join(';')].concat(lines).join('\n');
    }
    return JSON.stringify({ werkstatt: data.workshop, zeitraum_tage: data.days, anzahl: orders.length, auftraege: orders }, null, 2);
  };
  const copyText = (area) => {
    area.focus();
    area.select();
    let done = false;
    try { done = document.execCommand('copy'); } catch (e) { done = false; }
    if (!done && navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(area.value).catch(() => {});
    global.getSelection().removeAllRanges();
    return done;
  };
  const ordersText = (n) => T.t(n === 1 ? 'ui_workshop_orders_one' : 'ui_workshop_orders_other', { n });
  function exportSheet() {
    T.modal(`<div class="sh-head"><button class="sh-link" data-close>${esc(T.t('ui_workshop_close'))}</button><b>${esc(T.t('ui_workshop_export_title'))}</b><button class="sh-link" data-copy><b>${esc(T.t('ui_workshop_copy'))}</b></button></div>
      <div class="sh-pad ws-export">
        <div class="ws-export__row"><span>${esc(T.t('ui_workshop_period'))}</span><div class="ws-seg">${[7, 30, 90].map((n) => `<button class="${X.days === n ? 'is-on' : ''}" data-days="${n}">${esc(T.t('ui_workshop_days', { n }))}</button>`).join('')}</div>
          <span>${esc(T.t('ui_workshop_format'))}</span><div class="ws-seg"><button class="${X.format === 'json' ? 'is-on' : ''}" data-format="json">JSON</button><button class="${X.format === 'csv' ? 'is-on' : ''}" data-format="csv">${esc(T.t('ui_workshop_format_csv'))}</button></div></div>
        <p class="sh-text" data-info>${esc(T.t('ui_workshop_loading'))}</p>
        <textarea class="ws-export__text" readonly spellcheck="false" data-text></textarea></div>`,
    (root) => {
      const info = root.querySelector('[data-info]'), area = root.querySelector('[data-text]');
      let data = null, run = 0;
      const paint = () => {
        root.querySelectorAll('[data-days]').forEach((b) => b.classList.toggle('is-on', Number(b.dataset.days) === X.days));
        root.querySelectorAll('[data-format]').forEach((b) => b.classList.toggle('is-on', b.dataset.format === X.format));
        if (!data) return;
        area.value = exportText(data);
        info.textContent = T.t('ui_workshop_export_info', { orders: ordersText(data.orders.length), workshop: data.workshop, days: data.days }) + (data.more ? ' ' + T.t('ui_workshop_export_more', { n: EXPORT_CAP }) : '');
      };
      const load = () => {
        data = null;
        area.value = '';
        info.textContent = T.t('ui_workshop_loading');
        run += 1;
        const want = run, got = [];
        const step = (before) => T.rpc(APP, 'export', { days: X.days, before }).then((res) => {
          if (want !== run || !root.isConnected) return;
          if (!res.ok) {
            if (res.reason === 'busy') { setTimeout(() => step(before), 400); return; }
            info.textContent = T.t('ui_workshop_export_failed');
            return;
          }
          res.data.orders.forEach((o) => got.push(o));
          const last = res.data.orders[res.data.orders.length - 1];
          if (res.data.more && last && got.length < EXPORT_CAP) {
            info.textContent = T.t('ui_workshop_export_progress', { n: got.length });
            setTimeout(() => step(last.id), 280);
            return;
          }
          askNames(got).then(() => {
            if (want !== run || !root.isConnected) return;
            data = { workshop: res.data.workshop, days: res.data.days, orders: got, more: res.data.more === true };
            paint();
          });
        });
        step(null);
      };
      root.addEventListener('click', (e) => {
        const d = e.target.closest('[data-days]');
        if (d) { X.days = Number(d.dataset.days); paint(); load(); return; }
        const f = e.target.closest('[data-format]');
        if (f) { X.format = f.dataset.format; paint(); return; }
        if (e.target.closest('[data-copy]') && data) {
          copyText(area);
          T.toast(T.t('ui_workshop_title'), T.t('ui_workshop_toast_copied', { orders: ordersText(data.orders.length) }), 'receipt');
        }
      });
      load();
    }, 'ws-sheet');
  }

  function detail(o) {
    const level = stateOf(o)[1];
    const done = o.steps.filter((s) => s.state === 'done').length;
    const total = o.steps.length;
    const rest = Math.max(0, o.price - o.deposit);
    return `<div class="ws-head"><div>${plate(o.plate)}<h2>${esc(car(o))}</h2><span class="ws-sub">${T.t('ui_workshop_type_at', { type: esc(typeLabel(o.type) || T.t('ui_workshop_order')), shop: `<b>${esc(o.shop)}</b>` })} · ${esc(T.t('ui_workshop_order_no', { id: Number(o.id) }))}${o.rush ? ` · <span class="ws-rush">${esc(T.t('ui_workshop_rush'))}</span>` : ''}</span></div></div>
      ${o.state === 'cancelled' ? `<div class="ws-banner ws-banner--grey">${ic('close')}<div><b>${esc(T.t('ui_workshop_cancelled'))}</b><span>${esc(T.t('ui_workshop_cancelled_text'))}</span></div></div>`
        : `<div class="ws-flow">${flow().map((f, i) => (i === 4 && payOf(o) ? payOf(o)[0] : f)).map((f, i) => `<div class="ws-flow__s ${i < level ? 'is-done' : ''} ${i === level ? 'is-now' : ''}"><span>${i < level ? ic('check') : i + 1}</span><b>${esc(f)}</b></div>`).join('<i class="ws-flow__line"></i>')}</div>`}
      ${o.payment === 'pending' && o.state === 'billed' ? `<div class="ws-banner ws-banner--warn">${ic('receipt')}<div><b>${esc(T.t('ui_workshop_pay_pending'))}</b><span>${esc(T.t('ui_workshop_bill_waiting', { amount: money(o.billed || o.price) }))}</span></div><button class="ws-btn" data-act="bank">${esc(T.t('ui_workshop_to_bank'))}</button></div>` : ''}
      ${o.pickup ? `<div class="ws-banner">${ic('check')}<div><b>${esc(T.t('ui_workshop_pickup'))}</b><span>${esc(T.t('ui_workshop_pickup_text', { shop: o.shop }))}</span></div>${o.route ? `<button class="ws-btn" data-act="route">${esc(T.t('ui_workshop_route'))}</button>` : ''}</div>` : ''}
      ${o.custody && !o.pickup ? `<div class="ws-banner ws-banner--blue">${ic('lock')}<div><b>${esc(T.t('ui_workshop_at_workshop'))}</b><span>${esc(T.t('ui_workshop_custody_text', { shop: o.shop }))}</span></div></div>` : ''}
      <div class="ws-grid">
        <div class="ws-box"><div class="ws-box__h">${esc(T.t('ui_workshop_steps'))} <span class="ws-sub">${esc(T.t('ui_workshop_steps_count', { done, total }))}</span></div>
          <div class="ws-bar"><i style="width:${total ? Math.round(done / total * 100) : 0}%"></i></div>
          ${o.steps.map((s) => { const m = stepOf(s.state); return `<div class="ws-step ws-step--${m[0]}"><span>${m[0] === 'done' ? ic('check') : m[0] === 'working' ? ic('wrench') : ''}</span><div class="ws-step__t">${esc(s.label)}${s.variant ? ` <small>· ${esc(s.variant)}</small>` : ''}</div><em>${esc(m[1])}</em></div>`; }).join('') || `<div class="ws-sub">${esc(T.t('ui_workshop_steps_empty'))}</div>`}</div>
        <div class="ws-box"><div class="ws-box__h">${esc(T.t('ui_workshop_costs'))}</div>
          <div class="ws-kv"><span>${esc(T.t('ui_workshop_order_total'))}</span><b>${esc(money(o.price))}</b></div>
          ${o.deposit ? `<div class="ws-kv"><span>${esc(T.t('ui_workshop_deposit'))}</span><b>− ${esc(money(o.deposit))}</b></div>` : ''}
          ${o.state === 'billed' ? `<div class="ws-kv ws-kv--sum"><span>${esc(payOf(o) ? payOf(o)[0] : T.t('ui_workshop_state_billed'))}</span><b>${esc(money(o.billed || o.price))}</b></div>` : o.state === 'cancelled' ? '' : `<div class="ws-kv ws-kv--sum"><span>${esc(T.t('ui_workshop_still_open'))}</span><b>${esc(money(rest))}</b></div>`}
          <div class="ws-box__h" style="margin-top:16px">${esc(T.t('ui_workshop_mechanic'))}</div><div class="ws-kv"><span>${esc(o.mechanic || T.t(o.assigned ? 'ui_workshop_assigned' : 'ui_workshop_unassigned'))}</span></div>
          <div class="ws-actions">${canCancel(o) ? `<button class="ws-btn ws-btn--line" data-act="cancel">${ic('close')}${esc(T.t('ui_workshop_cancel'))}</button>` : ''}${o.route ? `<button class="ws-btn ws-btn--line" data-act="route">${ic('pin')}${esc(T.t('ui_workshop_route_to'))}</button>` : ''}<button class="ws-btn ws-btn--line" data-act="garage">${ic('car')}${esc(T.t('ui_workshop_vehicle'))}</button></div></div>
      </div>`;
  }

  T.views[APP] = () => {
    if (V.mode !== 'board' || !L.data) L.ensure(15000);
    if (!L.data) return T.h('<div class="ws" style="display:flex"></div>').appendChild(L.failed ? T.state(esc(T.t('ui_workshop_load_failed')), L.retry) : T.state(esc(T.t('ui_workshop_orders_loading')))).parentNode;
    const staff = L.data.staff === true;
    if (!staff) V.mode = 'mine';
    if (staff && V.tuner === null) { V.tuner = false; askTuner(); }
    if (V.mode === 'tuning') return tuningView();
    if (V.mode === 'board') {
      const board = T.h(`<div class="wsb"><iframe class="emb-frame" src="embed.html?app=workshop"></iframe>${modes()}</div>`);
      T.embedFrame(APP, board.querySelector('iframe'));
      board.addEventListener('click', (e) => {
        if (e.target.closest('[data-wexport]')) { exportSheet(); return; }
        const m = e.target.closest('[data-wmode]');
        if (m && m.dataset.wmode !== 'board') { leave(); V.mode = m.dataset.wmode; T.render(); }
        else if (m) { leave(); T.render(); }
      });
      return board;
    }
    const all = L.data.orders;
    askNames(all).then((news) => { if (news && st.open && st.app === APP && V.mode === 'mine') T.render(); });
    const preselected = all.find((o) => o.id === V.sel);
    if (preselected) V.tab = isActive(preselected) ? 'active' : 'done';
    const list = all.filter((o) => (V.tab === 'active') === isActive(o));
    const sel = (preselected && list.includes(preselected)) ? preselected : list[0] || null;

    const el = T.h(`<div class="ws">
      <aside class="ws-side">
        ${staff ? modes() : ''}
        <div class="ws-brand">${ic('wrench')}<b>${esc(T.t('ui_workshop_mine'))}</b></div>
        <div class="ws-tabs"><button class="${V.tab === 'active' ? 'is-on' : ''}" data-wtab="active">${esc(T.t('ui_workshop_tab_active'))} <i>${all.filter(isActive).length}</i></button><button class="${V.tab === 'done' ? 'is-on' : ''}" data-wtab="done">${esc(T.t('ui_workshop_tab_done'))}</button></div>
        <div class="ws-list">${list.map((o) => `<button class="ws-card ${sel && o.id === sel.id ? 'is-on' : ''}" data-ord="${Number(o.id)}">
          <div class="ws-card__top">${plate(o.plate)}<span class="ws-chip ws-chip--${esc(chipOf(o))}">${esc(o.pickup ? T.t('ui_workshop_pickup') : stateOf(o)[0])}</span></div>
          <b>${esc(car(o))}</b><span class="ws-sub">${esc(typeLabel(o.type) || T.t('ui_workshop_order'))} · ${esc(o.shop)}</span><span class="ws-sub">#${Number(o.id)} · ${esc(created(o))}</span></button>`).join('') || `<div class="ws-sub" style="padding:20px">${esc(T.t(V.tab === 'active' ? 'ui_workshop_active_empty' : 'ui_workshop_done_empty'))}</div>`}</div>
        <p class="ws-fine">${esc(T.t('ui_workshop_mine_fine'))}</p>
      </aside>
      <section class="ws-main">${sel ? detail(sel) : `<div class="app-state"><div>${esc(T.t('ui_workshop_pick'))}</div></div>`}</section>
    </div>`);

    el.addEventListener('click', (e) => {
      if (e.target.closest('[data-wexport]')) { exportSheet(); return; }
      const m = e.target.closest('[data-wmode]');
      if (m) { if (m.dataset.wmode !== 'mine') { V.mode = m.dataset.wmode; T.render(); } return; }
      const t = e.target.closest('[data-wtab]');
      if (t) { V.tab = t.dataset.wtab; V.sel = null; T.render(); return; }
      const o = e.target.closest('[data-ord]');
      if (o) { V.sel = Number(o.dataset.ord); T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a || !sel) return;
      if (a.dataset.act === 'route') {
        T.rpc(APP, 'route', { workshop: sel.route }).then((res) => {
          if (!res.ok) return;
          T.post('waypoint', { x: res.x, y: res.y });
          T.toast(T.t('ui_workshop_title'), T.t('ui_workshop_toast_route'), 'pin');
        });
      } else if (a.dataset.act === 'cancel') {
        const order = sel;
        T.confirm({ title: T.t('ui_workshop_cancel_q', { id: order.id }), text: cancelText(order), label: T.t('ui_workshop_cancel'), danger: true }).then((yes) => {
          if (!yes) return;
          T.rpc(APP, 'cancel', { id: order.id }).then((res) => {
            if (!res.ok) T.toast(T.t('ui_workshop_title'), res.text || T.t('ui_workshop_cancel_failed'), 'wrench');
            L.refresh();
          });
        });
      } else if (a.dataset.act === 'bank') {
        T.go('bank');
      } else if (a.dataset.act === 'garage') {
        if (T.garageSelect) T.garageSelect(sel.plate);
        T.go('garage');
      }
    });
    return el;
  };

  T.tick[APP] = () => {
    if (V.mode === 'tuning') { askTuner(); return; }
    if (V.mode !== 'board') L.refresh();
  };
  // te_mechanic billed or closed an order (client/main.lua): reload now instead of at the next tick.
  T.ping[APP] = () => { if (st.app === APP && V.mode === 'mine') L.refresh(); };
})(window);
