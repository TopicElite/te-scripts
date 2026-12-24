/* ---------------------------------------------------------------------------
   Router: Lua says which view is open with which data.
     { action:'open',   view, data }   build the view anew and show it
     { action:'update', view, data }   replace the data of the open view
     { action:'setVisible', visible:false }  close (te-visibility.js)
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEW = global.TEW;
  var root = document.getElementById('app');
  var current = null;

  function mount(name, data) {
    var view = TEW.views[name];
    if (!view) return;

    if (current && current.view.unmount) current.view.unmount();
    global.TEMesh.unmount(root);

    current = { name: name, view: view };
    view.mount(root, data || {});

    var panel = root.querySelector('.te-panel');
    if (panel) {
      panel.classList.add('te-enter');
      requestAnimationFrame(function () { requestAnimationFrame(function () { panel.classList.add('te-enter--in'); }); });
      // te-ui.css starts an entering panel transparent: never leave it there if no frame comes.
      setTimeout(function () { panel.classList.add('te-enter--in'); }, 80);
    }

    global.TEVisibility.set(true);
  }

  /* After every rebuild: put in the icons, create and measure the mesh areas.
     mount() is required: refresh() alone creates no new areas, so the mesh
     stayed off in every view before. */
  TEW.refresh = function () {
    global.TEIcons.mount(root);
    global.TEMesh.mount(root);
    global.TEMesh.refresh();
  };

  TEW.close = function () { global.TEVisibility.close(); };

  root.addEventListener('click', function (ev) {
    if (ev.target.closest('[data-close]')) TEW.close();
  });

  global.addEventListener('message', function (ev) {
    var msg = ev.data;
    if (!msg || !msg.action) return;

    if (msg.action === 'open') mount(msg.view, msg.data);
    if (msg.action === 'update' && current && current.name === msg.view && current.view.update) {
      current.view.update(msg.data || {});
    }
  });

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

  /* In the browser: ?view=shop|station|findings shows the view with sample data. */
  if (TEW.isBrowser()) {
    var wanted = new URLSearchParams(global.location.search).get('view') || 'shop';
    document.documentElement.style.background = '#2b3a2a';
    mount(wanted, TEW.mocks.open(wanted));
  }
})(window);
