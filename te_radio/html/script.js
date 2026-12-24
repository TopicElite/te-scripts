(function () {
  const $ = function (id) { return document.getElementById(id); };

  const PANELS = ['channels', 'speakers', 'device'];
  const STORE = 'te_radio_layout';
  const RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'te_radio';

  const panelEl = {
    channels: $('panelChannels'),
    speakers: $('panelSpeakers'),
    device: $('panelDevice')
  };

  const talkers = new Map();

  let state = { channels: [], shortwave: {} };
  let presets = [];
  let layout = {};
  let layoutMode = false;
  let deviceOpen = false;
  let selected = 1;
  let draft = '';

  function post(name, payload) {
    return fetch('https://' + RESOURCE + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(payload || {})
    }).catch(function () { });
  }

  function channelAt(slot) {
    return state.channels.find(function (c) { return c.slot === slot; }) || {};
  }

  /* TEUI.fmt has no percent style; same locale choice as TEUI.fmt (operator number locale, else the UI language). */
  function formatPercent(value) {
    const locale = TEUI.current().numberLocale || document.documentElement.lang || 'en-US';
    try {
      return new Intl.NumberFormat(locale, { style: 'percent' }).format(value);
    } catch (err) {
      return Math.round(value * 100) + '%';
    }
  }

  function icon(paths) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" ' +
      'stroke-linecap="round" stroke-linejoin="round">' + paths + '</svg>';
  }

  /* ================= layout ================= */

  function loadLayout() {
    try {
      layout = JSON.parse(localStorage.getItem(STORE) || '{}');
    } catch (err) {
      layout = {};
    }
    if (typeof layout !== 'object' || !layout) layout = {};
  }

  function saveLayout() {
    try {
      localStorage.setItem(STORE, JSON.stringify(layout));
    } catch (err) {
      /* the layout is optional */
    }
  }

  function applyLayout() {
    PANELS.forEach(function (name) {
      const el = panelEl[name];
      const cfg = layout[name] || {};

      if (typeof cfg.left === 'number' && typeof cfg.top === 'number') {
        el.style.left = cfg.left + 'px';
        el.style.top = cfg.top + 'px';
        el.style.right = 'auto';
        el.style.bottom = 'auto';
        el.style.transform = 'none';
      }

      el.classList.toggle('off', cfg.hidden === true);
    });
  }

  function resetLayout() {
    layout = {};
    saveLayout();
    PANELS.forEach(function (name) {
      const el = panelEl[name];
      el.style.left = '';
      el.style.top = '';
      el.style.right = '';
      el.style.bottom = '';
      el.style.transform = '';
      el.classList.remove('off');
    });
  }

  function setLayoutMode(on) {
    layoutMode = on === true;
    document.body.classList.toggle('layout', layoutMode);
    $('layoutBar').hidden = !layoutMode;

    // in the layout mode every panel shows, empty ones too
    panelEl.channels.hidden = false;
    panelEl.speakers.hidden = false;
    panelEl.device.hidden = layoutMode ? false : !deviceOpen;

    renderOverlayChannels();

    if (!layoutMode) updateVisibility();
  }

  $('layoutDone').addEventListener('click', function () {
    setLayoutMode(false);
    post('layoutDone');
  });

  $('layoutReset').addEventListener('click', resetLayout);

  document.querySelectorAll('.ph-eye').forEach(function (btn) {
    btn.addEventListener('click', function (event) {
      event.stopPropagation();
      const name = btn.dataset.toggle;
      layout[name] = layout[name] || {};
      layout[name].hidden = !layout[name].hidden;
      saveLayout();
      applyLayout();
    });
  });

  // dragging by the head
  let drag = null;

  document.querySelectorAll('.ph').forEach(function (handle) {
    handle.addEventListener('mousedown', function (event) {
      if (!layoutMode) return;
      const el = handle.closest('.panel-move');
      const rect = el.getBoundingClientRect();
      drag = { el: el, name: el.dataset.panel, dx: event.clientX - rect.left, dy: event.clientY - rect.top };
      event.preventDefault();
    });
  });

  document.addEventListener('mousemove', function (event) {
    if (!drag) return;
    const el = drag.el;
    const left = Math.max(0, Math.min(window.innerWidth - el.offsetWidth, event.clientX - drag.dx));
    const top = Math.max(0, Math.min(window.innerHeight - el.offsetHeight, event.clientY - drag.dy));
    el.style.left = left + 'px';
    el.style.top = top + 'px';
    el.style.right = 'auto';
    el.style.bottom = 'auto';
    el.style.transform = 'none';
  });

  document.addEventListener('mouseup', function () {
    if (!drag) return;
    layout[drag.name] = layout[drag.name] || {};
    layout[drag.name].left = drag.el.offsetLeft;
    layout[drag.name].top = drag.el.offsetTop;
    saveLayout();
    drag = null;
  });

  /* ================= overlays ================= */

  function updateVisibility() {
    if (layoutMode) return;

    const anyChannel = state.channels.some(function (c) { return c.frequency; }) ||
      (state.shortwave && state.shortwave.sending);

    panelEl.channels.hidden = !anyChannel;
    panelEl.speakers.hidden = talkers.size === 0;
    panelEl.device.hidden = !deviceOpen;
  }

  function renderOverlayChannels() {
    const list = $('ovChannels');
    list.innerHTML = '';

    state.channels.forEach(function (channel) {
      // the overview shows only channels with a frequency; the layout mode all of them,
      // an empty panel could not be placed otherwise.
      if (!channel.frequency && !layoutMode) return;

      const row = document.createElement('div');
      row.className = 'ov-row ' + (channel.frequency ? 'assigned' : 'empty');
      if (channel.active) row.classList.add('active');
      if (channel.talking) row.classList.add('tx');
      if (channel.frequency) row.style.color = channel.color;

      row.innerHTML = '<span class="slot"></span><span class="freq"></span>' +
        '<span class="tx-flag"><i></i>' + t('sending') + '</span>';
      row.querySelector('.slot').textContent = channel.slot;
      row.querySelector('.freq').textContent = channel.frequency || t('free');

      list.appendChild(row);
    });

    const sw = state.shortwave || {};
    const swEl = $('ovShortwave');

    const offBtn = $('offBtn');
    if (offBtn) {
      const on = state.powered !== false;
      offBtn.textContent = on ? t('device_off') : t('device_on');
      offBtn.classList.toggle('btn-danger', on);
      offBtn.classList.toggle('btn-main', !on);
    }

    const swBtn = $('swBtn');
    if (swBtn) {
      const on = sw.enabled !== false;
      swBtn.textContent = t('shortwave_state') + (on ? t('on') : t('off'));
      swBtn.classList.toggle('btn-danger', !on);
    }

    // short-wave radio only while sending; a listener sees the speaker
    // in the radio traffic panel anyway, marked as short-wave.
    swEl.classList.toggle('tx', sw.sending === true);

    if (sw.sending) {
      swEl.hidden = false;
      swEl.innerHTML = '<span class="slot">' + t('sw') + '</span><span class="label">' + t('shortwave') + '</span>' +
        '<span class="tx-flag"><i></i>' + t('sending') + '</span>';
    } else {
      swEl.hidden = true;
    }

    updateVisibility();
  }

  function renderTalkers() {
    const list = $('ovSpeakers');
    list.innerHTML = '';

    talkers.forEach(function (t) {
      const row = document.createElement('div');
      row.className = 'talker' + (t.talking ? '' : ' done');
      row.style.color = t.color;

      row.innerHTML =
        '<span class="t-icon">' + TEIcons.get('signal') + '</span>' +
        '<span class="t-name"></span>' +
        '<span class="t-chan"><span></span></span>';

      row.querySelector('.t-name').textContent = t.name;
      row.querySelector('.t-chan span').textContent = t.label;

      list.appendChild(row);
    });

    updateVisibility();
  }

  /* ================= device ================= */

  function showPage(name) {
    document.querySelectorAll('.page').forEach(function (p) {
      p.hidden = p.dataset.page !== name;
    });
    document.querySelectorAll('.nav-btn').forEach(function (b) {
      b.classList.toggle('active', b.dataset.page === name);
    });
    if (name === 'saved' || name === 'settings') post('getProfile');
    if (name === 'settings') post('getAnimations');
  }

  $('nav').addEventListener('click', function (event) {
    const btn = event.target.closest('.nav-btn');
    if (btn) showPage(btn.dataset.page);
  });

  function renderActive() {
    const list = $('chanList');
    list.innerHTML = '';

    state.channels.forEach(function (channel) {
      const row = document.createElement('div');
      row.className = 'chan' + (channel.frequency ? ' assigned' : '');
      if (channel.slot === selected) row.classList.add('active');
      if (channel.frequency) row.style.color = channel.color;

      row.innerHTML = '<span class="dot"></span><span class="num"></span>' +
        '<span class="val"></span><span class="flag"></span>';

      row.querySelector('.num').textContent = channel.slot;
      row.querySelector('.val').textContent = channel.frequency || t('free');

      const flag = row.querySelector('.flag');
      if (channel.talking) {
        flag.textContent = t('sending');
        flag.classList.add('tx-flag-inline');
      } else if (channel.muted) {
        flag.textContent = t('muted');
        flag.classList.add('mute-flag');
      } else if (channel.active) {
        flag.textContent = t('talk_channel');
      }

      row.addEventListener('click', function () {
        selected = channel.slot;
        if (channel.frequency) post('selectChannel', { slot: channel.slot });
        renderDevice();
      });

      list.appendChild(row);
    });

    const current = channelAt(selected);
    const volume = typeof current.volume === 'number' ? current.volume : 1;
    const percent = Math.round(volume * 100);

    $('volSlot').textContent = selected;
    $('volFill').style.width = percent + '%';
    $('volVal').textContent = formatPercent(percent / 100);
    $('volTrack').classList.toggle('muted', current.muted === true);
    $('muteBtn').classList.toggle('muted', current.muted === true);
  }

  function renderJoin() {
    const pick = $('slotPick');
    pick.innerHTML = '';

    state.channels.forEach(function (channel) {
      const btn = document.createElement('button');
      btn.textContent = channel.slot;
      if (channel.slot === selected) btn.classList.add('active');
      btn.addEventListener('click', function () {
        selected = channel.slot;
        draft = '';
        renderDevice();
      });
      pick.appendChild(btn);
    });

    const current = channelAt(selected);
    const freq = $('joinFreq');

    $('joinSlot').textContent = t('channel') + ' ' + selected;

    if (draft) {
      freq.textContent = draft;
      freq.classList.remove('empty');
      freq.style.color = '';
    } else if (current.frequency) {
      freq.textContent = current.frequency;
      freq.classList.remove('empty');
      freq.style.color = current.color || '';
    } else {
      freq.textContent = '------';
      freq.classList.add('empty');
      freq.style.color = '';
    }
  }

  function renderAnimations(list) {
    const box = $('animList');
    box.innerHTML = '';

    (list || []).forEach(function (item) {
      const btn = document.createElement('button');
      btn.className = 'anim-btn' + (item.active ? ' active' : '');
      btn.textContent = item.label;

      btn.addEventListener('click', function () {
        post('setAnimation', { preset: item.id });
        box.querySelectorAll('.anim-btn').forEach(function (b) {
          b.classList.remove('active');
        });
        btn.classList.add('active');
      });

      box.appendChild(btn);
    });
  }

  function renderPresets() {
    const list = $('presetList');
    list.innerHTML = '';

    if (!presets.length) {
      list.innerHTML = '<div class="empty-note">' + t('nothing_saved') + '</div>';
      return;
    }

    presets.forEach(function (preset) {
      const row = document.createElement('div');
      row.className = 'preset';
      row.innerHTML =
        '<span class="p-label"></span><span class="p-freq"></span>' +
        '<button class="p-act p-join">' + TEIcons.get('right') + '</button>' +
        '<button class="p-act p-del">' +
        icon('<path d="M3 6h18M8 6V4a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v2M19 6l-1 14a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1L5 6" />') +
        '</button>';

      row.querySelector('.p-label').textContent = preset.label;
      row.querySelector('.p-freq').textContent = preset.frequency;
      row.querySelector('.p-join').addEventListener('click', function () {
        post('setFrequency', { slot: selected, frequency: preset.frequency });
      });
      row.querySelector('.p-del').addEventListener('click', function () {
        post('deletePreset', { frequency: preset.frequency });
      });

      list.appendChild(row);
    });
  }

  function renderDevice() {
    $('headSlot').textContent = selected;
    renderActive();
    renderJoin();
  }

  function openDevice() {
    deviceOpen = true;
    panelEl.device.hidden = false;
    draft = '';
    const active = state.channels.find(function (c) { return c.active; });
    selected = active ? active.slot : 1;
    showPage('active');
    renderDevice();
    post('getProfile');
  }

  function closeDevice() {
    deviceOpen = false;
    draft = '';

    if (layoutMode) {
      // in the layout mode the device stays as a placeholder
      return;
    }

    panelEl.device.hidden = true;
    post('closeDevice');
  }

  $('keypad').addEventListener('click', function (event) {
    const btn = event.target.closest('button');
    if (!btn) return;

    const key = btn.dataset.key;
    if (key === 'del') {
      draft = draft.slice(0, -1);
    } else if (key === '.') {
      if (draft && draft.indexOf('.') === -1) draft += '.';
    } else if (draft.replace('.', '').length < 6) {
      draft += key;
    }
    renderJoin();
  });

  $('joinBtn').addEventListener('click', function () {
    if (!draft) return;
    post('setFrequency', { slot: selected, frequency: draft });
    draft = '';
  });

  $('leaveBtn').addEventListener('click', function () {
    post('setFrequency', { slot: selected, frequency: '0' });
    draft = '';
  });

  function volumeFromEvent(event) {
    const rect = $('volTrack').getBoundingClientRect();
    return Math.max(0, Math.min(1, Math.round(((event.clientX - rect.left) / rect.width) * 20) / 20));
  }

  let volDragging = false;

  $('volTrack').addEventListener('mousedown', function (event) {
    volDragging = true;
    post('setVolume', { slot: selected, volume: volumeFromEvent(event) });
    event.preventDefault();
  });

  document.addEventListener('mousemove', function (event) {
    if (volDragging) post('setVolume', { slot: selected, volume: volumeFromEvent(event) });
  });

  document.addEventListener('mouseup', function () { volDragging = false; });

  $('muteBtn').addEventListener('click', function () {
    post('toggleMute', { slot: selected });
  });

  $('presetSave').addEventListener('click', function () {
    const label = $('presetName').value;
    const frequency = draft || channelAt(selected).frequency;
    if (!label || !frequency) return;
    post('savePreset', { label: label, frequency: frequency });
    $('presetName').value = '';
  });

  $('nameSave').addEventListener('click', function () {
    const name = $('nameInput').value;
    if (!name) return;
    post('setRadioName', { name: name, permanent: true });
    $('nameInput').value = '';
  });

  $('nameTemp').addEventListener('click', function () {
    const name = $('nameInput').value;
    if (!name) return;
    post('setRadioName', { name: name, permanent: false });
    $('nameInput').value = '';
  });

  $('nameReset').addEventListener('click', function () { post('resetRadioName'); });

  $('blockBtn').addEventListener('click', function () {
    const value = draft || channelAt(selected).frequency;
    if (!value) return;
    post('blockFrequency', { frequency: value });
  });

  $('swBtn').addEventListener('click', function () { post('toggleShortwave'); });
  $('listBtn').addEventListener('click', function () { post('listBlocks'); });
  $('offBtn').addEventListener('click', function () { post('powerOff'); });

  $('layoutBtn').addEventListener('click', function () {
    if (layoutMode) return;

    // no closeDevice post: it would give up the NUI focus the layout mode
    // needs again right away. Lua keeps the focus all along.
    deviceOpen = false;
    draft = '';
    post('openLayout');
  });

  document.addEventListener('keydown', function (event) {
    if (event.key === 'Escape') {
      if (layoutMode) {
        setLayoutMode(false);
        post('layoutDone');
      } else if (deviceOpen) {
        closeDevice();
      }
      return;
    }

    if (layoutMode) return;

    if (!deviceOpen || event.target.tagName === 'INPUT') return;

    if (event.key >= '0' && event.key <= '9') {
      if (draft.replace('.', '').length < 6) draft += event.key;
      renderJoin();
    } else if (event.key === '.' || event.key === ',') {
      if (draft && draft.indexOf('.') === -1) draft += '.';
      renderJoin();
    } else if (event.key === 'Backspace') {
      draft = draft.slice(0, -1);
      renderJoin();
    } else if (event.key === 'Enter' && draft) {
      post('setFrequency', { slot: selected, frequency: draft });
      draft = '';
    }
  });

  /* ================= messages from Lua ================= */

  window.addEventListener('message', function (event) {
    const msg = event.data || {};

    if (msg.action === 'setLanguage') { applyTexts(msg.data); renderOverlayChannels(); if (deviceOpen) renderDevice(); return; }

    if (msg.action === 'setChannels') {
      state = msg.data || state;
      renderOverlayChannels();
      if (deviceOpen) renderDevice();
      return;
    }

    if (msg.action === 'setSpeaker') {
      const info = msg.data || {};
      const key = info.channel + ':' + info.id;

      if (info.talking) {
        talkers.delete(key);
        talkers.set(key, {
          name: info.name,
          color: info.color,
          label: info.label,
          talking: true,
          since: Date.now()
        });
      } else {
        const existing = talkers.get(key);
        if (existing) {
          existing.talking = false;
          setTimeout(function () {
            const cur = talkers.get(key);
            if (cur && !cur.talking) {
              talkers.delete(key);
              renderTalkers();
            }
          }, 1000);
        }
      }

      renderTalkers();
      return;
    }

    if (msg.action === 'clearSpeakers') {
      talkers.clear();
      renderTalkers();
      return;
    }

    if (msg.action === 'clearPlayerSpeaker') {
      const id = String(msg.data);
      let changed = false;

      talkers.forEach(function (_, key) {
        if (key.slice(key.indexOf(':') + 1) === id) {
          talkers.delete(key);
          changed = true;
        }
      });

      if (changed) renderTalkers();
      return;
    }

    if (msg.action === 'clearChannelSpeakers') {
      const channel = msg.data;
      let changed = false;

      talkers.forEach(function (_, key) {
        if (key.indexOf(channel + ':') === 0) {
          talkers.delete(key);
          changed = true;
        }
      });

      if (changed) renderTalkers();
      return;
    }

    if (msg.action === 'setAnimations') {
      renderAnimations((msg.data || {}).presets);
      return;
    }

    if (msg.action === 'setProfile') {
      const data = msg.data || {};
      presets = data.presets || [];
      if (data.name) $('nameCurrent').textContent = data.name;
      renderPresets();
      return;
    }

    if (msg.action === 'setLink') {
      const online = msg.data === true;
      $('linkDot').classList.toggle('off', !online);
      $('linkLabel').textContent = online ? t('ready') : t('no_signal');
      return;
    }

    if (msg.action === 'openDevice') { openDevice(); return; }
    if (msg.action === 'closeDevice') { deviceOpen = false; panelEl.device.hidden = true; return; }
    if (msg.action === 'openPage') { showPage(msg.data); return; }
    if (msg.action === 'setLayoutMode') { setLayoutMode(msg.data === true); return; }
  });

  // safety net: when "receiving ended" never comes for a speaker (they leave the
  // channel or disconnect while talking), they would stay in the list for good.
  setInterval(function () {
    const limit = Date.now() - 20000;
    let changed = false;

    talkers.forEach(function (t, key) {
      if (t.talking && t.since && t.since < limit) {
        talkers.delete(key);
        changed = true;
      }
    });

    if (changed) renderTalkers();
  }, 5000);

  TEUI.listen();
  TEIcons.mount();
  applyTexts();
  loadLayout();
  applyLayout();
  updateVisibility();
  TEUI.ready();
})();
