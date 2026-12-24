/* ---------------------------------------------------------------------------
   Sample data for the browser. Never used in game (TEH.isBrowser()).
   Open: html/index.html?view=contract | buyer, plus &status for the display.
   --------------------------------------------------------------------------- */
(function (global) {
  'use strict';

  var TEH = global.TEH;

  TEH.mocks.open = function (view) {
    if (view === 'buyer') {
      return {
        ok: true, trunk: true, account: 'black', total: 151600,
        rows: [
          { item: 'research_crates', label: 'Research crates', price: 9600, pocket: 0, trunk: 8, sum: 76800 },
          { item: 'chemical_canister', label: 'Chemical canisters', price: 8200, pocket: 0, trunk: 7, sum: 57400 },
          { item: 'data_drive', label: 'Data drive', price: 1900, pocket: 5, trunk: 0, sum: 9500 },
          { item: 'research_papers', label: 'Research papers', price: 2100, pocket: 3, trunk: 0, sum: 6300 }
        ]
      };
    }
    return { ok: true, status: 'open', fee: 15000, account: 'black', window: 90, balance: 42300, phase: 'idle' };
  };

  TEH.mocks['contract:buy'] = function () {
    return { ok: true, status: 'mine', fee: 15000, account: 'black', window: 90, left: 5400, balance: 27300, message: 'Access bought. You have 90 minutes.' };
  };
  TEH.mocks['buyer:sell'] = function () {
    return { ok: true, rows: [], total: 0, trunk: true, account: 'black', message: 'Sold for $ 151,600.' };
  };
})(window);
