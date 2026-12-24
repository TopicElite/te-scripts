(function () {
  'use strict';

  var ctx = null, loops = {};
  function audio() {
    if (!ctx) { try { ctx = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) { return null; } }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }

  function tone(out, freq, start, length, type, level) {
    var a = ctx, osc = a.createOscillator(), gain = a.createGain();
    osc.type = type || 'sine'; osc.frequency.value = freq;
    gain.gain.setValueAtTime(0, start);
    gain.gain.linearRampToValueAtTime(level || 0.25, start + 0.015);
    gain.gain.setValueAtTime(level || 0.25, start + length - 0.03);
    gain.gain.linearRampToValueAtTime(0, start + length);
    osc.connect(gain); gain.connect(out);
    osc.start(start); osc.stop(start + length + 0.02);
  }

  var bus = null;
  function master() {
    if (bus) return bus;
    var a = ctx, comp = a.createDynamicsCompressor(), wet = a.createGain(), conv = a.createConvolver();
    var len = Math.floor(a.sampleRate * 1.2), buf = a.createBuffer(2, len, a.sampleRate);
    for (var c = 0; c < 2; c++) { var d = buf.getChannelData(c); for (var i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 3.4); }
    conv.buffer = buf; wet.gain.value = 0.14;
    comp.threshold.value = -16; comp.ratio.value = 4; comp.attack.value = 0.004; comp.release.value = 0.2;
    bus = a.createGain();
    bus.connect(comp); bus.connect(conv); conv.connect(wet); wet.connect(comp); comp.connect(a.destination);
    return bus;
  }
  var STEPS = { C: -9, D: -7, E: -5, F: -4, G: -2, A: 0, B: 2 };
  function hz(note) {
    var m = /^([A-G])(#?)(\d)$/.exec(note);
    return 440 * Math.pow(2, (STEPS[m[1]] + (m[2] ? 1 : 0) + (Number(m[3]) - 4) * 12) / 12);
  }
  function partial(out, freq, start, decay, level, type, attack) {
    var osc = ctx.createOscillator(), gain = ctx.createGain();
    osc.type = type || 'sine'; osc.frequency.value = freq;
    gain.gain.setValueAtTime(0.0001, start);
    gain.gain.exponentialRampToValueAtTime(level, start + (attack || 0.004));
    gain.gain.exponentialRampToValueAtTime(0.0001, start + decay);
    osc.connect(gain); gain.connect(out);
    osc.start(start); osc.stop(start + decay + 0.05);
  }
  function mallet(out, note, start, level, length) {
    var f = hz(note); length = length || 0.8; level = level || 0.26;
    partial(out, f, start, length, level);
    partial(out, f * 4, start, length * 0.2, level * 0.24);
    partial(out, f * 9.2, start, 0.045, level * 0.09);
  }
  function bell(out, note, start, level, length) {
    var f = hz(note); length = length || 1.5; level = level || 0.17;
    partial(out, f, start, length, level);
    partial(out, f * 2.76, start, length * 0.5, level * 0.3);
    partial(out, f * 5.4, start, length * 0.26, level * 0.13);
    partial(out, f * 8.93, start, length * 0.12, level * 0.05);
  }
  function pluck(out, note, start, level, length) {
    var f = hz(note), osc = ctx.createOscillator(), gain = ctx.createGain(), low = ctx.createBiquadFilter();
    length = length || 0.4; level = level || 0.16;
    osc.type = 'sawtooth'; osc.frequency.value = f;
    low.type = 'lowpass'; low.Q.value = 1.2;
    low.frequency.setValueAtTime(Math.min(8000, f * 7), start);
    low.frequency.exponentialRampToValueAtTime(f * 1.1, start + length);
    gain.gain.setValueAtTime(0.0001, start);
    gain.gain.exponentialRampToValueAtTime(level, start + 0.006);
    gain.gain.exponentialRampToValueAtTime(0.0001, start + length);
    osc.connect(low); low.connect(gain); gain.connect(out);
    osc.start(start); osc.stop(start + length + 0.05);
  }
  function pad(out, note, start, level, length) {
    var f = hz(note); length = length || 2; level = level || 0.1;
    partial(out, f, start, length, level, 'sine', 0.09);
    partial(out, f * 1.004, start, length, level * 0.7, 'sine', 0.12);
    partial(out, f * 2, start, length * 0.7, level * 0.22, 'sine', 0.1);
  }
  function drop(out, freq, start, level) {
    var osc = ctx.createOscillator(), gain = ctx.createGain();
    osc.frequency.setValueAtTime(freq, start);
    osc.frequency.exponentialRampToValueAtTime(freq * 0.45, start + 0.17);
    gain.gain.setValueAtTime(0.0001, start);
    gain.gain.exponentialRampToValueAtTime(level || 0.24, start + 0.006);
    gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.3);
    osc.connect(gain); gain.connect(out);
    osc.start(start); osc.stop(start + 0.35);
  }
  function line(voice, out, start, step, notes, level, length) {
    notes.forEach(function (note, i) { if (note) voice(out, note, start + i * step, level, length); });
  }

  var PATTERNS = {
    ring: { every: 3.4, play: function (out, t) { RINGS.default.play(out, t); } },
    ringback: { every: 5, play: function (out, t) { tone(out, 425, t, 1.0, 'sine', 0.12); } },
    busy: { every: 0.96, play: function (out, t) { tone(out, 425, t, 0.48, 'sine', 0.12); } }
  };
  var ONCE = {
    note: function (out, t) { mallet(out, 'G5', t, 0.22, 0.5); mallet(out, 'D6', t + 0.11, 0.24, 0.7); },
    end: function (out, t) { tone(out, 480, t, 0.12, 'sine', 0.14); tone(out, 380, t + 0.16, 0.2, 'sine', 0.14); },
    key: function (out, t) { tone(out, 880, t, 0.05, 'sine', 0.08); }
  };

  function loop(name, volume) {
    var a = audio(); if (!a) return;
    var l = loops[name];
    if (!l) {
      l = loops[name] = { gain: a.createGain(), timer: null };
      l.gain.connect(name === 'ring' ? master() : a.destination);
      var p = PATTERNS[name];
      var fire = function () { p.play(l.gain, a.currentTime + 0.02); };
      fire(); l.timer = setInterval(fire, p.every * 1000);
    }
    l.gain.gain.value = volume == null ? 1 : volume;
  }
  function stop(name) {
    var l = loops[name]; if (!l) return;
    clearInterval(l.timer);
    try { l.gain.gain.value = 0; l.gain.disconnect(); } catch (e) { }
    delete loops[name];
  }
  function once(name, volume) {
    var a = audio(); if (!a) return;
    var gain = a.createGain(); gain.gain.value = volume == null ? 1 : volume; gain.connect(name === 'note' ? master() : a.destination);
    ONCE[name](gain, a.currentTime + 0.02);
    setTimeout(function () { try { gain.disconnect(); } catch (e) { } }, 1600);
  }

  var RINGS = {
    default: { label: T("Default"), every: 3.4, play: function (out, t) {
      pad(out, 'D4', t, 0.08, 2.4);
      line(mallet, out, t, 0.16, ['D5', 'A5', 'F#5', 'D6'], 0.26, 0.7);
      line(mallet, out, t + 0.8, 0.16, ['B5', 'A5', 'F#5', 'A5'], 0.24, 0.7);
      mallet(out, 'D6', t + 1.6, 0.2, 1.1);
    } },
    classic: { label: T("Classic"), every: 3.2, play: function (out, t) {
      for (var i = 0; i < 2; i++) for (var k = 0; k < 16; k++) {
        partial(out, k % 2 ? 1480 : 1245, t + i * 1.05 + k * 0.047, 0.13, 0.16);
        partial(out, (k % 2 ? 1480 : 1245) * 2.4, t + i * 1.05 + k * 0.047, 0.05, 0.04);
      }
    } },
    digital: { label: 'Digital', every: 2.6, play: function (out, t) {
      line(pluck, out, t, 0.12, ['E5', 'G5', 'B5', 'E6'], 0.15, 0.32);
      line(pluck, out, t + 0.72, 0.12, ['E5', 'G5', 'B5', 'E6'], 0.15, 0.32);
      pluck(out, 'B5', t + 1.44, 0.13, 0.6);
    } },
    soft: { label: T("Soft"), every: 4.2, play: function (out, t) {
      pad(out, 'C4', t, 0.09, 3.4); pad(out, 'G4', t, 0.06, 3.4);
      line(bell, out, t + 0.2, 0.5, ['E5', 'G5', 'C6', 'G5'], 0.13, 1.8);
    } },
    marimba: { label: 'Marimba', every: 3.2, play: function (out, t) {
      line(mallet, out, t, 0.17, ['G4', 'D5', 'B4', 'G5', 'E5', 'D5', 'B4', 'D5'], 0.28, 0.6);
      line(mallet, out, t + 1.36, 0.17, ['G4', 'D5', 'G5'], 0.26, 0.9);
    } },
    glass: { label: T("Glass"), every: 3.6, play: function (out, t) {
      line(bell, out, t, 0.22, ['A5', 'C#6', 'E6', 'A6'], 0.14, 1.6);
      line(bell, out, t + 1.1, 0.22, ['E6', 'C#6', 'A5'], 0.12, 1.8);
    } },
  };
  var TONES = {
    default: { label: T("Default"), play: ONCE.note },
    ping: { label: 'Ping', play: function (out, t) { bell(out, 'G6', t, 0.2, 1.2); } },
    drop: { label: T("Drop"), play: function (out, t) { drop(out, 1250, t, 0.26); } },
    double: { label: T("Double"), play: function (out, t) { mallet(out, 'B5', t, 0.24, 0.28); mallet(out, 'B5', t + 0.14, 0.26, 0.5); } },
    chime: { label: T("Chime"), play: function (out, t) { bell(out, 'C6', t, 0.16, 1.5); bell(out, 'E6', t + 0.03, 0.12, 1.4); } },
    chord: { label: T("Chord"), play: function (out, t) { line(mallet, out, t, 0.08, ['C6', 'E6', 'G6'], 0.2, 0.7); } },
    silent: { label: T("No sound"), play: function () { } }
  };
  var ringEl = null, noteEl = null, quiet = false;
  function ringStop() {
    stop('ringtone');
    if (ringEl) { try { ringEl.pause(); } catch (e) { } ringEl = null; }
  }
  function ring(name, volume) {
    var r = RINGS[name] || RINGS.default, v = volume == null ? 1 : Math.max(0, Math.min(1, volume));
    if (r.file && quiet) { r = RINGS.default; name = 'default'; }
    if (r.file) {
      if (ringEl && ringEl.dataset.name === name) { ringEl.volume = v; return; }
      ringStop();
      ringEl = new Audio(r.file); ringEl.dataset.name = name; ringEl.loop = true; ringEl.volume = v;
      var played = ringEl.play();
      if (played && played.catch) played.catch(function () { ringEl = null; ring('default', volume); });
      return;
    }
    if (ringEl) ringStop();
    var a = audio(); if (!a) return;
    var l = loops.ringtone;
    if (l && l.name !== name) { stop('ringtone'); l = null; }
    if (!l) {
      l = loops.ringtone = { gain: a.createGain(), timer: null, name: name };
      l.gain.connect(master());
      var fire = function () { r.play(l.gain, a.currentTime + 0.02); };
      fire(); l.timer = setInterval(fire, r.every * 1000);
    }
    l.gain.gain.value = v;
  }
  function note(name, volume) {
    var a = audio(); if (!a) return;
    var tone = TONES[name] || TONES.default;
    if (tone.file && quiet) tone = TONES.default;
    if (noteEl) { try { noteEl.pause(); } catch (e) { } noteEl = null; }
    if (tone.file) {
      var el = noteEl = new Audio(tone.file), full = Math.max(0, Math.min(1, volume == null ? 1 : volume));
      el.volume = full;
      if (tone.max) {
        var fadeAt = Date.now() + (tone.max - 0.6) * 1000;
        var fader = setInterval(function () {
          if (noteEl !== el) { clearInterval(fader); return; }
          var left = 1 - (Date.now() - fadeAt) / 600;
          if (left <= 0) { clearInterval(fader); try { el.pause(); } catch (e) { } if (noteEl === el) noteEl = null; return; }
          if (left < 1) el.volume = full * left;
        }, 50);
      }
      var played = el.play();
      if (played && played.catch) played.catch(function () { noteEl = null; });
      return;
    }
    var gain = a.createGain(); gain.gain.value = volume == null ? 1 : volume; gain.connect(master());
    tone.play(gain, a.currentTime + 0.02);
    setTimeout(function () { try { gain.disconnect(); } catch (e) { } }, 2600);
  }
  function names(map) { return Object.keys(map).map(function (k) { return [k, map[k].label]; }); }

  function streamer(on) { quiet = on === true; if (quiet && ringEl) { var v = ringEl.volume; ringStop(); ring('default', v); } }

  window.PhoneSound = { loop: loop, stop: stop, once: once, streamer: streamer, isQuiet: function () { return quiet; }, isFile: function (n) { return !!(RINGS[n] && RINGS[n].file); }, ring: ring, ringStop: ringStop, note: note, rings: function () { return names(RINGS); }, tones: function () { return names(TONES); }, stopAll: function () { Object.keys(loops).forEach(stop); ringStop(); } };
})();
