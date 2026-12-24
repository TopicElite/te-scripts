/* ---------------------------------------------------------------------------
   Findings of a carcass for rangers: species, cause of death, time lying. Who
   shot it is deliberately not in it.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEW = global.TEW;
  var esc = TEW.esc;

  function minutes(n) {
    if (n <= 0) return TEW.t('ui_just_now');
    return n === 1 ? TEW.t('ui_1_minute') : n + TEW.t('ui_pre_minutes');
  }

  TEW.views.findings = {
    mount: function (root, d) {
      var state = d.gutted ? TEW.t('ui_gutted')
        : d.kind === 'hunted' ? TEW.t('ui_usable')
        : d.kind === 'roadkill' ? TEW.t('ui_not_usable_run_over')
        : TEW.t('ui_not_usable');

      root.innerHTML = '<div class="te-panel tew-panel--findings">' +
        TEW.masthead({ icon: 'paw', title: d.species || TEW.t('ui_animal'), sub: d.area || TEW.t('ui_outside_the_hunting_areas') }) +
        '<div class="tew-section" data-te-mesh data-mesh-density="2.4"><div class="tew-record"><div class="tew-record__main">' +
        '<dl class="te-kv">' +
        '<dt>' + TEW.t('ui_cause_of_death') + '</dt><dd>' + esc(d.cause) + '</dd>' +
        '<dt>' + TEW.t('ui_lying_for') + '</dt><dd class="te-num">' + minutes(d.minutes || 0) + '</dd>' +
        '<dt>' + TEW.t('ui_disappears_in') + '</dt><dd class="te-num">' + minutes(d.remaining || 0) + '</dd>' +
        '<dt>' + TEW.t('ui_condition') + '</dt><dd>' + esc(state) + '</dd>' +
        '<dt>' + TEW.t('ui_species_protection') + '</dt><dd>' + (d.protected ? TEW.status(TEW.t('ui_protected'), 'warn') : TEW.t('ui_no')) + '</dd>' +
        '</dl></div></div></div>' +
        '<div class="tew-foot"><button type="button" class="te-btn te-btn--ghost" data-close><span>' + TEW.t('ui_close') + '</span></button></div>' +
        '</div>';

      TEW.refresh();
    }
  };
})(window);
