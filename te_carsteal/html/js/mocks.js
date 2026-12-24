/* ---------------------------------------------------------------------------
   Sample data for a browser, never used in the game (TEC.isBrowser()).
   Open html/index.html?view=broker | yard, plus &card for the order card and
   &running for the book with a running order. Texts show as their keys.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEC = global.TEC;
  var running = new URLSearchParams(global.location.search).get('running') !== null;

  var tiers = [
    { from: 0, label: 'Laufbursche' }, { from: 60, label: 'Schrauber' },
    { from: 200, label: 'Profi' }, { from: 450, label: 'Legende' }
  ];

  function broker() {
    return {
      ok: true,
      place: 'Palmer-Taylor Kraftwerk',
      police: 4,
      refreshIn: 13 * 60,
      tiers: tiers,
      reputation: { points: 142, tier: 2, label: 'Schrauber', from: 60, nextAt: 200, delivered: 15, failed: 2, earned: 128400 },
      offers: [
        { id: 'a1', label: 'Sultan', tier: 2, pay: 9200, colour: 'Blau', rumour: true, police: 3 },
        { id: 'a2', label: 'Tailgater', tier: 1, pay: 5200, colour: 'Silber', rumour: false, police: 3 },
        { id: 'a3', label: 'Cognoscenti', tier: 3, pay: 15000, colour: 'Schwarz', rumour: true, police: 4 }
      ],
      order: running ? { label: 'Banshee', stage: 'hunt', left: 31 * 60 } : null
    };
  }

  TEC.mocks.open = function (view) {
    if (view === 'yard') {
      return {
        ok: true, vehicle: 'Banshee', plate: '41KXR293', colour: 'Rot', yard: 'Lagerhof Cypress Flats',
        base: 12400, percent: 86, pay: 10664, gain: 10, account: 'black_money',
        lines: [
          { label: 'Karosserie', value: '82 %', delta: -10 },
          { label: 'Motor', value: '91 %', delta: -6 },
          { label: 'Vorsprung', value: '19 min', delta: 9 },
          { label: 'Peilsender', value: 'ausgebaut', delta: 0 }
        ]
      };
    }
    return broker();
  };

  TEC.mocks.card = function () {
    return {
      title: 'Banshee', sub: 'Rot · 41KX····', stage: 'Suche', left: 1934,
      lines: [{ key: 'Area', value: 'Mirror Park' }, { key: 'Street', value: 'Nikola Avenue' }, { key: 'Near', value: 'Circle on the map' }]
    };
  };

  TEC.mocks['broker:take'] = function () { var b = broker(); b.offers = []; b.order = { label: 'Sultan', stage: 'hunt', left: 45 * 60 }; return b; };
  TEC.mocks['broker:cancel'] = function () { return broker(); };
  TEC.mocks['yard:accept'] = function () { return { ok: true, message: 'Abgegeben. 10.664 $ Schwarzgeld, 10 Ruf.' }; };
})(window);
