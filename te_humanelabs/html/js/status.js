/* ---------------------------------------------------------------------------
   Status display at the left screen edge while you are on the site during a
   heist: alarm level with its thresholds, cameras.
     { action:'status', data }  data null = hide
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEH = global.TEH;
  var host = document.getElementById('status');

  var STAGES = ['ui_quiet', 'ui_sensor_triggered', 'ui_security_on_its_way', 'ui_full_alarm'];

  function minutes(seconds) {
    var m = Math.floor(seconds / 60);
    var s = seconds % 60;
    return m + ':' + (s < 10 ? '0' : '') + s;
  }

  function show(d) {
    if (!d) {
      var old = host.firstChild;
      if (!old) return;
      old.classList.remove('is-in');
      setTimeout(function () { if (old.parentNode && !old.classList.contains('is-in')) old.remove(); }, 220);
      return;
    }

    var fresh = !host.firstChild;
    var level = d.alarm >= 65 ? 'is-crit' : d.alarm >= 35 ? 'is-warn' : '';
    var fill = d.alarm >= 65 ? 'crit' : d.alarm >= 35 ? 'warn' : 'ok';

    host.innerHTML = '<div class="teh-status' + (fresh ? '' : ' is-in') + '">' +
      '<div class="teh-status__head"><span class="te-label">' + TEH.t('ui_alarm_level') + '</span>' +
      '<span class="teh-status__value te-num ' + level + '">' + d.alarm + ' %</span></div>' +
      '<div class="te-gauge"><div class="te-gauge__track"><div class="te-gauge__fill te-gauge__fill--' + fill + '" style="width:' + d.alarm + '%"></div></div></div>' +
      '<div class="teh-status__row"><span>' + TEH.t('ui_situation') + '</span><span>' + TEH.esc(TEH.t(STAGES[d.stage] || STAGES[0])) + '</span></div>' +
      '<div class="teh-status__row"><span>' + TEH.t('ui_cameras') + '</span><span>' +
      (d.cameras ? TEH.t('ui_on') : TEH.t('ui_off_') + minutes(d.camsLeft || 0)) + '</span></div>' +
      '</div>';

    if (fresh) {
      var card = host.firstChild;
      requestAnimationFrame(function () { requestAnimationFrame(function () { card.classList.add('is-in'); }); });
    }
  }

  global.addEventListener('message', function (ev) {
    var msg = ev.data;
    if (msg && msg.action === 'status') show(msg.data || null);
  });

  if (TEH.isBrowser() && new URLSearchParams(global.location.search).get('status') !== null) {
    show({ alarm: 47, stage: 1, cameras: false, camsLeft: 214 });
  }
})(window);
