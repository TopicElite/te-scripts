(function () {
  'use strict';
  var P = window.Phone, S = P.S, hud = document.getElementById('camhud'), flash = document.getElementById('camflash'), note = document.getElementById('camnote');
  var inGame = typeof window.GetParentResourceName === 'function';
  var C = { on: false, selfie: false, zoom: 1, video: false, land: false, live: null, raf: 0, rec: null, w: 0, h: 0 };
  var canvas = document.createElement('canvas'), gl = null, crop = null, samp = null, timer = null;
  var full = null, tiny = null, view = [0, 0, 1, 1], px = new Uint8Array(16 * 16 * 4), dark = 0, held = 0;
  canvas.id = 'camView';
  var screenEl = document.getElementById('screen'), layer = document.createElement('div');
  layer.className = 'camlayer';
  layer.innerHTML = '<div class="camlayer__box"></div>';
  layer.firstChild.appendChild(canvas);
  screenEl.insertBefore(layer, document.getElementById('view'));
  function place() {
    var shown = C.on && S.open && S.app === 'camera' && !S.locked;
    layer.classList.toggle('is-on', shown);
    layer.classList.toggle('is-land', C.land);
    layer.style.setProperty('--sw', screenEl.clientWidth + 'px'); layer.style.setProperty('--sh', screenEl.clientHeight + 'px');
  }

  function say(text) {
    note.textContent = text;
    note.classList.add('is-on');
    clearTimeout(timer);
    timer = setTimeout(function () { note.classList.remove('is-on'); }, 2200);
  }

  function initGl() {
    if (gl) return true;
    gl = canvas.getContext('webgl', { antialias: false, depth: false, stencil: false, alpha: false, preserveDrawingBuffer: true });
    if (!gl) return false;
    var tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 255, 255]));
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.MIRRORED_REPEAT);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    var make = function (type, src) { var s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return s; };
    var prog = gl.createProgram();
    gl.attachShader(prog, make(gl.VERTEX_SHADER, 'attribute vec2 a; varying vec2 v; uniform vec4 c; void main(){ v = (a * 0.5 + 0.5) * c.zw + c.xy; gl_Position = vec4(a, 0.0, 1.0); }'));
    gl.attachShader(prog, make(gl.FRAGMENT_SHADER, 'precision mediump float; varying vec2 v; uniform sampler2D t; void main(){ gl_FragColor = texture2D(t, v); }'));
    gl.linkProgram(prog);
    gl.useProgram(prog);
    var buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    var loc = gl.getAttribLocation(prog, 'a');
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    samp = gl.getUniformLocation(prog, 't');
    gl.uniform1i(samp, 0);
    crop = gl.getUniformLocation(prog, 'c');
    return true;
  }
  function target(w, h) {
    var t = gl.createTexture(), f = gl.createFramebuffer();
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.bindFramebuffer(gl.FRAMEBUFFER, f);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0);
    var ok = gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.activeTexture(gl.TEXTURE0);
    return ok ? { f: f, t: t, w: w, h: h } : null;
  }
  function targets() {
    if (full && full.w === C.w && full.h === C.h) return;
    if (full) { gl.deleteFramebuffer(full.f); gl.deleteTexture(full.t); }
    if (!tiny) tiny = target(16, 16);
    full = tiny ? target(C.w, C.h) : null;
    if (full) { gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, full.t); gl.activeTexture(gl.TEXTURE0); }
    dark = 0; held = 0;
  }
  function size() {
    var dpr = window.devicePixelRatio || 1, sw = Math.round(window.innerWidth * dpr), sh = Math.round(window.innerHeight * dpr);
    var want = C.land ? 16 / 9 : 9 / 16, have = sw / sh;
    var fx = Math.min(1, want / have), fy = Math.min(1, have / want);
    var w = Math.round(sw * fx), h = Math.round(sh * fy), k = Math.min(1, 1920 / Math.max(w, h));
    C.w = Math.max(2, Math.round(w * k / 2) * 2); C.h = Math.max(2, Math.round(h * k / 2) * 2);
    if (canvas.width !== C.w || canvas.height !== C.h) { canvas.width = C.w; canvas.height = C.h; }
    view = [(1 - fx) / 2, (1 - fy) / 2, fx, fy];
    if (gl) { gl.viewport(0, 0, C.w, C.h); gl.uniform4f(crop, view[0], view[1], view[2], view[3]); targets(); }
  }
  function draw() {
    if (!gl) return;
    if (!full || !tiny) { gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4); return; }
    gl.bindFramebuffer(gl.FRAMEBUFFER, full.f);
    gl.viewport(0, 0, C.w, C.h);
    gl.uniform1i(samp, 0);
    gl.uniform4f(crop, view[0], view[1], view[2], view[3]);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    gl.bindFramebuffer(gl.FRAMEBUFFER, tiny.f);
    gl.viewport(0, 0, 16, 16);
    gl.uniform1i(samp, 1);
    gl.uniform4f(crop, 0, 0, 1, 1);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    gl.readPixels(0, 0, 16, 16, gl.RGBA, gl.UNSIGNED_BYTE, px);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    var now = 0;
    for (var i = 0; i < px.length; i += 4) if (!px[i] && !px[i + 1] && !px[i + 2]) now++;
    if (now - dark >= 16 && held < 8) { held++; return; }
    dark = now; held = 0;
    gl.viewport(0, 0, C.w, C.h);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }
  function loop() { draw(); C.raf = requestAnimationFrame(loop); }
  function probe() {
    if (!C.on || !gl) return;
    var px = new Uint8Array(4);
    held = 8;
    draw();
    if (full) gl.bindFramebuffer(gl.FRAMEBUFFER, full.f);
    gl.readPixels(C.w >> 1, C.h >> 1, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
    if (full) gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    C.live = !(px[0] === 0 && px[1] === 0 && px[2] === 255);
    if (!C.live && inGame) { stopLoop(); document.body.classList.add('is-camera-full'); }
  }
  function stopLoop() { cancelAnimationFrame(C.raf); C.raf = 0; }

  function upload(kind, blob, name) {
    return P.post('mediaUrl', { kind: kind }).then(function (url) {
      if (!url) return null;
      var form = new FormData();
      form.append('file', blob, name);
      return fetch(url, { method: 'POST', body: form }).then(function (x) { return x.json(); }).then(function (j) { return (j && j.data && j.data.url) || null; });
    }).catch(function () { return null; });
  }
  P.upload = upload;

  function keep(kind, blob, name, video) {
    var front = C.selfie;
    return upload(kind, blob, name).then(function (link) {
      if (!link) return false;
      return P.post('photoSave', { link: link, selfie: front, video: video === true });
    });
  }
  function photo() {
    if (C.live !== true) { P.post('camera', { op: 'shot' }); return; }
    draw();
    canvas.toBlob(function (blob) {
      if (!blob) { say(T("The photo could not be saved")); return; }
      keep('image', blob, 'foto.jpg', false).then(function (ok) { say(ok ? T("Photo saved") : T("The photo could not be saved")); });
    }, 'image/jpeg', 0.92);
  }
  function recClock() {
    var el = document.getElementById('camRec'); if (!el || !C.rec) return;
    var s = Math.floor((Date.now() - C.rec.at) / 1000);
    el.textContent = Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2);
  }
  function recStop() { if (C.rec) { try { C.rec.rec.stop(); } catch (e) { C.rec = null; } } }
  function recStart() {
    if (C.live !== true || !canvas.captureStream || !window.MediaRecorder) { say(T("Video is not possible here")); return; }
    var stream = canvas.captureStream(30), mic = null;
    var go = function () {
      var type = ['video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm'].filter(function (t) { return MediaRecorder.isTypeSupported(t); })[0];
      var rec, chunks = [];
      try { rec = new MediaRecorder(stream, { mimeType: type, videoBitsPerSecond: 2500000, audioBitsPerSecond: 64000 }); } catch (e) { say(T("Video is not possible here")); return; }
      C.rec = { rec: rec, at: Date.now() };
      rec.ondataavailable = function (e) { if (e.data && e.data.size) chunks.push(e.data); };
      rec.onstop = function () {
        var r = C.rec; C.rec = null;
        if (r) clearInterval(r.tick);
        if (mic) mic.getTracks().forEach(function (t) { t.stop(); });
        if (S.app === 'camera') P.render();
        if (!chunks.length) return;
        say(T("Saving video …"));
        keep('video', new Blob(chunks, { type: 'video/webm' }), 'video.webm', true).then(function (ok) { say(ok ? T("Video saved") : T("The video could not be saved")); });
      };
      rec.start(1000);
      C.rec.tick = setInterval(function () { recClock(); if (C.rec && Date.now() - C.rec.at > 30000) recStop(); }, 500);
      if (S.app === 'camera') P.render();
    };
    var md = navigator.mediaDevices;
    if (!md || !md.getUserMedia) return go();
    P.getMic().then(function (m) { mic = m; m.getAudioTracks().forEach(function (t) { stream.addTrack(t); }); go(); }, go);
  }

  function label() { return (C.liveMode ? 'Live' : C.video ? 'Video' : T("Photo")) + (C.selfie ? (' ' + T("· Selfie")) : ''); }
  P.camCanvas = function () { return C.on && C.live === true ? canvas : null; };
  P.VIEWS.camera = function () {
    if (!C.on) return ('<section class="appwin camapp"><div class="empty">' + T("Opening camera …") + '</div></section>');
    return '<section class="appwin camapp' + (C.land ? ' is-land' : '') + '"><div class="camapp__box">' +
      '<div class="camapp__top"><b>' + label() + '</b><span>' + TEUI.fmt.number(Number(C.zoom) || 1, { locale: T.dateLocale(), decimals: 1 }) + 'x</span></div>' +
      (C.rec ? '<div class="camapp__rec"><i></i><span id="camRec">0:00</span></div>' : '') +
      (P.Live ? P.Live.overlay() : '') + '<div class="camapp__shut' + (C.video || C.liveMode ? ' is-video' : '') + (C.rec || (P.Live && P.Live.on()) ? ' is-rec' : '') + '"><i></i></div></div></section>';
  };
  var after = P.afterRender;
  P.afterRender = function () {
    if (after) after();
    place();
    var win = document.querySelector('#view .camapp'); if (!win) return;
    win.style.setProperty('--sw', win.clientWidth + 'px'); win.style.setProperty('--sh', win.clientHeight + 'px');
    recClock();
  };
  function hints() {
    hud.innerHTML = '<b>' + label() + ('</b><span><kbd>' + T("Left mouse button") + '</kbd>') + (C.liveMode ? (P.Live && P.Live.on() ? T("End stream") : T("Go live")) : C.video ? (C.rec ? T("Stop") : T("Record")) : T("Photo")) + '</span><span><kbd>R</kbd>' + (C.liveMode ? T("Photo") : C.video ? (S.data.live ? 'Live' : T("Photo")) : 'Video') + '</span><span><kbd>Q</kbd>' + (C.land ? T("Portrait") : T("Landscape")) + '</span><span><kbd>G</kbd>Selfie</span>' + (C.selfie ? ('<span><kbd>W</kbd>' + T("Walk") + '</span><span><kbd>' + T("Mouse") + '</kbd>' + T("Turn") + '</span>') : '') + ('<span><kbd>' + T("Mouse wheel") + '</kbd><kbd>↑</kbd><kbd>↓</kbd>Zoom</span><span><kbd>' + T("Backspace") + '</kbd>' + T("Back") + '</span>');
  }
  function start() {
    C.on = true; C.live = null;
    document.body.classList.remove('is-camera-full');
    if (initGl()) { size(); if (!C.raf) loop(); setTimeout(probe, 700); }
    else { C.live = false; if (inGame) document.body.classList.add('is-camera-full'); }
  }
  function stop() {
    if (!C.on) return;
    C.on = false; C.liveMode = false; if (P.Live) P.Live.stop(); recStop(); stopLoop(); place();
    document.body.classList.remove('is-camera', 'is-camera-full');
    document.getElementById('phone').classList.remove('is-land');
  }

  var open = P.ACT.open;
  P.ACT.open = function (d) {
    open(d);
    if (d.id === 'camera') { P.post('camera', { op: 'open', mode: P.camWant || null }); P.camWant = null; }
  };

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'camera') {
      if (m.state !== true) { stop(); if (S.app === 'camera') { P.ACT.home({}); P.render(); } return; }
      var turned = C.land !== (m.land === true);
      if (C.rec && (turned || !m.video)) recStop();
      if (C.liveMode && m.live !== true && P.Live) P.Live.stop();
      C.liveMode = m.live === true;
      C.selfie = m.selfie === true; C.zoom = Number(m.zoom) || 1; C.video = m.video === true; C.land = m.land === true;
      document.body.classList.add('is-camera');
      document.getElementById('phone').classList.toggle('is-land', C.land);
      if (!C.on) start(); else if (turned) size();
      hints();
      if (S.app === 'camera') P.render();
    } else if (m.type === 'cameraTrigger') {
      if (C.liveMode) { if (P.Live) P.Live.toggle(); } else if (!C.video) photo(); else if (C.rec) recStop(); else recStart();
      setTimeout(hints, 50);
    } else if (m.type === 'cameraFlash') {
      flash.classList.remove('is-on');
      void flash.offsetWidth;
      flash.classList.add('is-on');
    } else if (m.type === 'cameraShot') {
      say(m.ok ? T("Photo saved") : T("The photo could not be saved"));
    } else if (m.type === 'close') {
      stop();
    }
  });
  window.addEventListener('resize', function () { if (C.on) size(); });
})();
