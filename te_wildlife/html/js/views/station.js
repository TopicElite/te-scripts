/* ---------------------------------------------------------------------------
   Ranger station. The sections on the left, the content on the right:
     License register  all holders, searchable, revoking through a dialog
     Protection        protected or huntable per species, switch from a grade on
     Alerts            poaching and roadkill, set a waypoint
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEW = global.TEW;
  var esc = TEW.esc;

  var root, data, area, query, dialog, sending;

  var AREAS = [
    { id: 'register', label: TEW.t('ui_license_register'), icon: 'card' },
    { id: 'species', label: TEW.t('ui_species_protection'), icon: 'paw' },
    { id: 'incidents', label: TEW.t('ui_alerts'), icon: 'alert' }
  ];

  function nav() {
    return '<aside class="te-sidebar tew-nav" data-te-mesh data-mesh-density="1.6"><div class="te-sidebar__head"><span class="te-label">' + TEW.t('ui_sections') + '</span></div>' +
      AREAS.map(function (a) {
        var sub = '';
        if (a.id === 'register') sub = (data.register || []).length + TEW.t('ui_pre_holders');
        if (a.id === 'incidents' && (data.incidents || []).length) sub = data.incidents.length + (data.incidents.length === 1 ? TEW.t('ui_pre_alert') : TEW.t('ui_pre_alerts'));
        return '<div class="te-item' + (a.id === area ? ' is-selected' : '') + '" data-area="' + a.id + '" tabindex="0">' +
          '<span class="te-item__icon" data-icon="' + a.icon + '"></span><div class="te-item__main">' +
          '<div class="te-item__title">' + esc(a.label) + '</div>' +
          (sub ? '<div class="te-item__sub"><span class="te-item__sub-text">' + esc(sub) + '</span></div>' : '') +
          '</div></div>';
      }).join('') + '</aside>';
  }

  /* ---------------- License register ---------------- */

  function registerView() {
    var types = data.types || [];
    var q = (query || '').toLowerCase();
    var list = (data.register || []).filter(function (p) { return !q || p.name.toLowerCase().indexOf(q) !== -1; });

    var head = '<tr><th>' + TEW.t('ui_name') + '</th>' + types.map(function (t) { return '<th>' + esc(t.label) + '</th>'; }).join('') +
      (data.rights.licenses ? '<th></th>' : '') + '</tr>';

    var rows = list.map(function (p) {
      return '<tr><td><div class="te-table__primary">' + esc(p.name) + '</div></td>' +
        types.map(function (t) {
          var l = p.licenses[t.type];
          if (!l) return '<td><span class="tew-muted-cell">' + TEW.t('ui_none') + '</span></td>';
          var text = l.expires ? TEW.t('ui_until_') + TEW.date(l.expires) : TEW.t('ui_valid');
          return '<td>' + TEW.status(text, l.soon ? 'warn' : '') + '</td>';
        }).join('') +
        (data.rights.licenses
          ? '<td class="te-table__actions"><button type="button" class="te-btn te-btn--ghost te-btn--sm" data-revoke="' + p.ref + '"><span>' + TEW.t('ui_revoke') + '</span></button></td>'
          : '') + '</tr>';
    }).join('');

    var table = rows
      ? '<div class="te-table-wrap" style="padding:var(--te-s2) var(--te-pad-panel) var(--te-s4)"><table class="te-table"><thead>' + head + '</thead><tbody>' + rows + '</tbody></table></div>'
      : '<div class="te-empty"><span data-icon="card"></span><div class="te-empty__title">' +
        (q ? TEW.t('ui_nobody_with_this_name') : TEW.t('ui_no_licenses_issued_yet')) + '</div>' +
        '<div class="te-empty__text">' + TEW.t('ui_licenses_are_issued_in_the_field_by_a_li') + '</div></div>';

    return '<div class="tew-bar"><label class="te-field"><span data-icon="search"></span>' +
      '<input data-search placeholder="' + esc(TEW.t('ui_search_name')) + ' …" value="' + esc(query || '') + '" aria-label="' + esc(TEW.t('ui_search_name')) + '"></label></div>' +
      '<div class="te-rail"></div>' + table;
  }

  function revokeDialog() {
    var person = null;
    (data.register || []).forEach(function (p) { if (String(p.ref) === String(dialog.ref)) person = p; });
    if (!person) return '';

    var buttons = (data.types || []).filter(function (t) { return person.licenses[t.type]; }).map(function (t) {
      return '<button type="button" class="te-btn te-btn--danger" data-revoke-type="' + esc(t.type) + '"' + (sending ? ' disabled' : '') + '>' +
        '<span>' + esc(t.label) + ' entziehen</span></button>';
    }).join('');

    return '<div class="te-scrim te-enter te-enter--in"><div class="te-modal te-enter te-enter--in">' +
      '<div class="te-modal__head"><div class="te-h3">' + TEW.t('ui_revoke_the_license_of_') + esc(person.name) + TEW.t('ui_') + '</div>' +
      '<p class="te-modal__desc">' + TEW.t('ui_the_person_loses_the_license_at_once_and') + '</p></div>' +
      '<div class="te-modal__foot"><button type="button" class="te-btn te-btn--ghost" data-dialog-close><span>' + TEW.t('ui_cancel') + '</span></button>' +
      buttons + '</div></div></div>';
  }

  /* ---------------- Protection ---------------- */

  function speciesView() {
    var rows = (data.species || []).map(function (s) {
      var sub = s.by ? TEW.t('ui_changed_by_') + esc(s.by) + (s.at ? TEW.t('ui_pre_on_') + TEW.date(s.at) : '') : TEW.t('ui_default');
      if (!s.enabled) sub += TEW.t('ui_pre_does_not_occur_right_now');

      var action = data.rights.protection
        ? '<button type="button" class="te-btn te-btn--secondary te-btn--sm" data-protect="' + esc(s.id) + '" data-value="' + (!s.protected) + '"' + (sending ? ' disabled' : '') + '>' +
          '<span>' + (s.protected ? TEW.t('ui_release_for_hunting') : TEW.t('ui_put_under_protection')) + '</span></button>'
        : '';

      return '<div class="te-item tew-item--static">' +
        '<div class="te-item__main"><div class="te-item__title">' + esc(s.label) + '</div>' +
        '<div class="te-item__sub"><span class="te-item__sub-text">' + sub + '</span></div></div>' +
        (s.protected ? TEW.status(TEW.t('ui_protected'), 'warn') : TEW.status(TEW.t('ui_huntable'))) + action + '</div>';
    }).join('');

    var note = data.rights.protection
      ? TEW.t('ui_killing_a_protected_species_raises_a_poa')
      : TEW.t('ui_killing_a_protected_species_raises_a_poa_2');

    return '<div class="tew-bar"><span class="te-meta">' + note + '</span></div><div class="te-rail"></div>' +
      '<div class="te-list tew-scroll">' + rows + '</div>';
  }

  /* ---------------- Alerts ---------------- */

  function incidentsView() {
    var list = data.incidents || [];
    if (!list.length) {
      return '<div class="te-empty"><span data-icon="alert"></span><div class="te-empty__title">' + TEW.t('ui_no_alerts_since_the_last_server_start') + '</div>' +
        '<div class="te-empty__text">' + TEW.t('ui_poaching_and_roadkill_show_up_here_and_a') + '</div></div>';
    }

    var rows = list.map(function (i) {
      var chip = i.kind === 'poaching' ? TEW.status(TEW.t('ui_poaching'), 'alert') : TEW.status(TEW.t('ui_roadkill'), 'warn');
      return '<tr><td class="te-num">' + TEW.time(i.at) + '</td><td>' + chip + '</td>' +
        '<td><div class="te-table__primary">' + esc(i.text) + '</div><div class="te-table__secondary">' + esc(i.area) + '</div></td>' +
        '<td class="te-table__actions"><button type="button" class="te-btn te-btn--secondary te-btn--sm" data-waypoint="' + i.id + '">' +
        '<span data-icon="pin"></span><span class="te-btn__sep"></span><span>' + TEW.t('ui_on_the_map') + '</span></button></td></tr>';
    }).join('');

    return '<div class="te-table-wrap" style="padding:var(--te-s3) var(--te-pad-panel) var(--te-s4)"><table class="te-table">' +
      '<thead><tr><th>' + TEW.t('ui_time') + '</th><th>' + TEW.t('ui_species') + '</th><th>' + TEW.t('ui_note') + '</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>';
  }

  /* ---------------- Frame ---------------- */

  function render(keepFocus) {
    var content = area === 'species' ? speciesView() : area === 'incidents' ? incidentsView() : registerView();
    var wasIn = root.firstChild && root.firstChild.classList && root.firstChild.classList.contains('te-enter--in');

    root.innerHTML = '<div class="te-panel tew-panel--station' + (wasIn ? ' te-enter te-enter--in' : '') + '">' +
      TEW.masthead({
        icon: 'tree', accent: true, title: TEW.t('ui_ranger_station_2'), sub: TEW.t('ui_ranger'),
        ctx: [{ label: TEW.t('ui_officer'), value: data.me.name || '' }, { label: TEW.t('ui_grade'), value: data.me.rank || '' }]
      }) +
      '<div class="te-panel__body">' + nav() + '<div class="te-panel__content">' + content + '</div></div>' +
      (dialog ? revokeDialog() : '') + '</div>';

    TEW.refresh();

    if (keepFocus) {
      var input = root.querySelector('[data-search]');
      if (input) { input.focus(); input.setSelectionRange(input.value.length, input.value.length); }
    }
  }

  function findIncident(id) {
    var found = null;
    (data.incidents || []).forEach(function (i) { if (String(i.id) === String(id)) found = i; });
    return found;
  }

  function act(name, payload, apply) {
    if (sending) return;
    sending = true;
    render();

    TEW.call(name, payload).then(function (answer) {
      sending = false;
      if (TEW.report(answer)) apply(answer);
      render();
    });
  }

  function onClick(ev) {
    var t = ev.target;

    var areaEl = t.closest('[data-area]');
    if (areaEl) { area = areaEl.getAttribute('data-area'); dialog = null; return render(); }

    var revoke = t.closest('[data-revoke]');
    if (revoke) { dialog = { ref: revoke.getAttribute('data-revoke') }; return render(); }

    if (t.closest('[data-dialog-close]')) { dialog = null; return render(); }

    var revokeType = t.closest('[data-revoke-type]');
    if (revokeType && dialog) {
      return act('station:revoke', { ref: dialog.ref, type: revokeType.getAttribute('data-revoke-type') }, function (answer) {
        dialog = null;
        if (answer.register) data.register = answer.register;
      });
    }

    var protect = t.closest('[data-protect]');
    if (protect) {
      return act('station:protect', {
        species: protect.getAttribute('data-protect'),
        protected: protect.getAttribute('data-value') === 'true'
      }, function (answer) { if (answer.species) data.species = answer.species; });
    }

    var waypoint = t.closest('[data-waypoint]');
    if (waypoint) {
      var incident = findIncident(waypoint.getAttribute('data-waypoint'));
      if (incident) TEW.call('station:waypoint', incident.coords);
    }
  }

  function onInput(ev) {
    if (!ev.target.matches('[data-search]')) return;
    query = ev.target.value;
    render(true);
  }

  function onKey(ev) {
    var item = ev.target.closest && ev.target.closest('[data-area]');
    if (item && (ev.key === 'Enter' || ev.key === ' ')) { ev.preventDefault(); item.click(); }
  }

  TEW.views.station = {
    mount: function (el, d) {
      root = el; data = d; area = 'register'; query = ''; dialog = null; sending = false;
      root.addEventListener('click', onClick);
      root.addEventListener('input', onInput);
      root.addEventListener('keydown', onKey);
      render();
    },
    update: function (d) { data = d; render(); },
    unmount: function () {
      root.removeEventListener('click', onClick);
      root.removeEventListener('input', onInput);
      root.removeEventListener('keydown', onKey);
    }
  };
})(window);
