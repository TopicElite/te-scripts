/* The one way the workbench window draws an item picture (no DOM, tested in src/test/js/te-crafting-picture.test.js).
   Without a picture, or with one that did not load, every place shows the same icon. */
(function (global) {
  'use strict';

  var ICON = 'box';
  var broken = {};

  function esc(value) {
    return String(value).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }

  function placeholder() { return '<span class="tcr-noimg" data-icon="' + ICON + '"></span>'; }

  /* A url that failed once is not asked for again: the window is drawn anew on every click, and the broken picture
     would flash each time. */
  function html(url) {
    return url && !broken[url] ? '<img src="' + esc(url) + '" data-picture="' + esc(url) + '" alt="">' : placeholder();
  }

  function failed(url) { broken[url] = true; }
  function reset() { broken = {}; }

  var api = { html: html, placeholder: placeholder, failed: failed, reset: reset };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else global.ItemPicture = api;
})(typeof window !== 'undefined' ? window : globalThis);
