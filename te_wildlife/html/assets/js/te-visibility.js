/* ============================================================================
   TE VISIBILITY

   Switches the interface off so that it costs no computing time while it is
   hidden.

   Why this is a component of its own:
   FiveM loads one CEF instance per resource with ui_page, and it stays
   for the whole runtime. A panel the player closed is
   therefore not gone — it is only invisible, and keeps drawing on its own.

   The core is a single decision: hide with display:none, not
   with opacity:0 or moving it. Only with display:none does the subtree drop out of
   the render tree, and only then does an IntersectionObserver report "not
   visible" — whereupon te-mesh.js ends its requestAnimationFrame loop
   completely. With opacity:0 it keeps running at full frame rate
   while the player drives through the city.

   requestAnimationFrame is NOT throttled automatically: that only happens
   when the document itself is hidden (document.hidden), and the browser knows
   nothing of that here — from its point of view the page is visible all the time.
   Own loops and timers therefore have to be stopped actively. That is what
   onChange() is for.

   Use:
     TEVisibility.mount(document.getElementById('app'));
     TEVisibility.onChange(function (visible) {
       if (!visible) clearInterval(pollTimer);
       else          pollTimer = setInterval(poll, 1000);
     });

   Lua counterpart:
     SendNUIMessage({ action = 'setVisible', visible = false })
     SetNuiFocus(false, false)
   ============================================================================ */
(function (global) {
  'use strict';

  var root = null;
  var visible = true;
  var listeners = [];

  function apply() {
    if (root) root.classList.toggle('te-hidden', !visible);
    for (var i = 0; i < listeners.length; i++) {
      try { listeners[i](visible); } catch (e) { /* one listener must not take the others down with it */ }
    }
  }

  var API = {
    /* root is the element that holds the whole interface.
       Without an argument document.body is used. */
    mount: function (el) {
      root = el || document.body;

      global.addEventListener('message', function (ev) {
        var d = ev.data;
        if (!d || d.action !== 'setVisible') return;
        API.set(!!d.visible);
      });

      /* ESC always closes. A player who cannot get out any more
         is a bug report. Through the TEUI.esc stack, so a dialog that
         registers later gets the key first. */
      global.TEUI.esc(function () {
        if (visible) API.close();
      });

      apply();
      return API;
    },

    set: function (v) {
      v = !!v;
      if (v === visible) return API;
      visible = v;
      apply();
      /* Measure again once when showing: under display:none
         getBoundingClientRect() returns 0x0, so a mesh area could not
         adapt meanwhile. Wait one frame so the
         layout really stands — otherwise you measure into the same tick
         in which the class just dropped. */
      if (visible && global.TEMesh) {
        requestAnimationFrame(function () { global.TEMesh.refresh(); });
      }
      return API;
    },

    /* Calls the close callback in Lua. SetNuiFocus(false,false) belongs
       there — otherwise the player stays caught in the mouse pointer. */
    close: function () {
      API.set(false);
      if (global.fetch && global.GetParentResourceName) {
        fetch('https://' + global.GetParentResourceName() + '/close', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json; charset=UTF-8' },
          body: '{}'
        }).catch(function () { /* expected in the browser without FiveM */ });
      }
      return API;
    },

    isVisible: function () { return visible; },

    /* fn(visible) is called on every change. Stop and restart own loops,
       timers, videos and polling here. */
    onChange: function (fn) { listeners.push(fn); return fn; }
  };

  global.TEVisibility = API;
})(window);
