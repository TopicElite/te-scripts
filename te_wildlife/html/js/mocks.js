/* ---------------------------------------------------------------------------
   Sample data for the browser. Never used in game (TEW.isBrowser()).
   Open: html/index.html?view=shop | station | findings
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEW = global.TEW;
  var now = Math.floor(Date.now() / 1000);

  var licenses = [
    { type: 'fishing', label: 'Fishing license', has: true, issuedBy: 'Joe Whitfield', issuedAt: now - 86400 * 55,
      expiresAt: now + 86400 * 5, soon: true },
    { type: 'hunting', label: 'Hunting license', has: true, issuedBy: 'Joe Whitfield', issuedAt: now - 86400 * 9,
      expiresAt: now + 86400 * 51, soon: false }
  ];

  var shop = {
    ok: true,
    payments: [{ account: 'cash', balance: 3120 }, { account: 'bank', balance: 1284250 }],
    canSell: true,
    equipment: [
      { item: 'WEAPON_MUSKET', label: 'Musket', price: 4500, max: 1, locked: false, needs: 'Hunting license' },
      { item: 'ammo-musket', label: '.50 Ball', price: 15, max: 50, locked: false },
      { item: 'WEAPON_KNIFE', label: 'Knife', price: 250, max: 1, locked: false }
    ],
    sellable: [
      { item: 'deer_meat', label: 'Deer meat', price: 750, count: 7 },
      { item: 'deer_hide', label: 'Deer hide', price: 900, count: 1 },
      { item: 'boar_meat', label: 'Boar meat', price: 900, count: 12 }
    ],
    licenses: licenses
  };

  var station = {
    ok: true,
    me: { name: 'Joe Whitfield', rank: 'Senior Ranger' },
    rights: { licenses: false, protection: true },
    types: [{ type: 'fishing', label: 'Fishing license' }, { type: 'hunting', label: 'Hunting license' }],
    species: [
      { id: 'mountain_lion', label: 'Mountain lion', protected: true, enabled: true },
      { id: 'fox', label: 'Fox', protected: true, enabled: false },
      { id: 'deer', label: 'Deer', protected: false, enabled: true, by: 'Mara Collins', at: now - 3600 * 30 },
      { id: 'coyote', label: 'Coyote', protected: false, enabled: true },
      { id: 'boar', label: 'Boar', protected: false, enabled: true }
    ],
    register: [
      { ref: 1, name: 'Omar Yilmaz', licenses: { hunting: { expires: now + 86400 * 40 }, fishing: { expires: now + 86400 * 12 } } },
      { ref: 2, name: 'Lena Brooks', licenses: { fishing: { expires: now + 86400 * 5, soon: true } } },
      { ref: 3, name: 'Maximilian Montgomery-Ashworth', licenses: { hunting: { expires: now + 86400 * 58 } } }
    ],
    incidents: [
      { id: 2, kind: 'poaching', text: 'Mountain lion is a protected species', area: 'Raton Canyon', at: now - 420, coords: { x: -1500, y: 4600, z: 40 } },
      { id: 1, kind: 'roadkill', text: 'Deer hit by a car', area: 'Near Senora National Park', at: now - 2700, coords: { x: 2100, y: 3500, z: 33 } }
    ]
  };


  var findings = {
    ok: true, species: 'Boar', protected: false, cause: 'Hit by a vehicle',
    kind: 'roadkill', minutes: 3, remaining: 7, area: 'Paleto Forest', gutted: false
  };

  TEW.mocks.open = function (view) {
    return { shop: shop, station: station, findings: findings }[view] || shop;
  };

  TEW.mocks['shop:buy'] = function (d) {
    if (d.account === 'cash') return { ok: false, error: 'You do not have enough money.' };
    return Object.assign({}, shop, { message: 'Purchase paid.' });
  };

  TEW.mocks['shop:sell'] = function () {
    return Object.assign({}, shop, { sellable: [], message: 'Sold for $ 16,950.' });
  };

  TEW.mocks['station:protect'] = function (d) {
    station.species.forEach(function (s) { if (s.id === d.species) { s.protected = d.protected; s.by = 'Joe Whitfield'; s.at = now; } });
    return { ok: true, species: station.species, message: 'Protection changed.' };
  };

  TEW.mocks['station:revoke'] = function (d) {
    station.register.forEach(function (p) { if (String(p.ref) === String(d.ref)) delete p.licenses[d.type]; });
    return { ok: true, register: station.register, message: 'License revoked.' };
  };

})(window);
