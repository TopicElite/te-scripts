(function () {
  'use strict';

  var P = window.Phone, S = P.S, esc = P.esc, ic = P.ic, Sound = window.PhoneSound;
  var TS = { tab: 'keys', dial: '', anon: false, recents: null, contacts: null, q: '', talk: {}, fail: null, timer: null, base: 0, pending: null };
  var COLORS = ['#c2577a', '#3d7fc4', '#c98a2b', '#4f9d6a', '#8a5bd0', '#d0603d', '#2f9aa6', '#7a8088'];
  var WHY = {
    unreachable: T("Not reachable"), busy: T("Busy"), unknown: T("This number is not in service"), flight: T("Airplane mode is on"),
    signal: T("No signal"), self: T("That is your own number"), wait: T("One moment please"), full: T("The call is full"),
    busy_self: T("You are already on a call"), none: T("No phone"), number: T("The number is invalid"), money: T("Not enough cash"), closed: T("The phone booth is out of order")
  };

  function fmt(n) { n = String(n || ''); return n.length === 10 ? '(' + n.slice(0, 3) + ') ' + n.slice(3, 6) + '-' + n.slice(6) : n; }
  function color(key) { var h = 0, s = String(key || ''); for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0; return COLORS[h % COLORS.length]; }
  function initials(name) { var p = String(name || '').trim().split(/\s+/); return ((p[0] || '')[0] || '').toUpperCase() + ((p[1] || '')[0] || '').toUpperCase(); }
  function fullName(c) { return ((c.firstname || '') + ' ' + (c.lastname || '')).trim(); }
  function avatar(name, key, cls, img) {
    if (img) return '<span class="avatar ' + (cls || '') + '" style="--av:#333;background-image:url(&quot;' + esc(img) + '&quot;);background-size:cover;background-position:center"></span>';
    return '<span class="avatar ' + (cls || '') + '" style="--av:' + color(key || name) + '">' + (name ? esc(initials(name)) : ic('li').replace('<svg', '<svg width="55%" height="55%"')) + '</span>';
  }
  function contactOf(number) {
    var list = TS.contacts || [];
    for (var i = 0; i < list.length; i++) if (list[i].number === number) return list[i];
    return null;
  }
  function label(number) { var c = number && contactOf(number); return c ? fullName(c) : (number ? fmt(number) : T("Unknown")); }
  function small(name, size) { return ic(name).replace('<svg', '<svg width="' + size + '" height="' + size + '"'); }

  function loadContacts() { return P.rpc('contacts').then(function (r) { TS.contacts = r || []; }); }
  function loadRecents() { return P.rpc('recents').then(function (r) { TS.recents = r || []; }); }
  function reload() { return Promise.all([loadContacts(), loadRecents()]).then(function () { if (S.open && S.app === 'phone') P.render(); }); }

  /* ---------- Phone app ---------- */
  P.VIEWS.phone = function () {
    if (TS.edit) return editPage(TS.edit);
    if (TS.open === 'me' && S.data.number) return mePage();
    var shown = TS.open && byId(TS.open);
    if (shown) return contactPage(shown);
    TS.open = null;
    var body = '';
    if (TS.tab === 'keys') {
      var known = TS.dial && contactOf(TS.dial);
      body = '<div class="pad"><div class="pad__num">' + (esc(fmt(TS.dial)) || '&nbsp;') + '</div><div class="pad__who">' + (known ? esc(fullName(known)) : '&nbsp;') + '</div><div class="pad__keys">' +
        ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'].map(function (k) { return '<button data-act="tel-key" data-k="' + k + '">' + k + '</button>'; }).join('') +
        '</div><div class="pad__row"><button class="pad__side ' + (TS.anon ? 'is-on' : '') + ('" data-act="tel-anon" title="' + T("Hide my number") + '">') + small('eye', 22) + '</button>' +
        ('<button class="pad__call" data-act="tel-dial" title="' + T("Call") + '">') + ic('phone') + ('</button><button class="pad__side" data-act="tel-del" title="' + T("Delete") + '">') + small('back', 24) + '</button></div>' +
        '<div class="pad__hint">' + (TS.anon ? T("Your number is hidden.") : '&nbsp;') + '</div></div>';
    } else if (TS.tab === 'recent') {
      if (!TS.recents) body = ('<div class="empty">' + T("Loading calls …") + '</div>');
      else if (!TS.recents.length) body = '<div class="empty">' + small('list', 44) + ('<b>' + T("No calls") + '</b>' + T("Incoming and outgoing calls show up here.") + '</div>');
      else body = TS.recents.map(function (r) {
        var missed = !r.out && !r.answered;
        if (r.out && r.firm) {
          var fw = r.answered ? T("Outgoing") : T("Not answered");
          if (r.answered && r.duration) fw += ', ' + (r.duration >= 60 ? Math.floor(r.duration / 60) + (' ' + T("min")) : r.duration + (' ' + T("sec")));
          return '<button class="row" data-act="tel-firm" data-j="' + esc(r.firm.job || '') + '">' + avatar(r.firm.name, r.firm.job, '', r.firm.logo) +
            '<span><div class="row__t">' + esc(r.firm.name || T("Company")) + '</div><div class="row__s">' + fw + '</div></span><span class="row__m">' + esc(r.at ? T.dayMonth(r.at) + ' ' + T.clock(r.at) : '') + '</span></button>';
        }
        var name = label(r.number);
        var what = r.out ? (r.answered ? T("Outgoing") : T("Not answered")) : (r.answered ? T("Incoming") : T("Missed"));
        if (!r.out && r.firm && r.firm.name) what += ' · ' + r.firm.name;
        if (r.answered && r.duration) what += ', ' + (r.duration >= 60 ? Math.floor(r.duration / 60) + (' ' + T("min")) : r.duration + (' ' + T("sec")));
        return '<button class="row" data-act="tel-recent" data-n="' + esc(r.number || '') + '"' + (r.number ? '' : ' disabled') + '>' + avatar(r.number && contactOf(r.number) ? name : '', r.number) +
          '<span><div class="row__t ' + (missed ? 'miss' : '') + '">' + esc(name) + '</div><div class="row__s">' + what + '</div></span><span class="row__m">' + esc(r.at ? T.dayMonth(r.at) + ' ' + T.clock(r.at) : '') + '</span></button>';
      }).join('');
    } else {
      var q = TS.q.toLowerCase();
      var list = (TS.contacts || []).filter(function (c) { return !q || fullName(c).toLowerCase().indexOf(q) >= 0 || c.number.indexOf(q) >= 0; });
      body = '<label class="search">' + small('search', 17) + '<input data-in="tel-q" value="' + esc(TS.q) + ('" placeholder="' + T("Search") + '" autocomplete="off"></label>') +
        (q || !S.data.number ? '' : (function () { var me = myCard(); return ('<div class="row row--c tel-me"><button class="row__main" data-act="tel-me" title="' + T("Open my card") + '">') + avatar(me.name || T("Me"), me.number, '', me.avatar) + '<span><div class="row__t">' + esc(me.name || T("My card")) + ('</div><div class="row__s">' + T("My card ·") + ' ') + esc(fmt(me.number)) + ('</div></span></button><span class="row__acts"><button data-act="tel-share-me" title="' + T("Share my card") + '">') + ic('share') + '</button></span></div>'; })()) +
        (!TS.contacts ? ('<div class="empty">' + T("Loading contacts …") + '</div>') : !list.length ? '<div class="empty">' + small('users', 44) + '<b>' + (q ? T("Nothing found") : T("No contacts")) + '</b>' + (q ? '' : T("Add the first one with the plus.")) + '</div>' :
          '<div id="telList">' + list.map(function (c) {
            return '<div class="row row--c"><button class="row__main" data-act="tel-contact" data-id="' + c.id + '">' + avatar(fullName(c), c.number, '', c.avatar) + '<span><div class="row__t">' + esc(fullName(c)) + (c.favourite ? ' <span class="star">★</span>' : '') + '</div><div class="row__s">' + esc(fmt(c.number)) + (c.blocked ? (' ' + T("· blocked")) : '') + '</div></span></button><span class="row__acts"><button data-act="tel-call" data-n="' + esc(c.number) + '" title="' + esc(fullName(c)) + ' anrufen">' + ic('phone') + '</button><button data-act="tel-write" data-n="' + esc(c.number) + '" title="' + T("Message to") + ' ' + esc(fullName(c)) + '">' + ic('msg') + '</button></span></div>';
          }).join('') + '</div>');
    }
    var tabs = [['recent', 'list', T("Calls")], ['contacts', 'users', T("Contacts")], ['keys', 'keys', T("Keypad")]];
    var title = { keys: T("Phone"), recent: T("Calls"), contacts: T("Contacts") }[TS.tab];
    var right = TS.tab === 'contacts' ? ('<span class="appbar__r"><button data-act="tel-new" title="' + T("New contact") + '">') + ic('plus') + '</button></span>' : '';
    return '<section class="appwin tel"><header class="appbar"><h2>' + title + '</h2>' + right + '</header><div class="body">' + body + '</div><nav class="tabs">' + tabs.map(function (t) {
      return '<button data-act="tel-tab" data-t="' + t[0] + '" class="' + (TS.tab === t[0] ? 'is-on' : '') + '">' + ic(t[1]) + t[2] + '</button>';
    }).join('') + '</nav></section>';
  };

  var GREEN = ['#57d268', '#1f9d3a'], BLUE = ['#5aa9ff', '#1f6fe0'], GREY = ['#9aa3b2', '#5b6474'], SKY = ['#6cc4ff', '#2a78d6'], RED = ['#ff7a6b', '#d0342c'];
  function tile(act, color, icon, label, attrs) { return P.tile(act, color[0], color[1], icon, label, attrs); }
  function contactPage(c) {
    var n = 'data-n="' + esc(c.number) + '"', id = 'data-id="' + c.id + '"';
    var sw = function (act, on) { return '<button class="sw ' + (on ? 'is-on' : '') + '" data-act="' + act + '" ' + id + ' role="switch" aria-checked="' + !!on + '"></button>'; };
    return '<section class="appwin tel"><header class="appbar appbar--sub"><button class="back" data-act="tel-back">' + ic('back') + (T("Contacts") + '</button><h2></h2><span class="appbar__r"><button class="appbar__txt" data-act="tel-edit" ') + id + ('>' + T("Edit") + '</button></span></header>') +
      '<div class="body"><div class="csheet contact__head">' + avatar(fullName(c), c.number, 'avatar--lg', c.avatar) + '<h3>' + esc(fullName(c)) + '</h3><p>' + esc(fmt(c.number)) + (c.email ? '<br>' + esc(c.email) : '') + '</p></div>' +
      '<div class="share__ways contact__ways">' + tile('tel-call', GREEN, 'phone', T("Call"), n) + tile('tel-write', BLUE, 'msg', T("Message"), n) + (c.email ? tile('tel-mail', SKY, 'mail', T("Email"), 'data-e="' + esc(c.email) + '"') : '') + tile('tel-share', GREY, 'share', T("Share"), id) + '</div>' +
      ('<div class="card"><div class="row" style="grid-template-columns:1fr auto"><span class="row__t">' + T("Favourite") + '</span>') + sw('tel-fav', c.favourite) + ('</div><div class="row" style="grid-template-columns:1fr auto"><span class="row__t">' + T("Block number") + '</span>') + sw('tel-block', c.blocked) + '</div></div>' +
      '<div class="card"><button class="row" data-act="tel-remove" ' + id + (' style="grid-template-columns:1fr"><span class="row__t" style="color:var(--p-bad-text)">' + T("Delete contact") + '</span></button></div><div style="height:30px"></div></div></section>');
  }
  function mePage() {
    var me = myCard();
    return '<section class="appwin tel"><header class="appbar appbar--sub"><button class="back" data-act="tel-back">' + ic('back') + (T("Contacts") + '</button><h2></h2><span class="appbar__r"><button class="appbar__txt" data-act="tel-me-edit">' + T("Edit") + '</button></span></header>') +
      '<div class="body"><div class="csheet contact__head">' + avatar(me.name || T("Me"), me.number, 'avatar--lg', me.avatar) + '<h3>' + esc(me.name || T("My card")) + ('</h3><p>' + T("My card") + '</p></div>') +
      '<div class="share__ways contact__ways">' + tile('tel-share-me', GREEN, 'share', T("Share")) + tile('set-copy', BLUE, 'phone', T("Copy number")) + '</div>' +
      ('<div class="card"><div class="row" style="grid-template-columns:1fr auto"><span class="row__t">' + T("Number") + '</span><span class="row__m">') + esc(fmt(me.number)) + '</span></div>' +
      ('<div class="row" style="grid-template-columns:1fr auto"><span class="row__t">' + T("Email") + '</span><span class="row__m">') + esc(me.email || T("not set")) + '</span></div></div>' +
      ('<p class="contact__note">' + T("This is how your card looks when you share it by NearDrop, chat or mail.") + '</p><div style="height:30px"></div></div></section>');
  }
  function myCard() {
    var card = S.set.card || {};
    return { name: card.name || S.data.name || '', number: S.data.number, email: card.email || '', avatar: card.avatar || '' };
  }
  function photoGrid(rows) { return rows.length ? rows.map(function (p) { return '<button type="button" data-act="tel-me-photo" data-u="' + esc(p.link) + '"><img src="' + esc(p.link) + '" loading="lazy" alt=""></button>'; }).join('') : ('<p>' + T("You have no photos yet.") + '</p>'); }
  function editPage(e) {
    var me = e.me === true, c = me ? myCard() : (e.id ? byId(e.id) : null) || { number: e.number || '' };
    var title = me ? T("My card") : c.id ? T("Edit contact") : T("New contact");
    var row = function (name, text, value, max, hint) { return '<label class="frow"><span>' + text + '</span><input name="' + name + '" value="' + esc(value || '') + '" maxlength="' + max + '" autocomplete="off" spellcheck="false"' + (hint ? ' placeholder="' + hint + '"' : '') + '></label>'; };
    var pick = function (name, text, list, value, icon, color) {
      var cur = [['', T("As in the settings")]].concat(list).filter(function (x) { return x[0] === (value || ''); })[0] || ['', T("As in the settings")];
      return '<input type="hidden" name="' + name + '" value="' + esc(value || '') + '">' +
        '<button type="button" class="row tpick" data-act="tel-tone" data-n="' + name + '"><span class="sicon" style="--c:' + color + '">' + ic(icon) + '</span><span class="row__t">' + text + '</span><span class="row__m"><span data-tone-label="' + name + '">' + esc(cur[1]) + '</span> <i class="chev">›</i></span></button>';
    };
    var shown = me ? (c.name || T("Me")) : (fullName(c) || '');
    var fields = me
      ? row('name', T("Name"), c.name, 60) + row('email', T("Email"), c.email, 50, 'name@example.com')
      : '<input type="hidden" name="id" value="' + (c.id || '') + '">' + row('firstname', T("First name"), c.firstname, 50) + row('lastname', T("Last name"), c.lastname, 50) + row('number', T("Number"), c.number, 15) + row('email', T("Email"), c.email, 50);
    return ('<section class="appwin tel"><header class="appbar appbar--sub"><button class="back" data-act="tel-edit-x">' + T("Cancel") + '</button><h2>') + title + ('</h2><span class="appbar__r"><button class="appbar__txt" type="submit" form="telForm"><b>' + T("Done") + '</b></button></span></header>') +
      '<form class="body" id="telForm" data-form="' + (me ? 'tel-me-save' : 'tel-save') + '"><div class="csheet contact__head"><span id="mePic">' + avatar(shown, c.number || 'neu', 'avatar--lg', c.avatar) + '</span></div>' +
      '<div class="card">' + fields + '</div>' +
      (me ? '' : '<div class="card">' + pick('ringtone', T("Ringtone"), Sound.rings(), c.ringtone, 'bell', '#e0412f') + pick('tone', T("Notification sound"), Sound.tones(), c.tone, 'msg', '#e08a1c') + '</div>') +
      '<div class="field__msg contact__note" id="telMsg"></div>' +
      ('<h4 class="contact__h">' + T("Picture") + '</h4><div class="card">') + row('avatar', 'Link', c.avatar, 500, 'https://…') + ('<button type="button" class="row" data-act="tel-me-nopic" style="grid-template-columns:1fr"><span class="row__t" style="color:var(--p-bad-text)">' + T("Remove picture") + '</span></button></div>') +
      ('<p class="contact__note">' + T("Or from your photos:") + '</p><div class="attach__photos contact__photos" id="mePhotos"><p>' + T("Loading photos …") + '</p></div><div style="height:30px"></div></form></section>');
  }
  function openEdit(e) {
    TS.edit = e;
    P.rpc('photoList').then(function (rows) { var box = document.getElementById('mePhotos'); if (box) box.innerHTML = photoGrid(rows || []); });
  }
  P.FORMS['tel-me-save'] = function (form) {
    var name = form.elements.name.value.trim(), email = form.elements.email.value.trim(), pic = form.elements.avatar.value.trim(), msg = document.getElementById('telMsg');
    if (email && !/^[\w.\-]+@[\w.\-]+\.[a-z]+$/i.test(email)) { if (msg) msg.textContent = T("The email address does not look right."); return; }
    if (pic && !/^https:\/\/[\w.\-]*fivemanage\.com\/\S+\.(jpe?g|png|webp)(\?\S*)?$/i.test(pic)) { if (msg) msg.textContent = T("The picture must be a photo from your gallery."); return; }
    S.set.card = { name: name, email: email, avatar: pic };
    TS.edit = null;
    P.save(); P.render();
  };
  function byId(id) { var l = TS.contacts || []; for (var i = 0; i < l.length; i++) if (String(l[i].id) === String(id)) return l[i]; return null; }

  function dial(number) {
    number = String(number || '').replace(/[^\d]/g, '');
    if (!number) return;
    P.closeSheet();
    P.rpc('dial', { number: number, anonymous: TS.anon }).then(function (r) {
      if (r && r.ok) { TS.dial = ''; return; }
      failed(r && r.why, number);
    });
  }
  var KNOCK = null, knockTimer = null;
  function knockShow() {
    if (!KNOCK || !S.open || S.locked) return;
    P.sheet(('<h3>' + T("Call waiting") + '</h3><p>') + esc(KNOCK.who) + (' ' + T("is calling. If you answer, your current call ends.") + '</p><div class="csheet__acts"><button class="lbtn lbtn--go" data-act="knock-yes">' + T("Accept") + '</button><button class="lbtn lbtn--stop" data-act="knock-no">' + T("Decline") + '</button></div>'));
  }
  function knockEnd() { KNOCK = null; clearTimeout(knockTimer); }
  P.ACT['knock-yes'] = function () { knockEnd(); P.closeSheet(); P.rpc('waiting', { accept: true }); return true; };
  P.ACT['knock-no'] = function () { knockEnd(); P.closeSheet(); P.rpc('waiting', { accept: false }); return true; };
  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'waiting') {
      if (!m.data) { if (KNOCK) { knockEnd(); P.closeSheet(); } return; }
      KNOCK = m.data;
      clearTimeout(knockTimer);
      knockTimer = setTimeout(knockEnd, 30000);
      Sound.once('end', 0.5);
      if (S.open && !S.locked) knockShow(); else P.peekShow({ app: 'phone', title: T("Call waiting"), text: KNOCK.who + (' ' + T("is calling · F1 opens the phone")) }, false);
    } else if (m.type === 'open' && KNOCK) setTimeout(knockShow, 900);
  });
  function volume() { return (S.set.vol == null ? 80 : S.set.vol) / 100; }
  function ringFor(snap) {
    var m = snap.members && snap.members.length === 1 ? snap.members[0] : null, c = m && m.number ? contactOf(m.number) : null;
    return (c && c.ringtone) || S.set.ring || 'default';
  }
  function recentSheet(number) {
    var c = contactOf(number);
    P.sheet('<div class="csheet">' + avatar(c ? fullName(c) : '', number, 'avatar--lg', c && c.avatar) + '<h3>' + esc(c ? fullName(c) : fmt(number)) + '</h3>' + (c ? '<p>' + esc(fmt(number)) + '</p>' : ('<p>' + T("Not in your contacts") + '</p>')) + '</div>' +
      '<div class="share__ways share__ways--mid">' + tile('tel-call', GREEN, 'phone', T("Call"), 'data-n="' + esc(number) + '"') + tile('tel-write', BLUE, 'msg', T("Message"), 'data-n="' + esc(number) + '"') +
      (c ? tile('tel-contact', GREY, 'users', T("Contact"), 'data-id="' + c.id + '"') : tile('tel-add', GREY, 'add', T("Save"), 'data-n="' + esc(number) + '"')) + '</div>');
  }
  P.ACT['tel-recent'] = function (d) { if (d.n) recentSheet(d.n); return true; };
  P.ACT['tel-write'] = function (d) { P.closeSheet(); P.ACT.open({ id: 'messages' }); if (P.ACT['msg-to'](d) !== true) P.render(); return true; };
  P.ACT['tel-add'] = function (d) { P.closeSheet(); TS.tab = 'contacts'; openEdit({ number: d.n }); };
  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if ((m.type === 'boot' || m.type === 'open') && !TS.contacts) loadContacts();
    if (m.type === 'open') TS.anon = !!S.set.hideId;
  });
  function offerVoice(number) {
    if (!number) return;
    P.sheet(('<h3>' + T("Not reached") + '</h3><p>' + T("You can") + ' ') + esc(label(number)) + (' ' + T("leave a voice message.") + '</p><div class="csheet__acts"><button class="lbtn lbtn--go" data-act="vm-leave" data-n="') + esc(number) + ('">' + T("Leave a voice message") + '</button><button class="lbtn" data-act="sheet-close">' + T("Close") + '</button></div>'));
  }
  P.ACT['vm-leave'] = function (d) {
    P.closeSheet();
    P.ACT.open({ id: 'messages' });
    P.ACT['msg-to']({ n: d.n });
    setTimeout(function () { if (P.ACT['msg-voice']) P.ACT['msg-voice'](); }, 500);
  };
  function failed(why, number) {
    TS.fail = WHY[why] || T("The call did not go through");
    if (why === 'busy' || why === 'unreachable' || why === 'unknown') Sound.loop('busy', 0.7);
    P.render();
    setTimeout(function () { Sound.stop('busy'); TS.fail = null; loadRecents().then(P.render); P.render(); if (why === 'busy' || why === 'unreachable') offerVoice(number); }, 2600);
  }

  Object.assign(P.ACT, {
    'tel-tab': function (d) { TS.tab = d.t; TS.open = null; TS.edit = null; if (d.t === 'recent') loadRecents().then(P.render); },
    'tel-key': function (d) { if (TS.dial.length < 15) TS.dial += d.k; Sound.once('key', 0.6); },
    'tel-del': function () { TS.dial = TS.dial.slice(0, -1); },
    'tel-anon': function () { TS.anon = !TS.anon; },
    'tel-dial': function () { dial(TS.dial); return true; },
    'tel-call': function (d) { dial(d.n); return true; },
    'tel-firm': function (d) { if (!d.j) return true; P.rpc('companyCall', { job: d.j, anonymous: !!S.set.hideId }).then(function (r) { if (!(r && r.ok)) failed(r && r.why, ''); }); return true; },
    'tel-contact': function (d) { P.closeSheet(); if (byId(d.id)) { TS.open = d.id; TS.tab = 'contacts'; } },
    'tel-back': function () { TS.open = null; },
    'tel-me': function () { TS.open = 'me'; TS.tab = 'contacts'; },
    'tel-mail': function (d) { if (!P.mailDraft || !P.mailDraft({ to: d.e, subject: '', text: '' })) { var b = document.getElementById('banner'); if (b) { b.innerHTML = '<div class="note">' + P.noteHtml({ app: 'phone', title: T("Phone"), text: T("You need the mail app for this.") }) + '</div>'; b.classList.add('is-on'); setTimeout(function () { b.classList.remove('is-on'); }, 2600); } } return true; },
    'tel-new': function () { openEdit({ number: TS.tab === 'keys' ? TS.dial : '' }); },
    'tel-edit-x': function () { TS.edit = null; Sound.ringStop(); },
    'tel-tone': function (d) {
      var form = document.getElementById('telForm'), win = form && form.closest('.appwin');
      if (!win) return true;
      var ring = d.n === 'ringtone', input = form.elements[d.n], cur = input ? input.value : '';
      var list = [['', T("As in the settings")]].concat(ring ? Sound.rings() : Sound.tones());
      var page = document.createElement('section');
      page.className = 'appwin tel tonepage';
      page.innerHTML = '<header class="appbar appbar--sub"><button class="back" type="button" data-act="tel-tone-back">' + ic('back') + (T("Back") + '</button><h2>') + (ring ? T("Ringtone") : T("Notification sound")) + '</h2><span class="appbar__r"></span></header>' +
        '<div class="body">' + P.streamHint() + '<div class="card" data-tone-list="' + d.n + '">' + list.map(function (x) { return '<button type="button" class="row" data-act="tel-tone-pick" data-n="' + d.n + '" data-v="' + x[0] + '" data-l="' + esc(x[1]) + '"><span class="row__t">' + esc(x[1]) + '</span><span class="row__m tpick__ok">' + (x[0] === cur ? '✓' : '') + '</span></button>'; }).join('') + '</div><div style="height:30px"></div></div>';
      win.appendChild(page);
      return true;
    },
    'tel-tone-back': function () {
      clearTimeout(TS.toneTimer);
      if (!(S.call && S.call.state === 'ringing')) Sound.ringStop();
      document.querySelectorAll('.tonepage').forEach(function (p) { p.remove(); });
      return true;
    },
    'tel-tone-pick': function (d) {
      var input = document.querySelector('#telForm input[name="' + d.n + '"]'), label = document.querySelector('[data-tone-label="' + d.n + '"]');
      if (input) input.value = d.v || '';
      if (label) label.textContent = d.l || '';
      document.querySelectorAll('[data-tone-list="' + d.n + '"] .tpick__ok').forEach(function (m) { m.textContent = m.parentNode.dataset.v === (d.v || '') ? '✓' : ''; });
      clearTimeout(TS.toneTimer);
      if (d.n === 'ringtone') { Sound.ring(d.v || S.set.ring || 'default', volume()); TS.toneTimer = setTimeout(function () { if (!(S.call && S.call.state === 'ringing')) Sound.ringStop(); }, 3500); }
      else Sound.note(d.v || S.set.tone || 'default', volume());
      return true;
    },
    'tel-edit': function (d) { if (byId(d.id)) openEdit({ id: d.id }); },
    'tel-fav': function (d) { var c = byId(d.id); if (!c) return true; c.favourite = c.favourite ? 0 : 1; P.rpc('contactSave', c).then(reload); },
    'tel-block': function (d) { var c = byId(d.id); if (!c) return true; c.blocked = c.blocked ? 0 : 1; P.rpc('block', { number: c.number, state: !!c.blocked }); },
    'tel-remove': function (d) {
      var c = byId(d.id); if (!c) return true;
      P.sheet(('<div class="csheet"><h3>' + T("Delete contact?") + '</h3><p>') + esc(fullName(c)) + (' ' + T("is removed from your contacts.") + '</p><div class="csheet__acts"><button class="lbtn" data-act="sheet-close">' + T("Cancel") + '</button><button class="lbtn lbtn--stop" data-act="tel-remove-yes" data-id="') + c.id + ('">' + T("Delete") + '</button></div></div>'));
      return true;
    },
    'tel-remove-yes': function (d) { P.closeSheet(); TS.open = null; P.rpc('contactDelete', { id: +d.id }).then(reload); },
    'tel-share-me': function () { var me = myCard(); if (P.share && me.number) P.share({ kind: 'contact', title: me.name || T("My card"), contact: me }); return true; },
    'tel-me-edit': function () { openEdit({ me: true }); },
    'tel-me-photo': function (d) { var input = document.querySelector('#telForm [name="avatar"]'), pic = document.getElementById('mePic'); if (input) input.value = d.u; if (pic) pic.innerHTML = avatar(myCard().name || T("Me"), S.data.number, 'avatar--lg', d.u); return true; },
    'tel-me-nopic': function () { var input = document.querySelector('#telForm [name="avatar"]'), pic = document.getElementById('mePic'); if (input) input.value = ''; if (pic) pic.innerHTML = avatar(myCard().name || T("Me"), S.data.number, 'avatar--lg', ''); return true; },
    'tel-share': function (d) { var c = byId(d.id); if (c && P.share) P.share({ kind: 'contact', title: fullName(c), contact: { name: fullName(c), number: c.number } }); return true; },
    'sheet-close': function () { P.closeSheet(); return true; }
  });
  P.FORMS['tel-save'] = function (form) {
    var data = {}; ['id', 'firstname', 'lastname', 'number', 'email', 'avatar', 'ringtone', 'tone'].forEach(function (k) { data[k] = form.elements[k].value.trim(); });
    var old = byId(data.id); data.favourite = old ? !!old.favourite : false;
    if (!data.id) delete data.id;
    P.rpc('contactSave', data).then(function (r) {
      if (r && r.ok) { TS.edit = null; reload(); return; }
      var msg = document.getElementById('telMsg');
      if (msg) msg.textContent = r && r.why === 'exists' ? T("This number is already saved.") : T("First name and number are needed.");
    });
  };
  P.INPUTS['tel-q'] = function (value) {
    TS.q = value;
    var box = document.getElementById('telList'); if (!box) return P.render();
    var q = value.toLowerCase();
    box.querySelectorAll('.row').forEach(function (row) { row.style.display = !q || row.textContent.toLowerCase().indexOf(q) >= 0 ? '' : 'none'; });
  };

  var open = P.ACT.open;
  P.ACT.open = function (d) { open(d); if (d.id === 'phone') reload(); };

  /* ---------- Call ---------- */
  function elapsed() { var c = S.call; return c && c.started ? Math.max(0, Math.floor(c.now - c.started + (Date.now() - TS.base) / 1000)) : 0; }
  function clock(sec) { return Math.floor(sec / 60) + ':' + ('0' + (sec % 60)).slice(-2); }
  function who(m) { return m.name || (m.number ? fmt(m.number) : T("Unknown")); }

  P.VIEWS.call = function () {
    if (TS.fail) return ('<section class="call"><div class="call__state">' + T("Call ended") + '</div><div class="call__name">') + esc(TS.fail) + '</div><div class="call__solo">' + avatar('', 'x', 'avatar--lg') + '</div></section>';
    var c = S.call, ms = c.members, group = ms.length > 1;
    var title = group ? T("Group call") : (ms[0] ? who(ms[0]) : T("Call"));
    if (c.state === 'ringing') {
      return '<section class="call"><div class="call__state">' + (group ? T("Incoming group call") : T("Incoming call")) + '</div><div class="call__name">' + esc(title) + '</div>' +
        (group ? '<div class="call__state">' + ms.map(who).map(esc).join(', ') + '</div>' : (ms[0] && ms[0].name && ms[0].number ? '<div class="call__state">' + esc(fmt(ms[0].number)) + '</div>' : '')) +
        (c.via ? ('<div class="call__via">' + T("Call for") + ' ') + esc(c.via) + '</div>' : '') +
        '<div class="call__solo">' + avatar(ms[0] && ms[0].name, ms[0] && ms[0].number, 'avatar--lg pulse', ms[0] && ms[0].avatar) + '</div>' +
        ('<div class="call__in"><button class="call__end" data-act="call-hangup" title="' + T("Decline") + '">') + ic('phone') + ('</button><button class="call__ok" data-act="call-answer" title="' + T("Accept") + '">') + ic('phone') + '</button></div></section>';
    }
    var state = c.state === 'calling' ? T("Calling …") : c.held ? T("On hold") : clock(elapsed());
    var tiles = group ? '<div class="ppl ' + (ms.length < 4 ? 'ppl--few' : '') + '">' + ms.map(function (m) {
      return '<div class="pp ' + (TS.talk[m.key] ? 'is-talk' : '') + '" data-key="' + m.key + '">' + avatar(m.name, m.number || m.key, '', m.avatar) + '<span class="pp__n">' + esc(m.state === 'ringing' ? T("ringing …") : m.held ? T("is holding") : who(m)) + '</span>' +
        (c.host ? '<button class="pp__x" data-act="call-kick" data-key="' + m.key + ('" title="' + T("Remove from the call") + '">') + ic('x') + '</button>' : '') + '</div>';
    }).join('') + '</div>' : '<div class="call__solo pp ' + (ms[0] && TS.talk[ms[0].key] ? 'is-talk' : '') + '" data-key="' + (ms[0] ? ms[0].key : '') + '">' + avatar(ms[0] && ms[0].name, ms[0] && (ms[0].number || ms[0].key), 'avatar--lg', ms[0] && ms[0].avatar) + '</div>';
    var active = c.state === 'active';
    var btn = function (act, icon, text, on, off) { return '<button class="cb ' + (on ? 'is-on' : '') + '" data-act="' + act + '"' + (off ? ' disabled' : '') + '><i>' + ic(icon) + '</i>' + text + '</button>'; };
    return '<section class="call"><div class="call__state" id="callTime">' + state + '</div><div class="call__name">' + esc(title) + '</div>' + (c.via ? ('<div class="call__via">' + T("Call for") + ' ') + esc(c.via) + '</div>' : '') +
      (group ? '<div class="call__state">' + (ms.length + 1) + ' ' + T("of") + ' ' + c.max + (' ' + T("participants") + '</div>') : (ms[0] && ms[0].name && ms[0].number ? '<div class="call__state">' + esc(fmt(ms[0].number)) + '</div>' : '')) + tiles +
      '<div class="call__btns">' + btn('call-mute', c.muted ? 'mute' : 'mic', T("Mute"), c.muted, !active) + btn('call-speaker', 'spk', T("Speaker"), c.speaker, !active) + btn('call-hold', 'hold', T("Hold"), c.held, !active) +
      btn('call-add', 'add', T("Add"), false, !active || c.held || ms.length + 1 >= c.max) + btn('call-min', 'svc', T("Home"), false) +
      ('</div><button class="call__end" data-act="call-hangup" title="' + T("Hang up") + '">') + ic('phone') + '</button></section>';
  };

  Object.assign(P.ACT, {
    'call-answer': function () { P.rpc('answer'); return true; },
    'call-hangup': function () { P.closeSheet(); P.rpc('hangup'); return true; },
    'call-mute': function () { P.rpc('mute', { state: !S.call.muted }); return true; },
    'call-speaker': function () { P.rpc('speaker', { state: !S.call.speaker }); return true; },
    'call-hold': function () { P.rpc('hold', { state: !S.call.held }); return true; },
    'call-kick': function (d) { P.rpc('kick', { key: +d.key }); return true; },
    'call-min': function () { S.callMin = true; P.callbar(true); if (S.locked && !S.data.pin) S.locked = false; },
    'call-show': function () { S.callMin = false; P.callbar(false); },
    'call-add': function () {
      var show = function () {
        var inCall = {}; S.call.members.forEach(function (m) { if (m.number) inCall[m.number] = 1; });
        var rows = (TS.contacts || []).filter(function (c) { return !inCall[c.number]; }).map(function (c) {
          return '<button class="row" data-act="call-pick" data-n="' + esc(c.number) + '">' + avatar(fullName(c), c.number, '', c.avatar) + '<span><div class="row__t">' + esc(fullName(c)) + '</div><div class="row__s">' + esc(fmt(c.number)) + '</div></span><span class="row__m" style="color:var(--p-acc-text)">' + small('plus', 20) + '</span></button>';
        }).join('');
        P.sheet(('<h3>' + T("Add participant") + '</h3><p>' + T("Up to") + ' ') + S.call.max + (' ' + T("people in one call. Now") + ' ') + (S.call.members.length + 1) + ('.</p><form class="csheet--form" data-form="call-number"><label class="field"><span>' + T("Name or number") + '</span><input name="number" maxlength="50" autocomplete="off" data-in="sheet-q"></label><div class="csheet__acts"><button class="lbtn lbtn--go">' + T("Call") + '</button></div></form>') + (rows || ('<p>' + T("No more contacts.") + '</p>')));
      };
      if (TS.contacts) show(); else loadContacts().then(show);
      return true;
    },
    'call-pick': function (d) { dial(d.n); return true; }
  });
  P.FORMS['call-number'] = function (form) { var n = P.sheetPick(form.elements.number.value); if (n) dial(n); };

  function setTimer(on) {
    clearInterval(TS.timer); TS.timer = null;
    if (!on) return;
    TS.timer = setInterval(function () {
      var c = S.call, el = document.getElementById('callTime');
      if (el && c && c.state === 'active' && !c.held) el.textContent = clock(elapsed());
      var bar = document.getElementById('callbarTime'); if (bar && c && c.started) bar.textContent = clock(elapsed());
    }, 1000);
  }

  function onCall(snap) {
    var before = S.call;
    if (snap.ended) {
      S.call = null; S.callMin = false; TS.talk = {}; setTimer(false);
      Sound.ringStop(); Sound.stop('ringback');
      if (before && before.state !== 'ringing') Sound.once('end', 0.8);
      P.closeSheet(); P.peekHide();
      if (TS.contacts) loadRecents();
      if (before && before.state === 'calling' && S.open && before.members && before.members.length === 1) offerVoice(before.members[0].number);
    } else {
      S.call = snap; TS.base = Date.now();
      if (!before || before.id !== snap.id) { S.callMin = false; TS.talk = {}; }
      if (snap.state === 'ringing' && !snap.quiet) { var rn = ringFor(snap); Sound.ring(rn, volume()); if (!before || before.id !== snap.id || before.state !== 'ringing') P.post('ringName', { name: rn }); } else Sound.ringStop();
      if (snap.state === 'calling') Sound.loop('ringback', 0.8); else Sound.stop('ringback');
      setTimer(snap.state === 'active');
      if (snap.state === 'ringing' && !S.open) {
        var m = snap.members[0] || {};
        P.peekShow({ app: 'phone', title: snap.members.length > 1 ? T("Group call") : who(m), text: T("Incoming call · F1 opens, Enter answers, Backspace declines") }, true);
      } else P.peekHide();
    }
    P.callbar(S.call && S.callMin);
    if (S.open) P.render();
  }

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'call') onCall(m.call || {});
    else if (m.type === 'talk') {
      TS.talk = {}; (m.ids || []).forEach(function (id) { TS.talk[id] = 1; });
      document.querySelectorAll('.pp[data-key]').forEach(function (el) { el.classList.toggle('is-talk', !!TS.talk[el.dataset.key]); });
    }
    else if (m.type === 'noteNear') { if (m.volume > 0.02) Sound.note(typeof m.name === 'string' ? m.name : 'default', Math.min(0.6, m.volume * 0.6)); }
    else if (m.type === 'ringNear') { if (S.call && S.call.state === 'ringing') return; if (m.volume > 0.02) Sound.ring(typeof m.name === 'string' ? m.name : 'default', Math.min(0.6, m.volume * 0.6)); else Sound.ringStop(); }
    else if (m.type === 'dial') { TS.pending = m.number; S.app = 'phone'; TS.tab = 'keys'; TS.dial = String(m.number || ''); if (S.open) P.render(); }
    else if (m.type === 'open') { if (m.data && m.data.call) onCall(m.data.call); if (!TS.contacts) loadContacts(); }
  });

  P.Tel = { myCard: myCard, fmt: fmt, avatar: avatar, label: label, contact: contactOf, volume: volume, contacts: function () { return TS.contacts || []; }, loadContacts: loadContacts, dial: dial, WHY: WHY, failed: failed, state: T };
})();
