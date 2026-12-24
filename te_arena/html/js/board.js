(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var texts = {};
  function t(key) { return texts[key] || key; }
  var state = { lobby: null, endsAt: 0, liveAt: 0, round: 0, rounds: 0, banner: null, bannerUntil: 0 };

  function clock(s) {
    s = Math.max(0, Math.round(s));
    var m = Math.floor(s / 60);
    return (m < 10 ? '0' : '') + m + ':' + (s % 60 < 10 ? '0' : '') + (s % 60);
  }

  function counts(lobby) {
    var c = { red: 0, blue: 0, aliveRed: 0, aliveBlue: 0, readyRed: 0, readyBlue: 0 };
    (lobby.players || []).forEach(function (p) {
      var t = p.team === 'red' ? 'Red' : 'Blue';
      c[p.team] += 1;
      if (p.alive) c['alive' + t] += 1;
      if (p.ready || p.host) c['ready' + t] += 1;
    });
    return c;
  }

  function show(which) {
    $('idle').hidden = which !== 'idle';
    $('game').hidden = which !== 'game';
    $('banner').hidden = which !== 'banner';
  }

  function render() {
    var now = Date.now();
    if (state.banner && now < state.bannerUntil) {
      $('bannerTitle').textContent = state.banner.title;
      $('bannerSub').textContent = state.banner.sub || '';
      show('banner');
      return;
    }
    var l = state.lobby;
    if (!l) { show('idle'); return; }
    var c = counts(l);
    $('lobbyName').textContent = l.name || '';
    $('score').textContent = (l.score ? l.score.red : 0) + ' : ' + (l.score ? l.score.blue : 0);
    if (l.state === 'running') {
      $('aliveRed').textContent = c.aliveRed;
      $('aliveBlue').textContent = c.aliveBlue;
      $('labelRed').textContent = t('ui_board_in_play');
      $('labelBlue').textContent = t('ui_board_in_play');
      if (now < state.liveAt) $('time').textContent = t('ui_board_start_') + Math.ceil((state.liveAt - now) / 1000);
      else $('time').textContent = state.endsAt ? clock((state.endsAt - now) / 1000) : '--:--';
      $('round').textContent = t('ui_board_round_') + state.round + ' / ' + state.rounds;
    } else {
      $('aliveRed').textContent = c.red;
      $('aliveBlue').textContent = c.blue;
      $('labelRed').textContent = c.readyRed + t('ui_board_pre_ready');
      $('labelBlue').textContent = c.readyBlue + t('ui_board_pre_ready');
      $('time').textContent = t('ui_board_waiting');
      var s = l.settings || {};
      $('round').textContent = s.teamSize + t('ui_board_pre_against_') + s.teamSize + ' · ' + s.rounds + (s.rounds === 1 ? t('ui_board_pre_round') : t('ui_board_pre_rounds'));
    }
    show('game');
  }

  // Team names in capitals on the board (the German word for blue is kept in normal case in the locale file).
  function team(side) { return (side === 'red' ? t('ui_board_red') : t('ui_board_blue')).toUpperCase(); }

  window.addEventListener('message', function (ev) {
    var d = ev.data;
    if (typeof d === 'string') { try { d = JSON.parse(d); } catch (e) { return; } }
    if (!d || !d.type) return;
    if (d.type === 'theme') {
      if (window.TEUI) window.TEUI.theme(d.theme);
      return;
    }
    if (d.type === 'locale') {
      texts = d.texts || {};
      if (texts.ui_board_title) $('title').textContent = texts.ui_board_title;
      document.querySelector('.side--red .team').textContent = team('red');
      document.querySelector('.side--blue .team').textContent = team('blue');
    }
    if (d.type === 'lobby') state.lobby = d.lobby;
    if (d.type === 'clear') { state.lobby = null; state.banner = null; }
    if (d.type === 'round') {
      state.round = d.round; state.rounds = d.rounds;
      state.liveAt = Date.now() + d.countdown * 1000;
      state.endsAt = state.liveAt + d.duration * 1000;
      state.banner = null;
    }
    if (d.type === 'roundEnd') {
      state.banner = { title: d.winner ? t('ui_board_round_to_') + team(d.winner) : t('ui_board_round_drawn'), sub: d.score.red + ' : ' + d.score.blue };
      state.bannerUntil = Date.now() + 6500;
    }
    if (d.type === 'matchEnd') {
      state.banner = { title: d.winner ? t('ui_board_team_') + team(d.winner) + t('ui_board_pre_wins') : t('ui_board_draw'),
        sub: d.score.red + ' : ' + d.score.blue + (d.mvp ? t('ui_board_pre_best_player_') + d.mvp.toUpperCase() : '') };
      state.bannerUntil = Date.now() + 15000;
    }
    render();
  });

  setInterval(render, 250);
  render();
})();
