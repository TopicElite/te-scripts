/* ============================================================================
   TE VISIBILITY — TE UI

   Switches the interface off so that it costs no more processing time
   while hidden.

   Why this is a separate component:
   FiveM loads a separate CEF instance per resource with ui_page, and it stays
   alive for the whole runtime. A panel the player has closed is therefore
   not gone — it is only invisible, and keeps drawing unless told otherwise.

   The core is a single decision: hide with display:none, not with
   opacity:0 or by moving it away. Only with display:none does the subtree
   leave the render tree, and only then does an IntersectionObserver report
   "not visible" — after which te-mesh.js stops its requestAnimationFrame
   loop completely. With opacity:0 it keeps running at full frame rate
   while the player drives through the city.

   requestAnimationFrame is NOT throttled automatically: that only happens
   when the document itself is hidden (document.hidden), and the browser
   knows nothing of that here — from its point of view the page is visible
   the whole time. Your own loops and timers must therefore be paused
   actively. That is exactly what onChange() is for.

   Usage:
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
    /* root is the element that contains the whole interface.
       Without an argument, document.body is used. */
    mount: function (el) {
      root = el || document.body;

      global.addEventListener('message', function (ev) {
        var d = ev.data;
        if (!d || d.action !== 'setVisible') return;
        API.set(!!d.visible);
      });

      /* ESC always closes. A player who cannot get out again
         is a bug report. */
      global.addEventListener('keydown', function (ev) {
        if (ev.key === 'Escape' && visible) API.close();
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
         adapt in the meantime. Wait one frame so the layout has really
         settled — otherwise the measurement lands in the same tick in
         which the class was just removed. */
      if (visible && global.TEMesh) {
        requestAnimationFrame(function () { global.TEMesh.refresh(); });
      }
      return API;
    },

    /* Calls the close callback in Lua. SetNuiFocus(false,false) belongs
       there — otherwise the player stays trapped in the mouse cursor. */
    close: function () {
      API.set(false);
      if (global.fetch && global.GetParentResourceName) {
        fetch('https://' + global.GetParentResourceName() + '/close', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json; charset=UTF-8' },
          body: '{}'
        }).catch(function () { /* expected in a browser without FiveM */ });
      }
      return API;
    },

    isVisible: function () { return visible; },

    /* fn(visible) is called on every change. Pause and restart your own
       loops, timers, videos and polling here. */
    onChange: function (fn) { listeners.push(fn); return fn; }
  };

  global.TEVisibility = API;
})(window);
