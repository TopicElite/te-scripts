(function (global) {
  'use strict';

  var TEA = global.TEA;
  var esc = TEA.esc;
  var el = document.getElementById('hud');
  var st = null;
  var timer = null;

  function tick() {
    if (!st) return;
    var now = Date.now();
    var center = el.querySelector('[data-h="center"]');
    if (now < st.liveAt) {
      if (center && !st.banner) center.innerHTML = '<div class="tea-count">' + Math.ceil((st.liveAt - now) / 1000) + '</div>';
    } else if (center && !st.banner && !st.out) {
      center.innerHTML = '';
    }
    var t = el.querySelector('[data-h="time"]');
    if (t) t.textContent = TEA.clock((st.endsAt - Math.max(now, st.liveAt)) / 1000);
  }

  function aliveCounts() {
    var red = 0, blue = 0;
    ((TEA.lastLobby && TEA.lastLobby.players) || []).forEach(function (p) {
      if (p.alive) { if (p.team === 'red') red++; else blue++; }
    });
    return { red: red, blue: blue };
  }

  function render() {
    var a = aliveCounts();
    el.innerHTML =
      '<div class="tea-top">' +
        '<div class="tea-chip tea-chip--red"><span class="tea-swatch tea-swatch--red"></span><span class="te-meta">' + TEA.t('ui_red') + '</span><span class="tea-big" data-h="aliveRed">' + a.red + '</span></div>' +
        '<div class="tea-chip"><span class="tea-score" data-h="score">' + st.score.red + ' : ' + st.score.blue + '</span></div>' +
        '<div class="tea-chip"><span class="tea-time" data-h="time">--:--</span><span class="te-meta">' + TEA.t('ui_round_') + st.round + '/' + st.rounds + '</span></div>' +
        '<div class="tea-chip tea-chip--blue"><span class="tea-big" data-h="aliveBlue">' + a.blue + '</span><span class="te-meta">' + TEA.t('ui_blue') + '</span><span class="tea-swatch tea-swatch--blue"></span></div>' +
      '</div>' +
      '<div class="tea-feed" data-h="feed"></div>' +
      '<div class="tea-center" data-h="center"></div>' +
      '<div class="tea-hitmark" data-h="hitmark"></div>' +
      '<div class="tea-hint" data-h="hint"></div>' +
      '<div class="tea-bottom">' +
        '<div class="tea-chip tea-chip--' + st.team + '"><span class="te-meta">' + TEA.t('ui_team_') + TEA.teamLabel(st.team) + '</span></div>' +
        '<div class="tea-chip"><span class="te-meta">' + TEA.t('ui_hits_left') + '</span><span class="tea-big" data-h="hits">' + st.hitsLeft + '</span></div>' +
        '<div class="tea-chip"><span class="te-meta">' + TEA.t('ui_ammo') + '</span><span class="tea-big" data-h="ammo">' + (st.ammo === 0 ? '∞' : st.ammo) + '</span></div>' +
      '</div>';
  }

  function set(key, html) {
    var n = el.querySelector('[data-h="' + key + '"]');
    if (n) n.innerHTML = html;
  }

  TEA.hud = {
    start: function (d) {
      st = {
        team: d.team, round: d.round, rounds: d.rounds, score: d.score, hitsLeft: d.hitsLeft, ammo: d.ammo,
        liveAt: Date.now() + d.countdown * 1000, endsAt: Date.now() + (d.countdown + d.duration) * 1000, out: false, banner: false
      };
      el.hidden = false;
      render();
      clearInterval(timer);
      timer = setInterval(tick, 250);
      tick();
    },
    lobby: function (lobby) {
      if (!st) return;
      var a = aliveCounts();
      set('aliveRed', a.red);
      set('aliveBlue', a.blue);
      if (lobby && lobby.score) set('score', lobby.score.red + ' : ' + lobby.score.blue);
    },
    hits: function (d) {
      if (!st) return;
      st.hitsLeft = d.left;
      set('hits', d.left);
    },
    ammo: function (d) { if (st) set('ammo', d.ammo); },
    hitmark: function (d) {
      var n = el.querySelector('[data-h="hitmark"]');
      if (!n) return;
      n.classList.toggle('is-out', !!d.out);
      n.classList.add('is-on');
      setTimeout(function () { n.classList.remove('is-on'); }, 160);
    },
    out: function () {
      if (!st) return;
      st.out = true;
      set('center', '<div class="tea-banner"><div class="tea-banner__title">' + TEA.t('ui_hit') + '</div><div class="te-meta">' + TEA.t('ui_you_are_out_and_watching') + '</div></div>');
      setTimeout(function () { if (st && !st.banner) set('center', ''); }, 2500);
    },
    spectate: function (d) {
      if (!st) return;
      set('hint', d.active ? '<div class="tea-chip"><span class="te-key">←</span><span class="te-key">→</span><span class="te-meta">' +
        (d.name ? TEA.t('ui_you_are_watching_') + esc(d.name) + TEA.t('ui_you_are_watching_post') : TEA.t('ui_overview_switch_players')) + '</span>' +
        '<span class="te-key">⌫</span><span class="te-meta">' + TEA.t('ui_leave_the_arena') + '</span></div>' : '');
    },
    feed: function (d) {
      var host = el.querySelector('[data-h="feed"]');
      if (!host) return;
      var row = document.createElement('div');
      row.className = 'tea-chip';
      row.innerHTML = (d.shooter ? '<span class="tea-name--' + d.shooterTeam + '">' + esc(d.shooter) + '</span><span class="te-meta">' + TEA.t('ui_shot_hits') + '</span>' : '') +
        '<span class="tea-name--' + d.victimTeam + '">' + esc(d.victim) + '</span>' + (d.shooter ? '' : '<span class="te-meta">' + TEA.t('ui_is_out') + '</span>');
      host.prepend(row);
      setTimeout(function () { row.style.opacity = '0'; setTimeout(function () { row.remove(); }, 320); }, 5000);
      while (host.children.length > 6) host.lastChild.remove();
    },
    roundEnd: function (d) {
      if (!st) return;
      st.banner = true;
      st.score = d.score;
      set('score', d.score.red + ' : ' + d.score.blue);
      set('center', '<div class="tea-banner"><div class="tea-banner__title">' +
        (d.winner ? TEA.t('ui_round_to_team_') + TEA.teamLabel(d.winner) : TEA.t('ui_round_drawn')) + '</div><div class="te-meta te-num">' +
        d.score.red + ' : ' + d.score.blue + '</div></div>');
      set('hint', '');
    },
    hide: function () {
      st = null;
      clearInterval(timer);
      el.hidden = true;
      el.innerHTML = '';
    }
  };
})(window);
