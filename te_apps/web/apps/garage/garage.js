(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'garage';
  const L = T.loader(APP, 'list');
  const V = { filter: 'all', sel: null, labels: {}, asked: {} };
  const WHERE_ICON = { garage: 'pin', out: 'car', impound: 'alert', workshop: 'wrench' };
  const whereName = (w) => T.t('ui_garage_where_' + w);
  const FILTERS = [['all', 'ui_garage_filter_all'], ['garage', 'ui_garage_where_garage'], ['out', 'ui_garage_where_out'], ['workshop', 'ui_garage_filter_workshop'], ['impound', 'ui_garage_where_impound']];

  const modelName = (v) => V.labels[v.model] || v.model || T.t('ui_garage_vehicle');
  const title = (v) => v.nick || modelName(v);
  const iconOf = (v) => (v.kind === 'bike' ? 'bike' : 'car');
  const place = (v) => v.place || (v.where === 'out' ? T.t('ui_garage_not_parked') : v.where === 'impound' ? T.t('ui_garage_impound_release') : whereName(v.where));

  const askLabels = (vehicles) => {
    const models = [...new Set(vehicles.map((v) => v.model).filter((m) => m && !V.asked[m]))];
    if (!models.length) return;
    models.forEach((m) => { V.asked[m] = true; });
    T.post('vehicleLabels', { models }).then((labels) => {
      if (!labels || typeof labels !== 'object') return;
      Object.assign(V.labels, labels);
      if (st.open && (st.app === APP || st.app === 'workshop')) T.render();
    });
  };
  T.askVehicleLabels = askLabels;

  T.garageSelect = (plate) => { V.sel = plate; V.filter = 'all'; };
  T.garageLabel = (model) => V.labels[model] || null;

  T.views[APP] = () => {
    L.ensure(20000);
    if (!L.data) return T.h('<div class="ga"></div>').appendChild(L.failed ? T.state(esc(T.t('ui_garage_load_failed')), L.retry) : T.state(esc(T.t('ui_garage_loading')))).parentNode;
    const all = L.data.vehicles;
    askLabels(all);
    const list = all.filter((v) => V.filter === 'all' || v.where === V.filter);
    const sel = all.find((v) => v.plate === V.sel) || list[0] || null;
    const meter = (label, value) => `<div class="ga-meter"><span>${label}</span><div><i style="width:${Number(value) || 0}%" class="${value < 30 ? 'is-low' : value < 60 ? 'is-mid' : ''}"></i></div><b>${Number(value) || 0} %</b></div>`;
    const tuv = (v) => { const d = T.dateOf(v.tuv); return d ? T.date(d, { day: '2-digit', month: '2-digit', year: 'numeric' }) : null; };
    const tuvExpired = (v) => { const d = T.dateOf(v.tuv); return !!d && d.getTime() < Date.now(); };

    const el = T.h(`<div class="ga">
      <header class="ga-top"><div class="ga-title">${ic('car')}${esc(T.t('ui_garage_title'))}</div>
        <div class="ga-filters">${FILTERS.map((f) => `<button class="${V.filter === f[0] ? 'is-on' : ''}" data-gf="${f[0]}">${esc(T.t(f[1]))} <i>${f[0] === 'all' ? all.length : all.filter((v) => v.where === f[0]).length}</i></button>`).join('')}</div></header>
      <div class="ga-body">
        <div class="ga-list">${list.map((v) => `<button class="ga-card ${sel && v.plate === sel.plate ? 'is-on' : ''}" data-veh="${esc(v.plate)}">
          <div class="ga-card__img">${ic(iconOf(v))}</div>
          <div class="ga-card__main"><b>${esc(title(v))}</b><span class="ga-sub">${v.nick ? esc(modelName(v)) + ' · ' : ''}${esc(v.plate)}</span>
            <span class="ga-where ga-where--${v.where}">${ic(WHERE_ICON[v.where])}${esc(place(v))}</span></div>
          ${v.fuel != null ? `<div class="ga-fuel"><i style="height:${Number(v.fuel) || 0}%"></i></div>` : ''}</button>`).join('') || `<div class="ga-sub" style="padding:20px">${esc(T.t(all.length ? 'ui_garage_filter_empty' : 'ui_garage_none'))}</div>`}</div>
        ${sel ? `<section class="ga-detail">
          <div class="ga-hero"><div class="ga-hero__img">${ic(iconOf(sel))}</div>
            <div><span class="ws-plate"><i>San Andreas</i>${esc(sel.plate)}</span><h2>${esc(title(sel))}</h2><span class="ga-sub">${esc(modelName(sel))}</span></div></div>
          <div class="ga-status ga-where--${sel.where}">${ic(WHERE_ICON[sel.where])}<div><b>${esc(whereName(sel.where))}</b><span>${esc(place(sel))}</span></div>
            ${sel.where === 'garage' && sel.garage ? `<button class="ga-btn" data-act="route">${esc(T.t('ui_garage_route'))}</button>` : ''}${sel.where === 'workshop' && !T.phone ? `<button class="ga-btn" data-act="order">${esc(T.t('ui_garage_order'))}</button>` : ''}</div>
          <div class="ga-cols">${sel.fuel != null ? `<div class="ga-box"><div class="ga-box__h">${esc(T.t('ui_garage_condition'))}</div>${meter(esc(T.t('ui_garage_fuel')), sel.fuel)}${meter(esc(T.t('ui_garage_engine')), sel.engine)}${meter(esc(T.t('ui_garage_body')), sel.body)}</div>` : ''}
            <div class="ga-box"><div class="ga-box__h">${esc(T.t('ui_garage_data'))}</div>
              ${sel.km > 0 ? `<div class="ga-kv"><span>${esc(T.t('ui_garage_mileage'))}</span><b>${esc(T.t('ui_garage_km', { n: T.num(Math.round(sel.km)) }))}</b></div>` : ''}
              ${L.data.inspection ? `<div class="ga-kv"><span>${esc(T.t('ui_garage_inspection_until'))}</span><b class="${tuvExpired(sel) ? 'ga-red' : ''}">${tuv(sel) ? esc(tuv(sel)) + (tuvExpired(sel) ? ' (' + esc(T.t('ui_garage_expired')) + ')' : '') : esc(T.t('ui_garage_not_set'))}</b></div>` : ''}
              ${sel.shared == null ? '' : `<div class="ga-kv"><span>${esc(T.t('ui_garage_keys_shared'))}</span><b>${esc(sel.shared > 0 ? T.t(sel.shared === 1 ? 'ui_garage_shared_with_one' : 'ui_garage_shared_with_other', { n: sel.shared }) : T.t('ui_garage_shared_nobody'))}</b></div>`}</div></div>
          <p class="ga-fine">${esc(T.t('ui_garage_fine'))}</p>
        </section>` : '<section class="ga-detail"></section>'}
      </div>
    </div>`);

    el.addEventListener('click', (e) => {
      const f = e.target.closest('[data-gf]');
      if (f) { V.filter = f.dataset.gf; V.sel = null; T.render(); return; }
      const v = e.target.closest('[data-veh]');
      if (v) { V.sel = v.dataset.veh; T.render(); return; }
      const a = e.target.closest('[data-act]');
      if (!a || !sel) return;
      if (a.dataset.act === 'route') {
        T.rpc(APP, 'route', { garage: sel.garage }).then((res) => {
          if (!res.ok) { T.toast(T.t('ui_garage_title'), T.t('ui_garage_no_route'), 'pin'); return; }
          T.post('waypoint', { x: res.x, y: res.y });
          T.toast(T.t('ui_garage_title'), T.t('ui_garage_route_set'), 'pin');
        });
      } else if (a.dataset.act === 'order') {
        T.go('workshop', sel.order);
      }
    });
    return el;
  };

  T.tick[APP] = () => L.refresh();
})(window);
