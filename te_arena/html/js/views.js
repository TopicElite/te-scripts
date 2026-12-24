(function (global) {
  'use strict';

  var TEA = global.TEA;
  var esc = TEA.esc;

  function settingsLine(s) {
    return s.teamSize + TEA.t('ui_pre_against_') + s.teamSize + ' · ' + s.rounds + (s.rounds === 1 ? TEA.t('ui_pre_round') : TEA.t('ui_pre_rounds')) + ' · ' +
      s.roundTime + TEA.t('ui_pre_min_') + s.hits + (s.hits === 1 ? TEA.t('ui_pre_hit') : TEA.t('ui_pre_hits')) + ' · ' + TEA.ammoLabel(s.ammo);
  }

  function errorToast(res) {
    if (res && res.error) TEA.toast(res.error, 'error');
    else if (!res || !res.ok) TEA.toast(TEA.t('ui_that_did_not_work'), 'error');
  }

  /* Lobby list */
  (function () {
    var root = null, d = null;

    function render() {
      var list = d.lobbies || [];
      root.innerHTML = '<div class="te-panel tea-panel--browser">' +
        TEA.masthead({ title: TEA.t('ui_paintball_arena'), sub: list.length + (list.length === 1 ? TEA.t('ui_pre_lobby_open') : TEA.t('ui_pre_lobbies_open')), icon: 'people', accent: true }) +
        '<div class="tea-scroll" style="padding:var(--te-s2) var(--te-s3)"><div class="te-list">' +
        (list.length ? list.map(function (l) {
          var full = l.red + l.blue >= l.settings.teamSize * 2;
          return '<div class="te-item" data-lobby="' + l.id + '" data-private="' + (l.private ? 1 : 0) + '" tabindex="0">' +
            (l.private ? '<span class="te-item__icon" data-icon="lock"></span>' : '<span class="te-item__icon" data-icon="people"></span>') +
            '<div class="te-item__main"><div class="te-item__title">' + esc(l.name) + '</div>' +
            '<div class="te-item__sub"><span class="te-item__sub-text">' + esc(settingsLine(l.settings)) + '</span></div></div>' +
            (l.state === 'running' ? TEA.status(TEA.t('ui_match_running'), 'warn') : full ? TEA.status(TEA.t('ui_full'), 'alert') : TEA.status(TEA.t('ui_waiting'))) +
            '<span class="te-item__figure te-num">' + l.red + ' : ' + l.blue + '</span></div>';
        }).join('') : TEA.empty('people', TEA.t('ui_no_open_lobby'), TEA.t('ui_create_your_own_lobby_and_invite_others'))) +
        '</div></div>' +
        '<div class="tea-foot"><span class="te-meta">' + TEA.t('ui_red_blue') + '</span>' +
        '<button class="te-btn te-btn--ghost" data-act="refresh"><span>' + TEA.t('ui_refresh') + '</span></button>' +
        '<button class="te-btn te-btn--primary" data-act="create"><span>' + TEA.t('ui_create_lobby') + '</span></button></div></div>';
      TEA.refresh(root);
    }

    function join(id, isPrivate) {
      var go = function (code) {
        TEA.call('join', { id: id, code: code }).then(function (res) {
          if (res && res.ok) TEA.show('room', { lobby: res.lobby, me: TEA.me, options: d.options });
          else errorToast(res);
        });
      };
      if (!isPrivate) { go(''); return; }
      TEA.modal(root.querySelector('.te-panel'), {
        title: TEA.t('ui_private_lobby'), desc: TEA.t('ui_enter_the_code_you_got_from_the_lobby'), confirm: TEA.t('ui_join'),
        body: '<label class="te-field te-field--num"><input type="text" inputmode="numeric" maxlength="6" placeholder="Code"></label>',
        read: function (scrim) { return scrim.querySelector('input').value || false; }
      }).then(function (code) { if (code) go(code); });
    }

    function onClick(ev) {
      var row = ev.target.closest('[data-lobby]');
      if (row) { join(Number(row.dataset.lobby), row.dataset.private === '1'); return; }
      var b = ev.target.closest('[data-act]');
      if (!b) return;
      if (b.dataset.act === 'create') TEA.show('create', d);
      if (b.dataset.act === 'refresh') TEA.call('refresh', {}).then(function (res) { if (res) { d = res; render(); } });
    }

    TEA.views.browser = {
      mount: function (el, data) { root = el; d = data; render(); el.addEventListener('click', onClick); },
      unmount: function () { if (root) root.removeEventListener('click', onClick); root = null; }
    };
  })();

  /* Create lobby */
  (function () {
    var root = null, d = null, s = null, priv = false;

    function render() {
      var o = d.options;
      root.innerHTML = '<div class="te-panel tea-panel--browser">' +
        TEA.masthead({ title: TEA.t('ui_create_lobby'), sub: TEA.t('ui_you_can_change_the_settings_later'), icon: 'plus' }) +
        '<div class="tea-scroll"><div class="tea-section">' +
          '<div class="tea-opt" style="margin-bottom:var(--te-s4)"><span class="te-label">' + TEA.t('ui_name') + '</span>' +
          '<label class="te-field"><input type="text" maxlength="24" data-name placeholder="' + esc(TEA.t('ui_your_lobby')) + '" value="' + esc(s.name || '') + '"></label></div>' +
          '<div class="tea-grid">' +
            TEA.segment('teamSize', o.teamSize, s.teamSize, TEA.t('ui_players_per_team')) +
            TEA.segment('rounds', o.rounds, s.rounds, TEA.t('ui_rounds')) +
            TEA.segment('roundTime', o.roundTime, s.roundTime, TEA.t('ui_round_time_min')) +
            TEA.segment('hits', o.hits, s.hits, TEA.t('ui_hits_until_out')) +
            TEA.segment('ammo', o.ammo, s.ammo, TEA.t('ui_ammo'), function (v) { return Number(v) === 0 ? '∞' : v; }) +
            '<div class="tea-opt"><span class="te-label">' + TEA.t('ui_access') + '</span><div class="tea-inline">' +
              '<div class="te-segment" data-seg="private"><button type="button" data-val="0"' + (!priv ? ' class="is-active"' : '') + '>' + TEA.t('ui_open') + '</button>' +
              '<button type="button" data-val="1"' + (priv ? ' class="is-active"' : '') + '>' + TEA.t('ui_private') + '</button></div>' +
              (priv ? '<label class="te-field te-field--num tea-code"><input type="text" inputmode="numeric" maxlength="6" data-code placeholder="Code"></label>' : '') +
            '</div></div>' +
          '</div></div></div>' +
        '<div class="tea-foot"><button class="te-btn te-btn--ghost" data-act="back"><span>' + TEA.t('ui_back') + '</span></button>' +
        '<button class="te-btn te-btn--primary" data-act="create"><span>' + TEA.t('ui_create') + '</span></button></div></div>';
      TEA.refresh(root);
    }

    function onClick(ev) {
      var btn = ev.target.closest('[data-seg] button');
      if (btn) {
        var key = btn.parentNode.dataset.seg;
        var nameEl = root.querySelector('[data-name]');
        if (nameEl) s.name = nameEl.value;
        if (key === 'private') priv = btn.dataset.val === '1';
        else s[key] = Number(btn.dataset.val);
        render();
        return;
      }
      var b = ev.target.closest('[data-act]');
      if (!b) return;
      if (b.dataset.act === 'back') { TEA.show('browser', d); return; }
      var codeEl = root.querySelector('[data-code]');
      var payload = {
        name: root.querySelector('[data-name]').value,
        private: priv, code: codeEl ? codeEl.value : '',
        settings: { teamSize: s.teamSize, rounds: s.rounds, roundTime: s.roundTime, hits: s.hits, ammo: s.ammo }
      };
      TEA.call('create', payload).then(function (res) {
        if (res && res.ok) TEA.show('room', { lobby: res.lobby, me: TEA.me, options: d.options, code: priv ? payload.code : null });
        else errorToast(res);
      });
    }

    TEA.views.create = {
      mount: function (el, data) {
        root = el; d = data; priv = false;
        s = { teamSize: d.defaults.teamSize, rounds: d.defaults.rounds, roundTime: d.defaults.roundTime, hits: d.defaults.hits, ammo: d.defaults.ammo, name: '' };
        render(); el.addEventListener('click', onClick);
      },
      unmount: function () { if (root) root.removeEventListener('click', onClick); root = null; }
    };
  })();

  /* Lobby room */
  (function () {
    var root = null, d = null;

    function me() {
      var mine = null;
      (d.lobby.players || []).forEach(function (p) { if (p.id === d.me) mine = p; });
      return mine;
    }

    function teamCol(team) {
      var list = d.lobby.players.filter(function (p) { return p.team === team; });
      var size = d.lobby.settings.teamSize;
      return '<div class="tea-team"><div class="tea-team__head"><span class="tea-swatch tea-swatch--' + team + '"></span>' +
        '<span class="te-h3">' + TEA.t('ui_team_') + TEA.teamLabel(team) + '</span><span class="te-meta te-num">' + list.length + ' / ' + size + '</span></div>' +
        '<div class="te-list">' + (list.length ? list.map(function (p) {
          return '<div class="te-item' + (p.id === d.me ? ' is-selected' : '') + '"><div class="te-item__main"><div class="te-item__title">' + esc(p.name) + '</div>' +
            '<div class="te-item__sub">' + (p.host ? TEA.status(TEA.t('ui_host')) : '') + '</div></div>' +
            (d.lobby.state === 'running' ? (p.alive ? TEA.status(TEA.t('ui_in_play')) : TEA.status(TEA.t('ui_out'), 'alert')) :
              (p.ready || p.host ? TEA.status(TEA.t('ui_ready')) : TEA.status(TEA.t('ui_waiting'), 'warn'))) + '</div>';
        }).join('') : TEA.empty('person', TEA.t('ui_nobody_yet'), '')) + '</div></div>';
    }

    function render() {
      var l = d.lobby, mine = me(), isHost = l.host === d.me, s = l.settings, o = d.options;
      var waiting = l.state === 'waiting';
      var allReady = l.players.every(function (p) { return p.ready || p.host; });
      var both = l.players.some(function (p) { return p.team === 'red'; }) && l.players.some(function (p) { return p.team === 'blue'; });
      var canStart = l.test || (allReady && both);
      var ctx = [{ label: TEA.t('ui_score'), value: l.score.red + ' : ' + l.score.blue, num: true }];
      if (d.code) ctx.unshift({ label: TEA.t('ui_code'), value: d.code, num: true });
      root.innerHTML = '<div class="te-panel tea-panel--room">' +
        TEA.masthead({ title: l.name, sub: waiting ? TEA.t('ui_waiting_for_the_start') : TEA.t('ui_round_') + l.round + TEA.t('ui_pre_running'), icon: 'people', ctx: ctx }) +
        (isHost && waiting ? '<div class="tea-section"><div class="tea-grid">' +
          TEA.segment('teamSize', o.teamSize, s.teamSize, TEA.t('ui_players_per_team')) +
          TEA.segment('rounds', o.rounds, s.rounds, TEA.t('ui_rounds')) +
          TEA.segment('roundTime', o.roundTime, s.roundTime, TEA.t('ui_round_time_min')) +
          TEA.segment('hits', o.hits, s.hits, TEA.t('ui_hits_until_out')) +
          TEA.segment('ammo', o.ammo, s.ammo, TEA.t('ui_ammo'), function (v) { return Number(v) === 0 ? '∞' : v; }) +
          (TEA.canTest ? '<div class="tea-opt"><span class="te-label">' + TEA.t('ui_test_mode') + '</span><div class="te-segment" data-seg="test">' +
            '<button type="button" data-val="0"' + (!l.test ? ' class="is-active"' : '') + '>' + TEA.t('ui_off') + '</button>' +
            '<button type="button" data-val="1"' + (l.test ? ' class="is-active"' : '') + '>' + TEA.t('ui_on_5_practice_targets') + '</button></div></div>' : '') +
          '</div></div>'
          : '<div class="tea-section"><div class="tea-summary"><span class="te-meta">' + esc(settingsLine(s)) + '</span></div></div>') +
        '<div class="tea-teams">' + teamCol('red') + teamCol('blue') + '</div>' +
        '<div class="tea-foot"><span class="te-meta">' + (waiting ? (l.test ? TEA.t('ui_test_mode_alone_against_5_practice_targe') : isHost ? (both ? (allReady ? TEA.t('ui_everybody_is_ready') : TEA.t('ui_wait_until_everybody_is_ready')) : TEA.t('ui_both_teams_need_players')) : TEA.t('ui_the_host_starts_the_match')) : '') + '</span>' +
        '<button class="te-btn te-btn--ghost" data-act="leave"><span>' + TEA.t('ui_leave_the_arena') + '</span></button>' +
        (waiting ? '<button class="te-btn te-btn--secondary" data-act="team"><span>' + TEA.t('ui_to_team_') + TEA.teamLabel(mine && mine.team === 'red' ? 'blue' : 'red') + '</span></button>' : '') +
        (waiting && !isHost ? '<button class="te-btn ' + (mine && mine.ready ? 'te-btn--secondary' : 'te-btn--primary') + '" data-act="ready"><span>' + (mine && mine.ready ? TEA.t('ui_not_ready') : TEA.t('ui_ready')) + '</span></button>' : '') +
        (waiting && isHost ? '<button class="te-btn te-btn--primary" data-act="start"' + (canStart ? '' : ' disabled') + '><span>' + TEA.t('ui_start_match') + '</span></button>' : '') +
        '</div></div>';
      TEA.refresh(root);
    }

    function onClick(ev) {
      var btn = ev.target.closest('[data-seg] button');
      if (btn && btn.parentNode.dataset.seg === 'test') {
        TEA.call('test', { state: btn.dataset.val === '1' }).then(errorIfNeeded);
        return;
      }
      if (btn) {
        var s = Object.assign({}, d.lobby.settings);
        s[btn.parentNode.dataset.seg] = Number(btn.dataset.val);
        TEA.call('settings', s).then(errorIfNeeded);
        return;
      }
      var b = ev.target.closest('[data-act]');
      if (!b) return;
      var act = b.dataset.act, mine = me();
      if (act === 'leave') {
        TEA.modal(root.querySelector('.te-panel'), { title: TEA.t('ui_leave_the_arena_2'), desc: TEA.t('ui_you_go_back_up_to_the_entrance'), confirm: TEA.t('ui_leave'), danger: true })
          .then(function (yes) { if (yes) TEA.call('leave', {}); });
      }
      if (act === 'team') TEA.call('team', { team: mine && mine.team === 'red' ? 'blue' : 'red' }).then(errorIfNeeded);
      if (act === 'ready') TEA.call('ready', { ready: !(mine && mine.ready) }).then(errorIfNeeded);
      if (act === 'start') TEA.call('start', {}).then(function (res) { if (res && res.ok) TEA.hide(); else errorIfNeeded(res); });
    }

    function errorIfNeeded(res) { if (res && !res.ok) errorToast(res); }

    TEA.views.room = {
      mount: function (el, data) { root = el; d = data; render(); el.addEventListener('click', onClick); },
      update: function (data) { if (!root) return; d.lobby = data.lobby; if (data.me !== undefined) d.me = data.me; render(); },
      unmount: function () { if (root) root.removeEventListener('click', onClick); root = null; }
    };
  })();

  /* Final results */
  (function () {
    var root = null, d = null;

    function render() {
      var r = d.result;
      var players = (r.players || []).slice().sort(function (a, b) { return b.hits - a.hits; });
      var title = r.winner ? TEA.t('ui_team_') + TEA.teamLabel(r.winner) + TEA.t('ui_pre_wins') : TEA.t('ui_draw');
      root.innerHTML = '<div class="te-panel tea-panel--results">' +
        TEA.masthead({ title: title, sub: r.mvp ? TEA.t('ui_best_player_') + r.mvp : TEA.t('ui_match_over'), icon: 'star', accent: true,
          ctx: [{ label: TEA.t('ui_final_score'), value: r.score.red + ' : ' + r.score.blue, num: true }] }) +
        '<div class="tea-scroll"><div class="te-table-wrap"><table class="te-table"><thead><tr>' +
        '<th>' + TEA.t('ui_player') + '</th><th>' + TEA.t('ui_team') + '</th><th class="te-num">' + TEA.t('ui_hits') + '</th><th class="te-num">' + TEA.t('ui_out') + '</th></tr></thead><tbody>' +
        players.map(function (p) {
          return '<tr><td class="te-table__primary">' + esc(p.name) + '</td><td><span class="tea-inline"><span class="tea-swatch tea-swatch--' + p.team + '"></span>' +
            TEA.teamLabel(p.team) + '</span></td><td class="te-num">' + p.hits + '</td><td class="te-num">' + p.outs + '</td></tr>';
        }).join('') + '</tbody></table></div></div>' +
        '<div class="tea-foot"><button class="te-btn te-btn--primary" data-act="back"><span>' + TEA.t('ui_back_to_the_lobby') + '</span></button></div></div>';
      TEA.refresh(root);
    }

    function onClick(ev) {
      var b = ev.target.closest('[data-act]');
      if (b && b.dataset.act === 'back') {
        TEA.call('refresh', {}).then(function (res) {
          TEA.show('room', { lobby: TEA.lastLobby || d.result, me: d.me, options: res && res.options });
        });
      }
    }

    TEA.views.results = {
      mount: function (el, data) { root = el; d = data; render(); el.addEventListener('click', onClick); },
      unmount: function () { if (root) root.removeEventListener('click', onClick); root = null; }
    };
  })();
})(window);
