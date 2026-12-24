(function () {
  'use strict';
  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic;
  var U = { memos: null, rec: null, playing: null, audio: null, songs: null, cur: null, on: false, frame: null, hold: false };

  P.APPS.memos = { n: T("Voice memos"), i: 'wave', a: '#2f3130', b: '#0c0d0c', f: '#ff5a4d' };
  P.APPS.music = { n: T("Music"), i: 'music', a: '#ff6b81', b: '#d2214f' };

  function small(name, size) { return ic(name).replace('<svg', '<svg width="' + size + '" height="' + size + '"'); }
  function clock(s) { s = Math.max(0, Math.round(s)); return Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2); }
  function day(ts) { var d = new Date(ts * 1000); return d.toLocaleDateString(T.dateLocale(), { day: '2-digit', month: '2-digit', year: 'numeric' }); }
  function vol() { return (S.set.vol == null ? 80 : S.set.vol) / 100; }
  function toast(app, text) {
    var b = document.getElementById('banner'); if (!b) return;
    b.innerHTML = '<div class="note">' + P.noteHtml({ app: app, title: P.APPS[app].n, text: text }) + '</div>'; b.classList.add('is-on');
    setTimeout(function () { b.classList.remove('is-on'); }, 2600);
  }
  function fresh(app) { if (S.open && S.app === app) P.render(); }

  /* ---------- Voice memos ---------- */
  function loadMemos() { return P.rpc('memoList').then(function (r) { U.memos = r || []; }); }
  function memoOf(id) { return (U.memos || []).filter(function (m) { return String(m.id) === String(id); })[0]; }
  function memoStop() { if (U.audio) { U.audio.pause(); U.audio = null; } U.playing = null; }
  P.VIEWS.memos = function () {
    var rows = (U.memos || []).map(function (m) {
      var on = U.playing === m.id;
      return '<div class="row memo"><button class="memo__play' + (on ? ' is-on' : '') + '" data-act="memo-play" data-id="' + m.id + '" title="' + (on ? T("Pause") : T("Play")) + '">' + ic(on ? 'pause' : 'play') + '</button>' +
        '<button class="memo__main" data-act="memo-open" data-id="' + m.id + '"><div class="row__t">' + esc(m.name) + '</div><div class="row__s">' + day(m.at) + '</div></button><span class="row__m">' + clock(m.dur) + '</span></div>';
    }).join('');
    var foot = U.rec
      ? ('<div class="memo__foot is-rec"><span class="memo__time" id="memoTime">0:00</span><button class="memo__rec is-on" data-act="memo-stop" title="' + T("Stop recording") + '"><i></i></button><button class="lbtn" data-act="memo-cancel">' + T("Discard") + '</button></div>')
      : ('<div class="memo__foot"><button class="memo__rec" data-act="memo-rec" title="' + T("Record") + '"><i></i></button></div>');
    return ('<section class="appwin memos"><header class="appbar"><h2>' + T("Voice memos") + '</h2><span class="appbar__r"><button data-act="memo-mic" title="' + T("Choose microphone") + '">') + ic('mic') + '</button></span></header><div class="body">' +
      (!U.memos ? ('<div class="empty">' + T("Loading recordings …") + '</div>') : rows || '<div class="empty">' + small('wave', 44) + ('<b>' + T("No recordings") + '</b>' + T("Record a voice memo with the red button.") + '</div>')) + '</div>' + foot + '</section>';
  };
  function memoClock() { var el = document.getElementById('memoTime'); if (el && U.rec) el.textContent = clock((Date.now() - U.rec.at) / 1000); }
  function recStop(keep) { if (!U.rec) return; U.rec.keep = keep === true; try { U.rec.rec.stop(); } catch (e) { U.rec = null; fresh('memos'); } }
  function recStart() {
    if (U.rec) return;
    if (!navigator.mediaDevices || !window.MediaRecorder) { toast('memos', T("Recording is not possible here.")); return; }
    if ((U.memos || []).length >= 50) { toast('memos', T("You cannot keep more than 50 recordings. Delete one first.")); return; }
    memoStop();
    P.getMic().then(function (stream) {
      var rec = new MediaRecorder(stream), chunks = [];
      U.rec = { rec: rec, at: Date.now(), keep: false };
      rec.ondataavailable = function (e) { if (e.data && e.data.size) chunks.push(e.data); };
      rec.onstop = function () {
        var r = U.rec; U.rec = null;
        clearInterval(r.tick);
        stream.getTracks().forEach(function (t) { t.stop(); });
        fresh('memos');
        if (!r.keep || !chunks.length) return;
        var dur = Math.max(1, Math.round((Date.now() - r.at) / 1000));
        P.upload('audio', new Blob(chunks, { type: rec.mimeType || 'audio/webm' }), 'sprachmemo.webm').then(function (link) {
          if (!link) { toast('memos', T("The recording could not be saved.")); return; }
          P.rpc('memoSave', { link: link, dur: dur }).then(function (list) {
            if (!Array.isArray(list)) { toast('memos', T("The recording could not be saved.")); return; }
            U.memos = list; fresh('memos');
          });
        });
      };
      rec.start();
      U.rec.tick = setInterval(function () { memoClock(); if (U.rec && Date.now() - U.rec.at > 300000) recStop(true); }, 500);
      fresh('memos');
    }).catch(function () { toast('memos', T("No access to the microphone.")); });
  }
  Object.assign(P.ACT, {
    'memo-mic': function () { P.ACT.open({ id: 'settings' }); P.ACT['set-mic'](); return true; },
    'memo-rec': function () { recStart(); return true; },
    'memo-stop': function () { recStop(true); return true; },
    'memo-cancel': function () { recStop(false); return true; },
    'memo-play': function (d) {
      var m = memoOf(d.id); if (!m) return true;
      if (U.playing === m.id) { memoStop(); return; }
      memoStop();
      if (U.on) pause();
      U.audio = new Audio(m.link); U.audio.volume = vol(); U.playing = m.id;
      U.audio.onended = U.audio.onerror = function () { U.audio = null; U.playing = null; fresh('memos'); };
      U.audio.play().catch(function () { U.audio = null; U.playing = null; fresh('memos'); });
    },
    'memo-open': function (d) {
      var m = memoOf(d.id); if (!m) return true;
      P.sheet(('<form class="csheet--form" data-form="memo-name"><h3 style="margin-left:0">' + T("Voice memo") + '</h3><input type="hidden" name="id" value="') + m.id + ('"><label class="field"><span>' + T("Name") + '</span><input name="name" maxlength="50" value="') + esc(m.name) + '" autocomplete="off"></label>' +
        ('<div class="csheet__acts"><button class="lbtn lbtn--go">' + T("Save name") + '</button></div></form>') +
        '<div class="share__ways share__ways--mid">' + P.tile('memo-play', '#5aa9ff', '#1f6fe0', U.playing === m.id ? 'pause' : 'play', U.playing === m.id ? T("Pause") : T("Listen"), 'data-id="' + m.id + '"') + P.tile('memo-share', '#9aa3b2', '#5b6474', 'share', T("Share"), 'data-id="' + m.id + '"') + P.tile('memo-delete', '#ff7a6b', '#d0342c', 'trash', T("Delete"), 'data-id="' + m.id + '"') + '</div>');
      return true;
    },
    'memo-share': function (d) { var m = memoOf(d.id); if (m && P.share) P.share({ kind: 'voice', title: m.name, voice: { src: m.link, dur: m.dur } }); return true; },
    'memo-delete': function (d) { P.closeSheet(); if (U.playing === +d.id) memoStop(); P.rpc('memoDelete', { id: +d.id }).then(function (list) { if (Array.isArray(list)) U.memos = list; fresh('memos'); }); return true; }
  });
  P.FORMS['memo-name'] = function (form) {
    P.rpc('memoRename', { id: +form.elements.id.value, name: form.elements.name.value.trim() }).then(function (list) { P.closeSheet(); if (Array.isArray(list)) U.memos = list; fresh('memos'); });
  };

  /* ---------- Music ---------- */
  var WHY = { link: T("That is not a YouTube link."), notfound: T("There is no video for this link."), limit: T("You cannot add more than 100 songs."), twice: T("The song is already in your list.") };
  function loadSongs() { return P.rpc('songList').then(function (r) { U.songs = r || []; }); }
  function songOf(id) { return (U.songs || []).filter(function (s) { return String(s.id) === String(id); })[0]; }
  function thumb(s) { return 'https://i.ytimg.com/vi/' + encodeURIComponent(s.video) + '/mqdefault.jpg'; }
  function command(func, args) { if (U.frame && U.frame.contentWindow) U.frame.contentWindow.postMessage(JSON.stringify({ event: 'command', func: func, args: args || [] }), '*'); }
  function drop() { if (U.frame) { U.frame.remove(); U.frame = null; } U.on = false; U.cur = null; U.hold = false; }
  function pause() { command('pauseVideo'); U.on = false; fresh('music'); }
  function play(song) {
    if (S.streamer) { toast('music', T("Music stays off in streamer mode.")); return; }
    memoStop();
    if (U.frame) U.frame.remove();
    var f = document.createElement('iframe');
    f.className = 'musicframe'; f.allow = 'autoplay; encrypted-media'; f.title = T("Music");
    f.src = 'https://www.youtube.com/embed/' + encodeURIComponent(song.video) + '?autoplay=1&enablejsapi=1&controls=0&playsinline=1&rel=0&origin=' + encodeURIComponent(location.origin);
    f.addEventListener('load', function () {
      f.contentWindow.postMessage(JSON.stringify({ event: 'listening', id: 1, channel: 'widget' }), '*');
      command('setVolume', [Math.round(vol() * 100)]);
      command('playVideo');
    });
    document.body.appendChild(f);
    U.frame = f; U.cur = song.id; U.on = true; U.hold = false;
  }
  function step(dir) {
    var list = U.songs || [], i = list.indexOf(songOf(U.cur));
    if (!list.length) return drop();
    play(list[(i + dir + list.length) % list.length]);
  }
  P.VIEWS.music = function () {
    var cur = songOf(U.cur);
    var rows = (U.songs || []).map(function (s) {
      var on = cur && cur.id === s.id;
      return '<div class="row song' + (on ? ' is-on' : '') + '"><button class="song__main" data-act="song-play" data-id="' + s.id + '"><img class="song__img" src="' + esc(thumb(s)) + '" alt="" loading="lazy"><span><div class="row__t">' + esc(s.title) + '</div><div class="row__s">' + esc(s.author || 'YouTube') + '</div></span></button>' +
        '<button class="song__x" data-act="song-delete" data-id="' + s.id + ('" title="' + T("Remove from the list") + '">') + ic('x') + '</button></div>';
    }).join('');
    var now = cur ? '<div class="now"><img class="now__img" src="' + esc(thumb(cur)) + '" alt=""><div class="now__t">' + esc(cur.title) + '</div><div class="now__s">' + esc(cur.author || 'YouTube') + '</div>' +
      ('<div class="now__acts"><button data-act="song-prev" title="' + T("Back") + '">') + ic('prev') + '</button><button class="now__go" data-act="song-toggle" title="' + (U.on ? T("Pause") : T("Play")) + '">' + ic(U.on ? 'pause' : 'play') + ('</button><button data-act="song-next" title="' + T("Next") + '">') + ic('next') + '</button></div></div>' : '';
    return ('<section class="appwin music"><header class="appbar"><h2>' + T("Music") + '</h2><span class="appbar__r"><button data-act="song-new" title="' + T("Add song") + '">') + ic('plus') + '</button></span></header><div class="body">' +
      (S.streamer ? ('<div class="music__hint">' + T("Music stays off in streamer mode.") + '</div>') : '') + now +
      (!U.songs ? ('<div class="empty">' + T("Loading songs …") + '</div>') : rows || '<div class="empty">' + small('music', 44) + ('<b>' + T("No music yet") + '</b>' + T("Add a song with its YouTube link using the plus.") + '</div>')) + '<div style="height:30px"></div></div></section>';
  };
  Object.assign(P.ACT, {
    'song-new': function () { P.sheet(('<form class="csheet--form" data-form="song-add"><h3 style="margin-left:0">' + T("Add song") + '</h3><label class="field"><span>' + T("YouTube link") + '</span><input name="link" maxlength="200" placeholder="https://youtu.be/…" autocomplete="off" spellcheck="false"></label><div class="field__msg" id="songMsg"></div><div class="csheet__acts"><button class="lbtn lbtn--go">' + T("Add") + '</button></div></form>')); return true; },
    'song-play': function (d) { var s = songOf(d.id); U.bad = 0; if (s) play(s); },
    'song-toggle': function () {
      if (U.on) { pause(); return true; }
      if (S.streamer) { toast('music', T("Music stays off in streamer mode.")); return true; }
      if (U.frame) { command('playVideo'); U.on = true; } else if (songOf(U.cur)) play(songOf(U.cur));
    },
    'song-next': function () { step(1); },
    'song-prev': function () { step(-1); },
    'song-delete': function (d) { if (U.cur === +d.id) drop(); P.rpc('songDelete', { id: +d.id }).then(function (list) { if (Array.isArray(list)) U.songs = list; fresh('music'); }); }
  });
  P.FORMS['song-add'] = function (form) {
    var msg = document.getElementById('songMsg'); if (msg) msg.textContent = T("Looking for the song …");
    P.rpc('songAdd', { link: form.elements.link.value.trim() }).then(function (r) {
      if (r && r.ok) { U.songs = r.list; P.closeSheet(); fresh('music'); return; }
      var m = document.getElementById('songMsg'); if (m) m.textContent = WHY[r && r.why] || T("That did not work right now.");
    });
  };
  P.musicNow = function () { var s = songOf(U.cur); return s ? { title: s.title, author: s.author || 'YouTube', thumb: thumb(s), on: U.on } : null; };
  function fresh2() { if (P.ccRefresh) P.ccRefresh(); }

  window.addEventListener('message', function (e) {
    if (U.frame && e.source === U.frame.contentWindow) {
      var d; try { d = typeof e.data === 'string' ? JSON.parse(e.data) : e.data; } catch (err) { return; }
      if (!d) return;
      if (d.event === 'onError') { toast('music', T("This song cannot be played here.")); U.bad = (U.bad || 0) + 1; if (U.bad >= (U.songs || []).length) { drop(); fresh('music'); } else step(1); return; }
      var state = d.info && d.info.playerState;
      if (state === 0) step(1);
      else if (state === 1) { U.bad = 0; if (!U.on && !U.hold) { U.on = true; fresh('music'); fresh2(); } }
      else if (state === 2 && U.on && !U.hold) { U.on = false; fresh('music'); fresh2(); }
      return;
    }
    var m = e.data || {};
    if (m.type === 'settings' || m.type === 'open') command('setVolume', [Math.round(vol() * 100)]);
  });
  window.addEventListener('phone-streamer', function (e) { if (e.detail && U.frame) { drop(); fresh('music'); } });
  setInterval(function () {
    if (!U.frame) return;
    var busy = !!S.call;
    if (busy && U.on && !U.hold) { U.hold = true; command('pauseVideo'); }
    else if (!busy && U.hold) { U.hold = false; if (U.on) command('playVideo'); }
  }, 800);

  var open = P.ACT.open;
  P.ACT.open = function (d) {
    open(d);
    if (d.id === 'memos') loadMemos().then(function () { fresh('memos'); });
    else if (d.id === 'music') loadSongs().then(function () { fresh('music'); });
  };
  var after = P.afterRender;
  P.afterRender = function () { if (after) after(); memoClock(); };
})();
