/* ---------------------------------------------------------------------------
   Router: Lua says which view is open with which data.
     { action:'open',   view, data }   build the view anew and show it
     { action:'update', view, data }   replace the data of the open view
     { action:'setVisible', visible:false }  close (te-visibility.js)
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEH = global.TEH;
  var root = document.getElementById('app');
  var current = null;

  function mount(name, data) {
    var view = TEH.views[name];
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

  /* After every rebuild: put in the icons, measure the mesh areas. */
  TEH.refresh = function () {
    global.TEIcons.mount(root);
    global.TEMesh.refresh();
  };

  TEH.close = function () { global.TEVisibility.close(); };

  root.addEventListener('click', function (ev) {
    if (ev.target.closest('[data-close]')) TEH.close();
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

  /* In the browser: ?view=contract|buyer shows the view with sample data. */
  if (TEH.isBrowser()) {
    var wanted = new URLSearchParams(global.location.search).get('view') || 'contract';
    document.documentElement.style.background = '#2d2f33';
    mount(wanted, TEH.mocks.open(wanted));
  }
})(window);
