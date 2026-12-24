(function (global) {
  'use strict';

  var TEA = global.TEA;
  var root = document.getElementById('app');
  var current = null;

  function teardown() {
    if (!current) return;
    if (current.view.unmount) current.view.unmount();
    global.TEMesh.unmount(root);
    TEA.activeModal = null;
    root.innerHTML = '';
    current = null;
  }

  TEA.refresh = function (el) {
    global.TEIcons.mount(el || root);
    global.TEMesh.mount(el || root);
    global.TEMesh.refresh();
  };

  TEA.show = function (name, data) {
    var view = TEA.views[name];
    if (!view) return;
    teardown();
    current = { name: name, view: view };
    view.mount(root, data || {});
    var panel = root.querySelector('.te-panel');
    if (panel) TEA.enter(panel);
    global.TEVisibility.set(true);
  };

  TEA.hide = function () {
    teardown();
    global.TEVisibility.set(false);
  };

  TEA.close = function () {
    TEA.hide();
    TEA.call('close', {});
  };

  root.addEventListener('click', function (ev) {
    if (ev.target.closest('[data-close]')) TEA.close();
  });

  document.addEventListener('keydown', function (ev) {
    if (ev.key !== 'Escape' || !current) return;
    ev.stopPropagation();
    if (TEA.activeModal) { TEA.activeModal.close(); return; }
    TEA.close();
  });

  var HANDLERS = {
    browser: function (d) { TEA.me = d.me; TEA.canTest = !!d.canTest; TEA.show('browser', d); },
    room: function (d) { TEA.me = d.me; TEA.lastLobby = d.lobby; if (d.canTest !== undefined) TEA.canTest = !!d.canTest; TEA.show('room', d); },
    lobby: function (d) {
      TEA.me = d.me;
      TEA.lastLobby = d.lobby;
      if (current && current.name === 'room' && current.view.update) current.view.update(d);
    },
    results: function (d) { TEA.me = d.me; TEA.hud.hide(); TEA.show('results', d); },
    close: function () { TEA.hide(); },
    hudLobby: function (d) { TEA.lastLobby = d; TEA.hud.lobby(d); },
    hudStart: function (d) { TEA.hide(); TEA.hud.start(d); },
    hudHits: function (d) { TEA.hud.hits(d); },
    hudAmmo: function (d) { TEA.hud.ammo(d); },
    hudHitmarker: function (d) { TEA.hud.hitmark(d); },
    hudOut: function () { TEA.hud.out(); },
    hudSpectate: function (d) { TEA.hud.spectate(d); },
    hudFeed: function (d) { TEA.hud.feed(d); },
    hudRoundEnd: function (d) { TEA.hud.roundEnd(d); },
    hudHide: function () { TEA.hud.hide(); }
  };

  global.addEventListener('message', function (ev) {
    var msg = ev.data || {};
    var fn = HANDLERS[msg.action];
    if (fn) fn(msg.data || {});
  });

  global.TEVisibility.mount(root);
  global.TEVisibility.set(false);

  if (TEA.isBrowser()) {
    var options = { teamSize: [1, 2, 3, 4, 5, 6, 8, 10], rounds: [1, 3, 5, 7], roundTime: [3, 5, 8, 10], hits: [1, 2, 3], ammo: [0, 50, 100, 200, 300] };
    var defaults = { teamSize: 5, rounds: 3, roundTime: 5, hits: 1, ammo: 0 };
    var demoLobby = {
      id: 1, name: 'Friday round', host: 1, private: false, state: 'waiting', round: 0, score: { red: 0, blue: 0 },
      settings: { teamSize: 4, rounds: 3, roundTime: 5, hits: 1, ammo: 200 },
      players: [
        { id: 1, name: 'Alex Dev', team: 'red', ready: true, host: true, alive: false, hits: 0, outs: 0 },
        { id: 2, name: 'Mark Tomsen', team: 'red', ready: true, host: false, alive: false, hits: 0, outs: 0 },
        { id: 3, name: 'Lena Brook', team: 'blue', ready: false, host: false, alive: false, hits: 0, outs: 0 }
      ]
    };
    TEA.mocks.refresh = function () {
      return { me: 1, canTest: true, options: options, defaults: defaults, lobbies: [
        { id: 1, name: 'Friday round', hostName: 'Alex Dev', private: false, state: 'waiting', settings: demoLobby.settings, red: 2, blue: 1 },
        { id: 2, name: 'Clan-Training', hostName: 'Lena', private: true, state: 'running', settings: defaults, red: 5, blue: 5 }
      ] };
    };
    TEA.mocks.create = function () { return { ok: true, lobby: demoLobby }; };
    TEA.mocks.join = function () { return { ok: true, lobby: demoLobby }; };
    var view = (global.location.hash || '#browser').slice(1);
    if (view === 'room') HANDLERS.room({ lobby: demoLobby, me: 1, options: options });
    else if (view === 'hud') {
      TEA.lastLobby = { players: [{ team: 'red', alive: true }, { team: 'red', alive: true }, { team: 'blue', alive: true }] };
      HANDLERS.hudStart({ team: 'red', round: 2, rounds: 3, score: { red: 1, blue: 0 }, duration: 300, countdown: 3, hitsLeft: 1, ammo: 200 });
      setTimeout(function () { HANDLERS.hudFeed({ shooter: 'Mark Tomsen', shooterTeam: 'red', victim: 'Lena Brook', victimTeam: 'blue' }); }, 1500);
    } else if (view === 'results') {
      HANDLERS.results({ me: 1, result: { winner: 'red', mvp: 'Mark Tomsen', score: { red: 2, blue: 1 }, players: [
        { name: 'Alex Dev', team: 'red', hits: 4, outs: 1 }, { name: 'Mark Tomsen', team: 'red', hits: 6, outs: 0 }, { name: 'Lena Brook', team: 'blue', hits: 3, outs: 3 }] } });
    } else HANDLERS.browser(TEA.mocks.refresh());
  }
})(window);
