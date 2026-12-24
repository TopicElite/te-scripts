(function () {
  'use strict';

  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic, Tel = P.Tel;
  var M = { chats: null, chat: null, rows: [], reactions: {}, members: [], more: false, reply: null, q: '', to: null, picked: {}, loading: false };
  var EMOJIS = ['❤️', '😂', '👍', '👎', '😮', '😢'];
  var EMO = ['😀', '😁', '😂', '🤣', '😊', '😍', '😘', '😎', '🤔', '😏', '😴', '😭', '😡', '🤯', '🥳', '😇', '🙄', '😬', '🤝', '👍', '👎', '👏', '🙏', '💪', '👋', '🤙', '✌️', '👀', '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '💔', '🔥', '✨', '⭐', '🎉', '🎁', '💯', '✅', '❌', '⚠️', '💰', '💵', '💎', '🚗', '🏎️', '🏍️', '🚓', '🚑', '🚒', '🚁', '✈️', '⛽', '🔧', '🏠', '🏢', '🍔', '🍕', '🌭', '🍟', '☕', '🍺', '🍷', '🥃', '🎵', '🎧', '🎮', '📱', '📷', '📍', '🕒', '🌴', '🌞', '🌙', '🌧️', '🐶', '🐱'];
  var LABEL = { share: T("Shared content"), image: T("Picture"), location: T("Location"), contact: T("Contact"), voice: T("Voice message"), missed: T("Missed call"), pay: T("Payment"), payreq: T("Payment request"), deleted: T("Message deleted") };
  var WHY = { amount: T("Please enter an amount."), funds: T("Your balance is too low."), offline: T("The recipient is not reachable right now."), payoff: T("Sending money is turned off."), paygroup: T("Money can only be sent in a one-to-one chat."), bank: T("The bank is not answering right now."), flight: T("Airplane mode is on."), signal: T("No signal."), wait: T("Not so fast."), blocked: T("Not delivered."), unknown: T("This number does not exist."), number: T("The number is invalid."), image: T("The link must start with https."), few: T("A group needs at least two other members."), format: T("Please enter a name.") };

  function small(name, size) { return ic(name).replace('<svg', '<svg width="' + size + '" height="' + size + '"'); }
  function money(n) { n = Number(n) || 0; return TEUI.fmt.money(n, { locale: T.dateLocale(), decimals: n % 1 ? 2 : 0 }); }
  function me() { return String(S.data.number || ''); }
  function chatOf(id) { var l = M.chats || []; for (var i = 0; i < l.length; i++) if (l[i].id === id) return l[i]; return null; }
  function title(c) { return c.grp ? (c.name || T("Group")) : Tel.label(c.other); }
  function parse(m) {
    var c = m.content || '', d = null, r;
    try { d = m.data ? JSON.parse(m.data) : null; } catch (e) { d = null; }
    if (m.kind === 'location') { if (d && d.x != null) return d; r = /X=(-?[\d.]+)Y=(-?[\d.]+)/.exec(c); return r ? { x: +r[1], y: +r[2] } : null; }
    if (m.kind === 'voice') { if (d && d.src) return d; var a = /AUDIO="([^"]+)"/.exec(c), u = /DURATION="(\d+)"/.exec(c); return { src: a && a[1], dur: u ? +u[1] : 0 }; }
    if (m.kind === 'pay' || m.kind === 'payreq') { if (d && d.amount != null) return d; r = /(\d+)/.exec(c); return { amount: r ? +r[1] : 0 }; }
    if (m.kind === 'image') return Array.isArray(d) ? d : [];
    return d || {};
  }
  function preview(kind, text) {
    text = String(text || '');
    if (text.indexOf('<!') === 0) {
      if (text.indexOf('CALL-NO-ANSWER') > 0) return LABEL.missed;
      if (text.indexOf('SENT-PAYMENT') > 0) return LABEL.pay;
      if (text.indexOf('REQUESTED-PAYMENT') > 0) return LABEL.payreq;
      if (text.indexOf('SENT-LOCATION') > 0) return LABEL.location;
      if (text.indexOf('AUDIO-MESSAGE') > 0) return LABEL.voice;
      return '';
    }
    return kind && kind !== 'text' ? (text ? text : LABEL[kind] || '') : text;
  }
  function badge() {
    var n = 0; (M.chats || []).forEach(function (c) { n += c.unread || 0; });
    if (!M.chats) n = S.data.unread || 0;
    P.APPS.messages.badge = n;
  }

  function loadChats() { return P.rpc('chats').then(function (r) { M.chats = r || []; badge(); }); }
  function loadPage(before) {
    if (M.loading) return Promise.resolve();
    M.loading = true;
    var chat = M.chat;
    return P.rpc('messages', { chat: chat, before: before }).then(function (r) {
      M.loading = false;
      if (!r || M.chat !== chat) return;
      var rows = r.rows.slice().reverse();
      M.rows = before ? rows.concat(M.rows) : rows;
      (r.reactions || []).forEach(function (x) { (M.reactions[x.id] = M.reactions[x.id] || {})[x.number] = x.reaction; });
      M.members = r.members || []; M.more = r.more;
      var c = chatOf(chat); if (c && !before) { c.unread = 0; badge(); }
    });
  }
  function openChat(id) {
    M.chat = id; M.to = null; M.rows = []; M.reactions = {}; M.reply = null; M.more = false; M.emo = false;
    P.render();
    loadPage().then(function () { P.render(); bottom(); });
  }
  function bottom() { var b = document.getElementById('chatBody'); if (b) b.scrollTop = b.scrollHeight; }

  /* ---------- Views ---------- */
  function listView() {
    var q = M.q.toLowerCase();
    var rows = (M.chats || []).filter(function (c) { return !q || title(c).toLowerCase().indexOf(q) >= 0; }).map(function (c) {
      var t = title(c), known = c.grp || Tel.label(c.other) !== Tel.fmt(c.other);
      var con = !c.grp && Tel.contacts().filter(function (x) { return x.number === c.other; })[0];
      return '<button class="row" data-act="msg-open" data-id="' + c.id + '">' + Tel.avatar(known ? t : '', c.grp ? 'g' + c.id : c.other, '', c.grp ? c.photo : con && con.avatar) +
        '<span style="min-width:0"><div class="row__t">' + esc(t) + '</div><div class="row__s">' + esc(preview(c.kind, c.last)) + '</div></span><span class="row__m">' + esc(T.short(c.at)) + (c.unread ? '<br><span class="unread">' + c.unread + '</span>' : '') + '</span></button>';
    }).join('');
    var open = (M.chats || []).some(function (c) { return c.unread > 0; });
    return ('<section class="appwin msg"><header class="appbar"><h2>' + T("Messages") + '</h2><span class="appbar__r">') + (open ? ('<button class="appbar__txt" data-act="msg-readall">' + T("Mark all read") + '</button>') : '') + ('<button data-act="msg-new" title="' + T("New message") + '">') + ic('plus') + '</button></span></header><div class="body">' +
      '<label class="search">' + small('search', 17) + '<input data-in="msg-q" value="' + esc(M.q) + ('" placeholder="' + T("Search") + '" autocomplete="off"></label>') +
      (!M.chats ? ('<div class="empty">' + T("Loading messages …") + '</div>') : rows ? '<div id="msgList">' + rows + '</div>' : '<div class="empty">' + small('msg', 44) + ('<b>' + T("No messages") + '</b>' + T("Write the first one with the plus.") + '</div>')) + '</div></section>';
  }

  var BRAND = {
    bank: { a: '#0c5f35', b: '#17a35c', c: '#5ccf8a', f: '#fff', i: 'bank', n: 'Bank' },
    request: { a: '#3a4a41', b: '#52695b', c: '#7e998a', f: '#fff', i: 'bank', n: 'Bank' },
    contact: { a: '#1f3f6e', b: '#2f6fbf', c: '#69a8ee', f: '#fff', i: 'users', n: T("Contact") },
    map: { a: '#1d5f4a', b: '#2f8f6d', c: '#7fd88a', f: '#fff', i: 'map', n: T("Map") }
  };
  function brandOf(app) {
    var a = P.APPS[app]; if (!a) return { a: '#2a2c29', b: '#393b38', c: '#555852', f: '#fff', i: 'share', n: T("Shared") };
    return { a: a.b, b: a.b, c: a.a, f: a.f || '#fff', i: a.i, n: a.n };
  }
  function card(o) {
    var b = o.brand;
    return '<div class="xcard' + (o.mine ? ' xcard--me' : '') + '" style="--ca:' + b.a + ';--cb:' + b.b + ';--cc:' + b.c + ';--cf:' + b.f + '" data-act="msg-menu" data-id="' + o.id + '">' +
      '<span class="xcard__top">' + ic(b.i) + esc(b.n) + '<span>' + esc(o.time || '') + '</span></span>' +
      (o.image ? '<img class="xcard__img" src="' + esc(o.image) + '" loading="lazy" alt="">' : '') +
      '<div class="xcard__body">' + (o.avatar || '') + '<div><div class="' + (o.big ? 'xcard__sum' : 'xcard__title') + '">' + esc(o.title || '') + '</div>' + (o.sub ? '<div class="xcard__what">' + esc(o.sub) + '</div>' : '') + '</div></div>' +
      (o.action ? '<button class="xcard__go" ' + o.action.attrs + '>' + esc(o.action.label) + ic('back') + '</button>' : '') + (o.react || '') + '</div>';
  }

  function bubble(m, grp, byId) {
    var mine = m.sender === me(), d = parse(m), cls = 'bub' + (mine ? ' bub--me' : ''), inner = '', rs = M.reactions[m.id];
    if (m.kind === 'missed') { var mineCall = m.sender === me(), back = mineCall ? (M.chats && chatOf(M.chat) || {}).other : m.sender; return '<span class="sys sys--call">' + (mineCall ? T("Not reached") : T("Missed call")) + ' · ' + esc(T.clock(m.at)) + (back ? '<button class="lbtn" data-act="tel-call" data-n="' + esc(back) + '">' + (mineCall ? T("Call again") : T("Call back")) + '</button>' : '') + '</span>'; }
    var react = '';
    if (rs) { var all = Object.keys(rs).map(function (k) { return rs[k]; }); if (all.length) react = '<span class="bub__r">' + all.slice(0, 3).join('') + (all.length > 1 ? ' ' + all.length : '') + '</span>'; }
    var who = grp && !mine ? Tel.label(m.sender) + ' · ' : '';
    if (m.kind === 'pay' || m.kind === 'payreq') {
      var req = m.kind === 'payreq';
      var what = (req ? (mine ? T("Requested by you") : (T("Requested by") + ' ') + Tel.label(m.sender)) : (mine ? T("Sent by you") : (T("Sent by") + ' ') + Tel.label(m.sender))) + (d.note ? ' · ' + d.note : '');
      return card({ id: m.id, mine: mine, brand: req ? BRAND.request : BRAND.bank, time: T.clock(m.at), title: money(d.amount), big: true, sub: what, react: react,
        action: { label: req ? T("View request") : T("View booking"), attrs: 'data-act="open" data-id="bank" data-ref="' + esc(d.ref || '') + '"' } });
    }
    if (m.kind === 'location') {
      return card({ id: m.id, mine: mine, brand: BRAND.map, time: T.clock(m.at), title: T("Location"), sub: who + (mine ? T("Shared by you") : T("Shared with you")), react: react,
        action: d ? { label: T("Set waypoint"), attrs: 'data-act="msg-way" data-x="' + d.x + '" data-y="' + d.y + '"' } : null });
    }
    if (m.kind === 'contact') {
      var known = Tel.contacts().filter(function (x) { return x.number === d.number; })[0];
      return card({ id: m.id, mine: mine, brand: BRAND.contact, time: T.clock(m.at), title: d.name || Tel.fmt(d.number), sub: Tel.fmt(d.number) + (d.email ? ' · ' + d.email : ''), react: react,
        avatar: Tel.avatar(d.name || '', d.number, 'xcard__av', (known && known.avatar) || d.avatar),
        action: known || d.number === me() ? { label: T("Call"), attrs: 'data-act="tel-call" data-n="' + esc(d.number || '') + '"' } : { label: T("Save contact"), attrs: 'data-act="msg-save" data-n="' + esc(d.number || '') + '" data-name="' + esc(d.name || '') + '" data-email="' + esc(d.email || '') + '" data-avatar="' + esc(d.avatar || '') + '"' } });
    }
    if (m.kind === 'share') {
      var app = P.APPS[d.app];
      return card({ id: m.id, mine: mine, brand: brandOf(d.app), time: T.clock(m.at), image: d.image, title: d.title, sub: who + (d.text || ''), react: react,
        action: !app ? null : d.note ? { label: T("Save to notes"), attrs: 'data-act="note-keep" data-title="' + esc(d.title || '') + '" data-note="' + esc(d.note) + '"' } : { label: (T("In") + ' ') + app.n + (' ' + T("open")), attrs: 'data-act="open" data-id="' + esc(d.app) + '" data-ref="' + esc(d.ref || '') + '"' } });
    }
    if (m.kind === 'deleted') return ('<span class="sys">' + T("Message deleted") + '</span>');
    var head = (grp && !mine ? '<span class="bub__who">' + esc(Tel.label(m.sender)) + '</span>' : '');
    var quote = m.reply && byId[m.reply] ? '<span class="bub__q">' + esc(preview(byId[m.reply].kind, byId[m.reply].content)) + '</span>' : '';
    if (m.kind === 'image') {
      cls += ' bub--pic';
      inner = d.map(function (u) { return '<img src="' + esc(u) + '" loading="lazy" alt="" data-act="msg-img" data-u="' + esc(u) + '">'; }).join('') + (m.content ? '<span>' + esc(m.content) + '</span>' : '');
    } else if (m.kind === 'voice') {
      inner = d.src ? '<audio controls preload="none" src="' + esc(d.src) + '"></audio>' : T("Voice message");
    } else inner = esc(m.content || '');
    return '<span class="' + cls + (react ? ' has-r' : '') + '" data-act="msg-menu" data-id="' + m.id + '">' + head + quote + inner + '<span class="bub__t">' + esc(T.clock(m.at)) + '</span>' + react + '</span>';
  }

  function chatView() {
    var c = chatOf(M.chat) || { grp: 0, other: M.to }, t = M.chat ? title(c) : Tel.label(M.to), byId = {}, day = '', out = '';
    M.rows.forEach(function (m) { byId[m.id] = m; });
    M.rows.forEach(function (m) { var sent = T.day(m.at); if (sent !== day) { day = sent; out += '<span class="chat__day">' + esc(day) + '</span>'; } var html = bubble(m, c.grp, byId);
      out += html.indexOf('<span class="sys"') === 0 ? html : '<div class="mrow' + (m.sender === me() ? ' mrow--me' : '') + '">' + html + '<button class="mrow__reply" data-act="msg-reply" data-id="' + m.id + ('" title="' + T("Reply") + '">') + ic('reply') + '</button></div>'; });
    var right = (c.grp ? '' : '<button data-act="tel-call" data-n="' + esc(c.other || M.to || '') + ('" title="' + T("Call") + '">') + ic('phone') + '</button>') + (M.chat ? ('<button data-act="msg-info" title="' + T("Info") + '">') + ic('list') + '</button>' : '');
    var reply = M.reply ? '<div class="reply">' + small('back', 16) + '<span>' + esc(preview(M.reply.kind, M.reply.content)) + ('</span><button data-act="msg-reply-x" title="' + T("Discard reply") + '">') + small('x', 16) + '</button></div>' : '';
    return '<section class="appwin msg"><header class="appbar appbar--sub"><button class="back" data-act="msg-back">' + ic('back') + (T("Chats") + '</button><h2>') + esc(t) + '</h2><span class="appbar__r">' + right + '</span></header>' +
      '<div class="body" id="chatBody"><div class="chat">' + (M.more ? ('<button class="chat__more" data-act="msg-more">' + T("Load older messages") + '</button>') : '') + out + '</div></div>' + reply +
      (REC ? ('<div class="compose compose--rec"><i class="rec__dot"></i><span id="recTime">0:00</span><span class="rec__t">' + T("Recording") + '</span><button type="button" data-act="msg-voice-x" title="' + T("Discard") + '">') + ic('x') + ('</button><button type="button" class="send" data-act="msg-voice-send" title="' + T("Send") + '">') + ic('send') + '</button></div>'
        : (M.emo ? '<div class="emo">' + EMO.map(function (e) { return '<button type="button" data-act="msg-emo" data-e="' + e + '">' + e + '</button>'; }).join('') + '</div>' : '') +
          ('<form class="compose" data-form="msg-send"><button type="button" data-act="msg-attach" title="' + T("Attach") + '">') + ic('plus') + ('</button><input name="t" maxlength="1000" placeholder="' + T("Message") + '" autocomplete="off"><button type="button" class="') + (M.emo ? 'is-on' : '') + '" data-act="msg-emo-toggle" title="Emojis">' + ic('smile') + ('</button><button type="button" data-act="msg-voice" title="' + T("Record voice message") + '">') + ic('mic') + ('</button><button class="send" title="' + T("Send") + '">') + ic('send') + '</button></form>') + '</section>';
  }

  P.VIEWS.messages = function () { return (M.chat || M.to) ? chatView() : listView(); };

  /* ---------- Sending ---------- */
  function send(payload) {
    if (M.chat) payload.chat = M.chat; else payload.to = M.to;
    if (M.reply) payload.reply = M.reply.id;
    return P.rpc('send', payload).then(function (r) {
      if (r && r.ok) {
        M.reply = null;
        if (!M.chat) { M.chat = r.chat; M.to = null; loadChats().then(function () { loadPage().then(function () { P.render(); bottom(); }); }); }
        return true;
      }
      toast(WHY[r && r.why] || T("The message was not sent."));
      return false;
    });
  }
  var REC = null;
  function recClock() { var el = document.getElementById('recTime'), s = REC ? Math.floor((Date.now() - REC.at) / 1000) : 0; if (el) el.textContent = Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2); }
  function recStop(sendIt) { if (!REC) return; REC.send = sendIt === true; try { REC.rec.stop(); } catch (e) { REC = null; P.render(); } }
  function recStart() {
    if (REC) return;
    if (!navigator.mediaDevices || !window.MediaRecorder) { toast(T("Recording is not possible here.")); return; }
    P.getMic().then(function (stream) {
      var rec = new MediaRecorder(stream), chunks = [];
      REC = { rec: rec, at: Date.now(), send: false };
      rec.ondataavailable = function (e) { if (e.data && e.data.size) chunks.push(e.data); };
      rec.onstop = function () {
        var r = REC; REC = null;
        clearInterval(r.tick);
        stream.getTracks().forEach(function (t) { t.stop(); });
        P.render(); bottom();
        if (!r.send) return;
        var dur = Math.max(1, Math.round((Date.now() - r.at) / 1000)), blob = new Blob(chunks, { type: rec.mimeType || 'audio/webm' });
        P.post('mediaUrl', { kind: 'audio' }).then(function (url) {
          if (!url) { toast(T("Upload failed.")); return null; }
          var form = new FormData();
          form.append('file', blob, 'sprachnachricht.webm');
          return fetch(url, { method: 'POST', body: form }).then(function (x) { return x.json(); }).then(function (j) {
            var link = j && j.data && j.data.url;
            if (!link) { toast(T("Upload failed.")); return; }
            send({ kind: 'voice', voice: { src: link, dur: dur } });
          });
        }).catch(function () { toast(T("Upload failed.")); });
      };
      rec.start();
      REC.tick = setInterval(function () { recClock(); if (REC && Date.now() - REC.at > 60000) recStop(true); }, 500);
      P.render(); bottom();
    }).catch(function () { toast(T("No access to the microphone.")); });
  }

  function tileBtn(act, a, b, icon, label, f) { return '<button class="share__way" data-act="' + act + '"><span class="app__icon" style="--a:' + a + ';--b:' + b + ';--f:' + (f || '#fff') + '">' + icon + '</span><span>' + label + '</span></button>'; }
  function toast(text) {
    var b = document.getElementById('banner'); if (!b) return;
    b.innerHTML = '<div class="note">' + P.noteHtml({ app: 'messages', title: T("Messages"), text: text }) + '</div>'; b.classList.add('is-on');
    setTimeout(function () { b.classList.remove('is-on'); }, 2600);
  }

  P.FORMS['msg-send'] = function (form) {
    var input = form.elements.t, text = input.value.trim(); if (!text) return;
    input.value = '';
    send({ kind: 'text', text: text }).then(function () { var again = document.querySelector('.compose input'); if (again) again.focus(); });
  };
  P.FORMS['msg-link'] = function (form) { var u = form.elements.u.value.trim(); P.closeSheet(); if (u) send({ kind: 'image', images: [u], text: form.elements.t.value.trim() }); };
  P.FORMS['msg-start'] = function (form) { var n = P.sheetPick(form.elements.n.value); if (!n) { var w = document.getElementById('msgMsg'); if (w) w.textContent = T("No contact with this name."); return; } P.closeSheet(); M.chat = null; M.to = n; M.rows = []; var c = (M.chats || []).filter(function (x) { return !x.grp && x.other === n; })[0]; if (c) openChat(c.id); else P.render(); };
  P.FORMS['msg-group'] = function (form) {
    var numbers = Object.keys(M.picked).filter(function (k) { return M.picked[k]; });
    P.rpc('group', { name: form.elements.name.value.trim(), numbers: numbers }).then(function (r) {
      if (r && r.ok) { P.closeSheet(); M.picked = {}; loadChats().then(function () { openChat(r.chat); }); return; }
      var msg = document.getElementById('msgMsg'); if (msg) msg.textContent = WHY[r && r.why] || T("That did not work.");
    });
  };
  P.FORMS['msg-rename'] = function (form) { P.rpc('chatEdit', { chat: M.chat, action: 'rename', name: form.elements.name.value.trim() }).then(function () { P.closeSheet(); loadChats().then(P.render); }); };
  P.INPUTS['msg-q'] = function (value) {
    M.q = value; var box = document.getElementById('msgList'); if (!box) return;
    var q = value.toLowerCase();
    box.querySelectorAll('.row').forEach(function (row) { row.style.display = !q || row.querySelector('.row__t').textContent.toLowerCase().indexOf(q) >= 0 ? '' : 'none'; });
  };

  function contactRows(act) {
    return Tel.contacts().map(function (c) {
      var name = ((c.firstname || '') + ' ' + (c.lastname || '')).trim();
      return '<button class="row" data-act="' + act + '" data-n="' + esc(c.number) + '" data-name="' + esc(name) + '">' + Tel.avatar(name, c.number, '', c.avatar) + '<span><div class="row__t">' + esc(name) + '</div><div class="row__s">' + esc(Tel.fmt(c.number)) + '</div></span><span class="row__m"></span></button>';
    }).join('');
  }
  function groupSheet() {
    var rows = Tel.contacts().map(function (c) {
      var name = ((c.firstname || '') + ' ' + (c.lastname || '')).trim();
      return '<button type="button" class="pick ' + (M.picked[c.number] ? 'is-on' : '') + '" data-act="msg-pick" data-n="' + esc(c.number) + '"><i></i>' + esc(name) + '</button>';
    }).join('');
    P.sheet(('<form class="csheet--form" data-form="msg-group"><h3 style="margin-left:0">' + T("New group") + '</h3><label class="field"><span>' + T("Group name") + '</span><input name="name" maxlength="50" autocomplete="off"></label><div class="field__msg" id="msgMsg"></div><div class="csheet__acts"><button type="button" class="lbtn" data-act="sheet-close">' + T("Cancel") + '</button><button class="lbtn lbtn--go">' + T("Create") + '</button></div></form><p>' + T("Choose members from your contacts") + '</p>') + P.SEARCH + (rows || ('<p>' + T("You have no contacts yet.") + '</p>')));
  }
  function infoSheet() {
    var c = chatOf(M.chat); if (!c) return;
    var owner = !!c.owner;
    var members = c.grp ? M.members.map(function (m) {
      return '<div class="row">' + Tel.avatar(Tel.label(m.number) !== Tel.fmt(m.number) ? Tel.label(m.number) : '', m.number) + '<span><div class="row__t">' + esc(m.number === me() ? T("You") : Tel.label(m.number)) + '</div><div class="row__s">' + (m.owner ? T("Manages the group") : esc(Tel.fmt(m.number))) + '</div></span><span class="row__m">' +
        (owner && m.number !== me() ? '<button class="lbtn" data-act="msg-kick" data-n="' + esc(m.number) + ('">' + T("Remove") + '</button>') : '') + '</span></div>';
    }).join('') : '';
    P.sheet('<h3>' + esc(title(c)) + '</h3>' + (c.grp ? '<p>' + M.members.length + (' ' + T("Members") + '</p>') : '<p>' + esc(Tel.fmt(c.other)) + '</p>') +
      (c.grp && owner ? ('<form class="csheet--form" data-form="msg-rename"><label class="field"><span>' + T("Group name") + '</span><input name="name" maxlength="50" value="') + esc(c.name || '') + ('" autocomplete="off"></label><div class="csheet__acts"><button class="lbtn">' + T("Rename") + '</button><button type="button" class="lbtn" data-act="msg-add">' + T("Add member") + '</button></div></form>') : '') + members +
      '<div class="share__ways share__ways--mid">' + (c.grp ? '' : P.tile('tel-call', '#57d268', '#1f9d3a', 'phone', T("Call"), 'data-n="' + esc(c.other) + '"')) + P.tile('msg-hide', '#9aa3b2', '#5b6474', 'hide', T("Hide")) + (c.grp ? P.tile('msg-leave', '#ff7a6b', '#d0342c', 'exit', T("Leave")) : '') + '</div>');
  }

  Object.assign(P.ACT, {
    'msg-open': function (d) { openChat(+d.id); return true; },
    'msg-back': function () { M.chat = null; M.to = null; M.reply = null; loadChats().then(P.render); },
    'msg-more': function () { var b = document.getElementById('chatBody'), h = b ? b.scrollHeight : 0; loadPage(M.rows[0] && M.rows[0].id).then(function () { P.render(); var n = document.getElementById('chatBody'); if (n) n.scrollTop = n.scrollHeight - h; }); return true; },
    'msg-new': function () {
      var show = function () { P.sheet(('<form class="csheet--form" data-form="msg-start"><h3 style="margin-left:0">' + T("New message") + '</h3><label class="field"><span>' + T("Name or number") + '</span><input name="n" maxlength="50" autocomplete="off" data-in="sheet-q"></label><div class="field__msg" id="msgMsg"></div><div class="csheet__acts"><button type="button" class="lbtn" data-act="msg-group-new">' + T("New group") + '</button><button class="lbtn lbtn--go">' + T("Next") + '</button></div></form>') + contactRows('msg-to')); };
      if (Tel.contacts().length) show(); else Tel.loadContacts().then(show);
      return true;
    },
    'msg-to': function (d) { P.closeSheet(); var c = (M.chats || []).filter(function (x) { return !x.grp && x.other === d.n; })[0]; if (c) return openChat(c.id), true; M.chat = null; M.to = d.n; M.rows = []; },
    'msg-group-new': function () { M.picked = {}; groupSheet(); return true; },
    'msg-pick': function (d, el) { M.picked[d.n] = !M.picked[d.n]; el.classList.toggle('is-on', M.picked[d.n]); return true; },
    'msg-readall': function () { (M.chats || []).forEach(function (c) { c.unread = 0; }); S.data.unread = 0; badge(); P.rpc('readAll'); },
    'msg-voice': function () { recStart(); return true; },
    'msg-voice-x': function () { recStop(false); return true; },
    'msg-voice-send': function () { recStop(true); return true; },
    'msg-photo': function (d) { P.closeSheet(); send({ kind: 'image', images: [d.u] }); return true; },
    'msg-emo-toggle': function () { M.emo = !M.emo; },
    'msg-emo': function (d) {
      var el = document.querySelector('#view .compose input[name="t"]'); if (!el) return true;
      var a = el.selectionStart == null ? el.value.length : el.selectionStart, b = el.selectionEnd == null ? a : el.selectionEnd;
      if (el.value.length - (b - a) + d.e.length > 1000) return true;
      el.value = el.value.slice(0, a) + d.e + el.value.slice(b);
      el.focus(); el.selectionStart = el.selectionEnd = a + d.e.length;
      return true;
    },
    'msg-attach': function () {
      var chat = chatOf(M.chat), group = !!(chat && chat.grp);
      P.sheet(('<h3>' + T("Attach") + '</h3><div class="share__ways share__ways--grid">') +
        tileBtn('msg-photos', '#ffb057', '#e0733a', ic('pic'), T("Photos")) +
        tileBtn('msg-loc', '#5fd58a', '#1f9d55', ic('pin'), T("Location")) +
        tileBtn('msg-contact', '#9aa3b2', '#5b6474', ic('users'), T("Contact")) +
        tileBtn('msg-mycard', '#57d268', '#1f9d3a', ic('phone'), T("My card")) +
        (group || S.data.payments === false ? '' : tileBtn('msg-pay', '#2fc474', '#0d6b3a', ic('bank'), T("Money"))) + '</div>');
      return true;
    },
    'msg-photos': function () {
      P.rpc('photoList').then(function (rows) {
        var box = document.getElementById('attachPhotos');
        if (!box) return;
        box.innerHTML = rows && rows.length ? rows.map(function (p) { return '<button type="button" data-act="msg-photo" data-u="' + esc(p.link) + '"><img src="' + esc(p.link) + '" loading="lazy" alt=""></button>'; }).join('') : ('<p>' + T("You have no photos yet.") + '</p>');
      });
      P.sheet(('<h3>' + T("Photos") + '</h3><div class="attach__photos" id="attachPhotos"><p>' + T("Loading photos …") + '</p></div><form class="csheet--form" data-form="msg-link"><label class="field"><span>' + T("Picture by link (https)") + '</span><input name="u" maxlength="300" autocomplete="off" placeholder="https://…"></label><label class="field"><span>' + T("Text") + '</span><input name="t" maxlength="200" autocomplete="off"></label><div class="csheet__acts"><button class="lbtn lbtn--go">' + T("Send picture") + '</button></div></form>'));
      return true;
    },
    'msg-mycard': function () { P.closeSheet(); send({ kind: 'contact', contact: Tel.myCard() }); return true; },
    'msg-pay': function () {
      var chat = chatOf(M.chat), who = chat ? title(chat) : Tel.label(M.to);
      P.sheet(('<form class="csheet--form" data-form="msg-pay"><h3 style="margin-left:0">' + T("Send money") + '</h3><p style="margin:0 0 6px">' + T("To") + ' ') + esc(who) + (T(", from your bank account.") + '</p>') +
        ('<label class="field"><span>' + T("Amount") + '</span><input name="a" maxlength="7" inputmode="numeric" autocomplete="off" placeholder="' + esc(money(0)) + '"></label>') +
        ('<label class="field"><span>' + T("Reference (optional)") + '</span><input name="t" maxlength="60" autocomplete="off"></label>') +
        ('<div class="field__msg" id="payMsg"></div><div class="csheet__acts"><button type="button" class="lbtn" data-act="sheet-close">' + T("Cancel") + '</button><button class="lbtn lbtn--go">' + T("Send") + '</button></div></form>'));
      return true;
    },
    'msg-loc': function () { P.closeSheet(); send({ kind: 'location' }); return true; },
    'msg-contact': function () { P.sheet(('<h3>' + T("Send contact") + '</h3>') + P.SEARCH + (contactRows('msg-contact-pick') || ('<p>' + T("You have no contacts yet.") + '</p>'))); return true; },
    'msg-contact-pick': function (d) { P.closeSheet(); send({ kind: 'contact', contact: { name: d.name, number: d.n } }); return true; },
    'msg-way': function (d) { P.post('waypoint', { x: +d.x, y: +d.y }); toast(T("Waypoint set.")); return true; },
    'msg-save': function (d) {
      var parts = String(d.name || '').split(' ');
      P.rpc('contactSave', { firstname: parts.shift() || d.n, lastname: parts.join(' '), number: d.n, email: d.email || '', avatar: d.avatar || '' }).then(function (r) { toast(r && r.ok ? T("Contact saved.") : T("This number is already saved.")); Tel.loadContacts(); });
      return true;
    },
    'msg-img': function (d) { P.sheet('<img class="big" src="' + esc(d.u) + ('" alt=""><div class="csheet__acts"><button class="lbtn" data-act="sheet-close">' + T("Close") + '</button></div>')); return true; },
    'msg-menu': function (d) {
      var id = +d.id, m = M.rows.filter(function (x) { return x.id === id; })[0]; if (!m) return true;
      var mineR = (M.reactions[id] || {})[me()];
      P.sheet('<div class="emojis">' + EMOJIS.map(function (e) { return '<button class="' + (mineR === e ? 'is-on' : '') + '" data-act="msg-react" data-id="' + id + '" data-e="' + e + '">' + e + '</button>'; }).join('') + '</div>' +
        '<div class="share__ways share__ways--mid">' + P.tile('msg-reply', '#5aa9ff', '#1f6fe0', 'reply', T("Reply"), 'data-id="' + id + '"') + (m.sender === me() ? P.tile('msg-delete', '#ff7a6b', '#d0342c', 'trash', T("Delete"), 'data-id="' + id + '"') : '') + '</div>');
      return true;
    },
    'msg-react': function (d) { var id = +d.id, cur = (M.reactions[id] || {})[me()]; P.closeSheet(); P.rpc('react', { id: id, reaction: cur === d.e ? null : d.e }); return true; },
    'msg-reply': function (d) { var id = +d.id; M.reply = M.rows.filter(function (x) { return x.id === id; })[0] || null; P.closeSheet(); },
    'msg-reply-x': function () { M.reply = null; },
    'msg-delete': function (d) { P.closeSheet(); P.rpc('messageDelete', { id: +d.id }); return true; },
    'msg-info': function () { infoSheet(); return true; },
    'msg-hide': function () { P.closeSheet(); P.rpc('chatEdit', { chat: M.chat, action: 'hide' }).then(function () { M.chat = null; loadChats().then(P.render); }); return true; },
    'msg-leave': function () { P.closeSheet(); P.rpc('chatEdit', { chat: M.chat, action: 'leave' }).then(function () { M.chat = null; loadChats().then(P.render); }); return true; },
    'msg-kick': function (d) { P.rpc('chatEdit', { chat: M.chat, action: 'remove', number: d.n }).then(function () { loadPage().then(infoSheet); }); return true; },
    'msg-add': function () { P.sheet(('<h3>' + T("Add member") + '</h3>') + P.SEARCH + (contactRows('msg-add-pick') || ('<p>' + T("You have no contacts yet.") + '</p>'))); return true; },
    'msg-add-pick': function (d) { P.rpc('chatEdit', { chat: M.chat, action: 'add', number: d.n }).then(function () { loadPage().then(infoSheet); }); return true; }
  });

  var open = P.ACT.open;
  P.ACT.open = function (d) {
    open(d);
    if (d.id !== 'messages') return;
    M.chat = null; M.to = null;
    if (d.chat) openChat(+d.chat);
    loadChats().then(function () { if (!M.chat) P.render(); });
    if (!Tel.contacts().length) Tel.loadContacts().then(function () { if (S.app === 'messages') P.render(); });
  };

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'open') { M.chats = null; M.chat = null; M.to = null; badge(); return; }
    if (m.type !== 'message') return;
    var d = m.data || {}, here = S.open && S.app === 'messages' && M.chat === d.chat;
    if (d.message) {
      var c = chatOf(d.chat);
      if (c) { c.last = d.message.content; c.kind = d.message.kind; c.at = d.message.at; if (!here && d.message.sender !== me()) c.unread = (c.unread || 0) + 1; M.chats.splice(M.chats.indexOf(c), 1); M.chats.unshift(c); }
      else if (d.message.sender !== me()) { if (M.chats) loadChats().then(function () { if (S.open && S.app === 'messages' && !M.chat) P.render(); }); else S.data.unread = (S.data.unread || 0) + 1; }
      if (here) { M.rows.push(d.message); P.rpc('read', { chat: d.chat }); P.render(); bottom(); }
      else { badge(); if (S.open && (!S.app || (S.app === 'messages' && !M.chat))) P.render(); }
    } else if (d.deleted && here) {
      M.rows.forEach(function (r) { if (r.id === d.deleted) { r.kind = 'deleted'; r.content = ''; r.data = null; } }); P.render();
    } else if (d.react && here) {
      var map = M.reactions[d.react.id] = M.reactions[d.react.id] || {};
      if (d.react.reaction) map[d.react.number] = d.react.reaction; else delete map[d.react.number];
      P.render();
    }
  });

  function share(item) {
    var show = function () {
      var chats = (M.chats || []).slice(0, 8).map(function (c) {
        return '<button class="row" data-act="share-chat" data-id="' + c.id + '">' + Tel.avatar(c.grp ? title(c) : (Tel.label(c.other) !== Tel.fmt(c.other) ? title(c) : ''), c.grp ? 'g' + c.id : c.other) + '<span><div class="row__t">' + esc(title(c)) + ('</div><div class="row__s">' + T("Chat") + '</div></span><span class="row__m"></span></button>');
      }).join('');
      var mail = P.APPS.email;
      var way = function (act, a, icon, label) { return tileBtn(act, a.a, a.b, icon, label, a.f); };
      P.sheet(('<h3>' + T("Share") + '</h3><p>') + esc(item.title || '') + '</p><div class="share__ways">' + way('share-near', { a: '#6ccb45', b: '#2f7d1c' }, ic('drop'), 'NearDrop') + (mail ? way('share-mail', mail, mail.img ? '<img class="ic-img" src="' + esc(mail.img) + '" alt="">' : ic(mail.i), esc(mail.n)) : '') + '</div>' + P.SEARCH + (chats ? ('<p>' + T("Recent chats") + '</p>') + chats : '') + ('<p>' + T("Contacts") + '</p>') + (contactRows('share-to') || ('<p>' + T("You have no contacts yet.") + '</p>')));
    };
    M.sharing = item;
    Promise.all([M.chats ? null : loadChats(), Tel.contacts().length ? null : Tel.loadContacts()]).then(show);
  }
  function shareSend(target) {
    var item = M.sharing; M.sharing = null; P.closeSheet(); if (!item) return;
    var payload = Object.assign({ kind: item.kind || 'share', share: item, contact: item.contact, images: item.images, voice: item.voice }, target);
    P.rpc('send', payload).then(function (r) { toast(r && r.ok ? T("Sent.") : (WHY[r && r.why] || T("Sharing did not work."))); });
  }
  function nearPayload() {
    var item = M.sharing || {};
    return { kind: item.kind || 'share', share: item, contact: item.contact, images: item.images, voice: item.voice };
  }
  function nearAsk(info) {
    P.sheet('<h3>NearDrop</h3><p>' + esc(info.who) + (' ' + T("wants to send you something:") + ' ') + esc(info.title) + ('</p><div class="csheet__acts"><button class="lbtn lbtn--go" data-act="near-yes">' + T("Accept") + '</button><button class="lbtn" data-act="near-no">' + T("Decline") + '</button></div>'));
  }
  P.ACT['share-near'] = function () {
    P.sheet(('<h3>NearDrop</h3><p>' + T("Shares with phones near you.") + '</p><div id="nearList"><p>' + T("Looking for phones near you …") + '</p></div>'));
    P.post('nearby').then(function (ids) { return P.rpc('nearList', { ids: Array.isArray(ids) ? ids : [] }); }).then(function (rows) {
      var box = document.getElementById('nearList');
      if (!box) return;
      box.innerHTML = rows && rows.length ? rows.map(function (p) { return '<button class="row" data-act="near-to" data-id="' + Number(p.id) + '">' + Tel.avatar(p.name, 'n' + p.id) + '<span><div class="row__t">' + esc(p.name) + ('</div><div class="row__s">' + T("near you") + '</div></span><span class="row__m"></span></button>'); }).join('') : ('<p>' + T("No phone is close enough to you right now.") + '</p>');
    });
    return true;
  };
  P.ACT['near-to'] = function (d) {
    var item = M.sharing || {};
    P.closeSheet();
    P.rpc('nearSend', { target: +d.id, title: item.title || T("Content"), payload: nearPayload() }).then(function (r) { toast(r && r.ok ? T("Request sent.") : T("That did not work right now.")); });
    return true;
  };
  P.ACT['near-yes'] = function () { P.closeSheet(); P.rpc('nearAnswer', { accept: true }).then(function (r) { toast(r && r.ok ? T("Accepted. You find it in your messages.") : T("The request has expired.")); if (r && r.ok) loadChats(); }); return true; };
  P.ACT['near-no'] = function () { P.closeSheet(); P.rpc('nearAnswer', { accept: false }); return true; };
  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'near' && S.open && !S.locked) nearAsk(m.data || {});
    else if (m.type === 'open') setTimeout(function () { P.rpc('nearPending').then(function (info) { if (info && info.who && S.open && !S.locked) nearAsk(info); }); }, 1200);
  });
  P.ACT['share-mail'] = function () {
    var item = M.sharing || {}, text;
    M.sharing = null; P.closeSheet();
    if (item.kind === 'contact' && item.contact) text = item.contact.name + ': ' + Tel.fmt(item.contact.number);
    else if (item.kind === 'voice' && item.voice) text = (T("Voice memo:") + ' ') + item.voice.src;
    else if (item.kind === 'location' && item.place) text = (T("Place:") + ' ') + item.place.name + ' (' + Math.round(item.place.x) + ', ' + Math.round(item.place.y) + ')';
    else text = [item.note || item.text, item.image, (item.images || []).join('\n')].filter(Boolean).join('\n\n');
    P.mailDraft({ subject: item.title || T("Shared"), text: text });
    return true;
  };
  P.FORMS['msg-pay'] = function (form) {
    var amount = Math.floor(Number(String(form.elements.a.value).replace(/[^\d]/g, ''))), msg = document.getElementById('payMsg');
    if (!(amount >= 1)) { if (msg) msg.textContent = T("Please enter an amount."); return; }
    if (msg) msg.textContent = '';
    var payload = { kind: 'pay', amount: amount, text: form.elements.t.value.trim() };
    if (M.chat) payload.chat = M.chat; else payload.to = M.to;
    P.rpc('send', payload).then(function (r) {
      if (r && r.ok) { P.closeSheet(); if (!M.chat) { M.chat = r.chat; M.to = null; loadChats().then(function () { loadPage().then(function () { P.render(); bottom(); }); }); } return; }
      var m = document.getElementById('payMsg'); if (m) m.textContent = WHY[r && r.why] || T("That did not work right now.");
    });
  };
  P.ACT['note-keep'] = function (d) { P.appDraft('notes', { note: { title: d.title || '', text: d.note || '' } }); return true; };
  P.ACT['share-chat'] = function (d) { shareSend({ chat: +d.id }); return true; };
  P.ACT['share-to'] = function (d) { shareSend({ to: d.n }); return true; };

  P.share = share;
  P.Msg = { state: M, openChat: openChat };
})();
