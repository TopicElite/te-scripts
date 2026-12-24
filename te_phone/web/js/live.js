(function () {
  'use strict';
  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic;
  var L = { on: false, busy: false, peers: {}, stream: null, mic: null, count: 0, says: [], watch: null };
  var screen = document.getElementById('screen'), box = document.createElement('div');
  box.className = 'live'; box.id = 'live';
  screen.insertBefore(box, document.getElementById('banner'));

  function toast(text) {
    var b = document.getElementById('banner'); if (!b) return;
    b.innerHTML = '<div class="note">' + P.noteHtml({ app: 'camera', title: 'Live', text: text }) + '</div>'; b.classList.add('is-on');
    setTimeout(function () { b.classList.remove('is-on'); }, 2600);
  }
  function signal(to, data) { P.rpc('liveSignal', { to: to, data: data }); }
  function saysHtml() { return L.says.slice(-4).map(function (s) { return '<div><b>' + esc(s.who) + '</b> ' + esc(s.text) + '</div>'; }).join(''); }
  function heart() {
    var host = L.watch ? box : document.querySelector('#view .camapp__box'); if (!host) return;
    var el = document.createElement('i'); el.className = 'live__heart'; el.innerHTML = ic('heart'); el.style.right = (18 + Math.random() * 40) + 'px';
    host.appendChild(el); setTimeout(function () { el.remove(); }, 1500);
  }

  /* ---------- Sending ---------- */
  function dropPeer(id) { var pc = L.peers[id]; if (pc) { try { pc.close(); } catch (e) { } delete L.peers[id]; } }
  function stop(silent) {
    if (!L.on && !L.busy) return;
    L.on = false; L.busy = false; L.count = 0; L.says = [];
    Object.keys(L.peers).forEach(dropPeer);
    if (L.mic) { L.mic.getTracks().forEach(function (t) { t.stop(); }); L.mic = null; }
    L.stream = null;
    P.rpc('liveStop');
    if (!silent && S.open && S.app === 'camera') P.render();
  }
  function start() {
    var canvas = P.camCanvas && P.camCanvas();
    if (!canvas || !canvas.captureStream || !window.RTCPeerConnection) { toast(T("Going live is not possible here.")); return; }
    if (L.on || L.busy) return;
    L.busy = true;
    var go = function () {
      P.rpc('liveStart', {}).then(function (r) {
        L.busy = false;
        if (!r || !r.ok) { toast(r && r.why === 'off' ? T("Going live is not possible here.") : T("The stream could not be started.")); return; }
        L.on = true; L.name = r.name; L.link = r.connection;
        if (S.app === 'camera') P.render();
      });
    };
    L.stream = canvas.captureStream(20);
    var silent = function () { toast(T("No microphone found, you stream without sound.")); go(); };
    P.getMic().then(function (m) {
      var tracks = m.getAudioTracks();
      if (!tracks.length) { silent(); return; }
      L.mic = m; tracks.forEach(function (t) { t.enabled = true; L.stream.addTrack(t); }); go();
    }, silent);
  }
  function offer(viewer) {
    dropPeer(viewer);
    var pc = L.peers[viewer] = new RTCPeerConnection(L.link);
    L.stream.getTracks().forEach(function (t) { pc.addTrack(t, L.stream); });
    pc.onicecandidate = function (e) { if (e.candidate) signal(viewer, { ice: e.candidate }); };
    pc.createOffer().then(function (o) { return pc.setLocalDescription(o); }).then(function () { signal(viewer, { sdp: pc.localDescription }); }).catch(function () { dropPeer(viewer); });
  }

  /* ---------- Watching ---------- */
  function draw() {
    var w = L.watch;
    box.classList.toggle('is-on', !!w);
    if (!w) { box.innerHTML = ''; return; }
    if (!box.firstChild) {
      box.innerHTML = ('<video id="liveVideo" autoplay playsinline></video><div class="live__top"><span class="live__badge">LIVE</span><b id="liveName"></b><span class="live__count" id="liveCount"></span><button data-act="live-sound" id="liveSound" title="' + T("Sound") + '"></button><button data-act="live-close" title="' + T("Close") + '">') + ic('x') + '</button></div>' +
        ('<div class="live__says" id="liveSays"></div><form class="live__form" data-form="live-say"><input name="t" maxlength="120" placeholder="' + T("Comment") + '" autocomplete="off"><button type="button" data-act="live-heart" title="' + T("Send a heart") + '">') + ic('heart') + '</button></form>';
    }
    document.getElementById('liveName').textContent = w.name + (w.title ? ' · ' + w.title : '');
    document.getElementById('liveCount').textContent = w.count + (w.count === 1 ? (' ' + T("Viewers")) : (' ' + T("Viewers")));
    document.getElementById('liveSays').innerHTML = saysHtml();
    soundBtn();
  }
  function soundBtn() {
    var b = document.getElementById('liveSound'), v = document.getElementById('liveVideo'); if (!b || !v) return;
    var off = v.muted || !v.srcObject || !v.srcObject.getAudioTracks().length;
    b.innerHTML = ic(off ? 'mute' : 'spk'); b.classList.toggle('is-off', off);
  }
  function play(v, sound) {
    v.muted = !sound;
    v.volume = (S.set.vol == null ? 80 : S.set.vol) / 100;
    return v.play().then(soundBtn, function () {
      if (!sound) return;
      v.muted = true;
      v.play().catch(function () { });
      soundBtn();
      toast(T("Tap the speaker to turn the sound on."));
    });
  }
  function close(quiet) {
    var w = L.watch; if (!w) return;
    L.watch = null; L.says = [];
    if (w.pc) { try { w.pc.close(); } catch (e) { } }
    if (!quiet) P.rpc('liveLeave');
    draw();
  }
  function watch(id) {
    if (L.on) { toast(T("You are streaming yourself.")); return; }
    if (!window.RTCPeerConnection) { toast(T("Going live is not possible here.")); return; }
    close();
    P.rpc('liveJoin', { id: id }).then(function (r) {
      if (!r || !r.ok) { toast(r && r.why === 'full' ? T("The stream is full.") : T("The stream has ended.")); return; }
      L.says = [];
      L.watch = { id: id, name: r.name, title: r.title, count: r.count, link: r.connection, pc: null };
      draw();
    });
  }
  function answer(from, data) {
    var w = L.watch; if (!w || w.id !== from) return;
    if (data.sdp) {
      if (w.pc) { try { w.pc.close(); } catch (e) { } }
      var pc = w.pc = new RTCPeerConnection(w.link);
      pc.ontrack = function (e) {
        var v = document.getElementById('liveVideo'); if (!v) return;
        var ms = e.streams[0];
        if (!ms) { ms = v.srcObject || new MediaStream(); ms.addTrack(e.track); }
        if (v.srcObject !== ms) v.srcObject = ms;
        play(v, true);
      };
      pc.onicecandidate = function (e) { if (e.candidate) signal(from, { ice: e.candidate }); };
      pc.setRemoteDescription(data.sdp).then(function () { return pc.createAnswer(); }).then(function (a) { return pc.setLocalDescription(a); }).then(function () { signal(from, { sdp: pc.localDescription }); }).catch(function () { toast(T("The connection failed.")); });
    } else if (data.ice && w.pc) { w.pc.addIceCandidate(data.ice).catch(function () { }); }
  }

  P.Live = {
    toggle: function () { if (L.on || L.busy) stop(); else start(); },
    stop: function () { stop(true); },
    watch: watch,
    on: function () { return L.on; },
    overlay: function () {
      if (!L.on) return '';
      return '<div class="live__top live__top--cam"><span class="live__badge">LIVE</span><b>' + esc(L.name || '') + '</b><span class="live__count">' + L.count + (' ' + T("Viewers") + '</span></div><div class="live__says live__says--cam">') + saysHtml() + '</div>';
    }
  };
  P.ACT['live-close'] = function () { close(); return true; };
  P.ACT['live-sound'] = function () { var v = document.getElementById('liveVideo'); if (v && v.srcObject) play(v, v.muted); return true; };
  P.ACT['live-heart'] = function () { P.rpc('liveHeart'); return true; };
  P.FORMS['live-say'] = function (form) { var t = form.elements.t.value.trim(); if (!t) return; form.elements.t.value = ''; P.rpc('liveSay', { text: t }); };

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'close') { close(); return; }
    if (m.type !== 'live' || !m.data) return;
    var d = m.data;
    if (d.type === 'viewer' && L.on) { L.count = d.count; offer(d.viewer); if (S.app === 'camera') P.render(); }
    else if (d.type === 'left' && L.on) { L.count = d.count; dropPeer(d.viewer); if (S.app === 'camera') P.render(); }
    else if (d.type === 'signal') {
      if (L.on && L.peers[d.from]) { var pc = L.peers[d.from]; if (d.data.sdp) pc.setRemoteDescription(d.data.sdp).catch(function () { }); else if (d.data.ice) pc.addIceCandidate(d.data.ice).catch(function () { }); }
      else answer(d.from, d.data);
    }
    else if (d.type === 'count' && L.watch) { L.watch.count = d.count; draw(); }
    else if (d.type === 'say') { L.says.push({ who: d.who, text: d.text }); if (L.says.length > 20) L.says.shift(); if (L.watch) draw(); else if (L.on && S.app === 'camera') P.render(); }
    else if (d.type === 'heart') heart();
    else if (d.type === 'ended' && L.watch && L.watch.id === d.id) { close(true); toast(T("The stream has ended.")); }
  });
})();
