// Pure helpers of the shop window (no DOM), shared by app.js and src/test/js/te-coinshop-window.test.js.
(function (global) {
  'use strict';

  // "All" first, then the categories in the order of the catalogue (its sort column, dragged in the panel); a
  // category without a visible vehicle has no tab.
  function tabs(catalog, allLabel) {
    const filled = catalog.categories.filter(c => catalog.items.some(i => i.category === c.id));
    return [{ id: 'all', label: allLabel }].concat(filled);
  }

  // The category that stays open after the catalogue changed, else "All".
  function openTab(current, catalog) {
    return tabs(catalog, '').some(t => t.id === current) ? current : 'all';
  }

  // Name of the garage a vehicle is delivered to, '' when the server knows none.
  const garageOf = (data, item) => (data.garages || {})[item.vtype || 'car'] || '';

  // Tiles of the selected vehicle; one without a value is left out. `seats` comes later, from the client.
  function facts(data, item, seats) {
    return [
      { key: 'seats', icon: 'seat', value: seats > 0 ? seats : null },
      { key: 'trunk', icon: 'box', value: item.storage > 0 ? item.storage : null },
      { key: 'model', icon: 'tag', value: item.model || null },
      { key: 'delivery', icon: 'car', value: garageOf(data, item) || null },
    ].filter(f => f.value !== null);
  }

  // Text key with or without its garage/prefix part, so no sentence is left with a hole.
  const textKey = (key, value) => (value ? key : `${key}Plain`);

  const api = { tabs, openTab, garageOf, facts, textKey };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else global.ShopModel = api;
})(typeof window !== 'undefined' ? window : globalThis);
