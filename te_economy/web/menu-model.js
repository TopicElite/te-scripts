/* Pure helpers of the price catalogue menu (no DOM), shared by app.js and src/test/js/te-economy-menu.test.js. */
(function (global) {
  'use strict';

  /* Same limit as EconomyRules.COMMENT_MIN: asked before the confirmation, so nobody confirms a write the server then
     refuses for a missing reason. The server still decides. */
  var COMMENT_MIN = 3;

  function has(text, term) { return String(text || '').toLowerCase().indexOf(term) !== -1; }

  /* Rows of a tab. Every tab has its own search text (filters.search[tab]); category, resource and origin only
     belong to the prices. */
  function rows(data, tab, filters) {
    if (tab === 'revisions') return data.revisions;
    var term = String((filters.search || {})[tab] || '').trim().toLowerCase();
    if (tab === 'categories') {
      return data.categories.filter(function (c) { return !term || has(c.key, term) || has(c.label, term); });
    }
    return data.entries.filter(function (e) {
      if (filters.category && e.category !== filters.category) return false;
      if (filters.resource && e.resource !== filters.resource) return false;
      if (filters.origin === 'own' && !e.own) return false;
      if (filters.origin === 'seed' && e.own) return false;
      return !term || has(e.key, term) || has(e.label, term);
    });
  }

  function commentMissing(text) { return Array.from(String(text || '').trim()).length < COMMENT_MIN; }

  var api = { rows: rows, commentMissing: commentMissing };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else global.EconomyMenuModel = api;
})(typeof window !== 'undefined' ? window : globalThis);
