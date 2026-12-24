/* ---------------------------------------------------------------------------
   Router: Lua says which view is open with which data.
     { action:'open',   view, data }   rebuild the view and show it
     { action:'update', view, data }   replace the data of the open view
     { action:'setVisible', visible:false }  close (te-visibility.js)
     { action:'copy', text }           text to the clipboard
   Every message may carry texts (locale keys ui_*), kept in TEC.texts.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEC = global.TEC;
  var root = document.getElementById('app');
  var current = null;

  function mount(name, data) {
    var view = TEC.views[name];
    if (!view) return;

    if (current && current.view.unmount) current.view.unmount();
    global.TEMesh.unmount(root);

    current = { name: name, view: view };
    view.mount(root, data || {});

    var panel = root.querySelector('.te-panel');
    if (panel) {
      panel.classList.add('te-enter');
      requestAnimationFrame(function () { requestAnimationFrame(function () { panel.classList.add('te-enter--in'); }); });
    }

    global.TEVisibility.set(true);
  }

  /* After every rebuild: insert icons, measure mesh surfaces. */
  TEC.refresh = function () {
    global.TEIcons.mount(root);
    global.TEMesh.refresh();
  };

  TEC.close = function () { global.TEVisibility.close(); };

  root.addEventListener('click', function (ev) {
    if (ev.target.closest('[data-close]')) TEC.close();
  });

  // Copies a text to the clipboard (admin point command); the NUI may not use navigator.clipboard.
  function copyText(text) {
    var area = document.createElement('textarea');
    area.value = String(text || '');
    document.body.appendChild(area);
    area.select();
    try { document.execCommand('copy'); } catch (e) { /* not allowed: the console has it anyway */ }
    document.body.removeChild(area);
  }

  global.addEventListener('message', function (ev) {
    var msg = ev.data;
    if (!msg || !msg.action) return;

    if (msg.texts) TEC.texts = msg.texts;
    if (msg.language) document.documentElement.lang = msg.language;
    if (msg.theme) global.TEUI.theme(msg.theme);
    if (msg.action === 'open') mount(msg.view, msg.data);
    if (msg.action === 'copy') copyText(msg.text);
    if (msg.action === 'update' && current && current.name === msg.view && current.view.update) {
      current.view.update(msg.data || {});
    }
  });

  global.TEUI.listen();
  global.TEVisibility.mount(root);
  global.TEVisibility.set(false);
  global.TEVisibility.onChange(function (visible) {
    if (!visible && current) {
      if (current.view.unmount) current.view.unmount();
      global.TEMesh.unmount(root);
      root.innerHTML = '';
      current = null;
    }
  });

  /* In a browser: ?view=broker|yard shows the view with sample data. */
  if (TEC.isBrowser()) {
    var wanted = new URLSearchParams(global.location.search).get('view') || 'broker';
    document.documentElement.style.background = 'var(--te-scene)';
    mount(wanted, TEC.mocks.open(wanted));
  }

  global.TEUI.ready();
})(window);
