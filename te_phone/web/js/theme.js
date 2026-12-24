/* Operator theme of the shared TE UI (accent, font, motion, scale, currency) from te_bridge as { action: 'te:theme' }.
   The page reloads when the language changes and the client sends the theme only on open and on change, so the
   last one is kept in localStorage and applied at once on load. */
(function () {
  var KEY = 'te_phone_ui_theme';
  function apply(t) {
    TEUI.theme(t);
    // the device size depends on the scale of the theme (fit() in phone.js)
    window.dispatchEvent(new Event('resize'));
    // an app frame (te_apps) is a document of its own: it fetches the theme when it loads, changes come through here
    var frame = document.getElementById('appFrame');
    if (frame && frame.contentWindow) frame.contentWindow.postMessage({ action: 'te:theme', theme: t, radii: window.Phone && window.Phone.frameRadii ? window.Phone.frameRadii() : undefined }, '*');
  }
  try {
    var saved = JSON.parse(window.localStorage.getItem(KEY) || 'null');
    if (saved) TEUI.theme(saved);
  } catch (e) { }
  window.addEventListener('message', function (e) {
    var m = e.data;
    // only the client sets the theme, never a page inside a frame
    if (!m || m.action !== 'te:theme' || (e.source && e.source !== window)) return;
    apply(m.theme);
    try { window.localStorage.setItem(KEY, JSON.stringify(m.theme || {})); } catch (e2) { }
  });
})();
