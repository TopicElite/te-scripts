# te_carsteal

Car theft to order at a broker, for ESX, QBCore and Qbox. Framework, money, police on duty, police
alert, target, minigame and log come from te_bridge.

## Course of an order

1. **Broker.** After every server start he stands at one of `Config.Broker.places`, without a blip.
   Target option: *Talk to the broker*.
2. **Order book.** A few offers: vehicle, paint, highest payout and whether a tracker is suspected
   (the hint is not always right). The broker reshuffles after `Config.Offers.refresh`. On the left the
   own reputation with the ladder of tiers.
3. **Search.** No circle on the map from the start. Hints come in stages: the *area* when taking the
   order, the *street* from 450 m, from 120 m a small circle and the full plate. The order card at the
   right edge shows the time left. Only the server knows the exact position.
4. **Breaking in.** With a key script that can secure vehicles (te_bridge area `keys`, e.g. te_garage):
   pick the lock at the door, then hot-wire in the driver seat; only hot-wiring makes the vehicle count as
   stolen. Without one the vehicle is locked, and it counts as stolen once the thief sits at the wheel.
5. **Tracker.** If the vehicle has one, a police alert goes out (te_bridge area `dispatch`) and the
   police on duty sees the position every 12 seconds. Removing it: get out, vehicle stands still,
   target option *Look for a tracker* at the bonnet, minigame (te_bridge area `minigame`). Without a
   tracker a witness calls with 50 %.
6. **Yard.** The yard (always at least 1.2 km from the parking spot) appears with a route once the
   vehicle runs. Drive up, `[E]` *Present the vehicle*, inspection: deductions for body and engine,
   bonus for time left. With a tracker fitted or police near, the yard takes nothing. Paid to
   `Config.PayoutAccount` (black money by default).
7. **Reputation.** Every delivery brings reputation (by tier and condition), a failed order costs 6.

An order fails when the time is up, the vehicle is destroyed or it is returned to the broker. If the
connection drops, it is kept for `Config.ReconnectGrace`.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_garage      # optional: lock picking and hot-wiring
ensure te_carsteal
```

Needs te_bridge 1.2.0 or newer. Table (created at the first start): `te_carsteal_reputation`. Items: the lock pick of te_garage, if
used. Without a minigame script (te_bridge area `minigame`) the tracker cannot be removed; the rest works.
Frameworks without black money (QBCore, Qbox) need `Config.PayoutAccount = 'cash'` or `'bank'`.

Settings: copy the lines you change from `config/config.default.lua` into a `config/config.lua` next to it. Your `config.lua` must return a table like the default file: keep `local Config = {}` above and `return Config` below the `Config.…` lines you copy.

## For admins

Both commands have a name per language (`command.carsteal`, `command.carstealpoint` in
`locales/<lang>.json`); the English name always works. They need the ACE `command.<English name>`, which
covers every spelling:

* `/carsteal` (de `/autodiebstahl`) lists all running orders.
* `/carstealpoint` (de `/autodiebstahlpunkt`) prints the own position as
  `vec4(...)` into F8 and the clipboard.

Your own names go into `Config.Commands`, keyed by the English name (per language `{ de = '…' }`, `false`
turns a command off, `_english = false` drops the English names); see Command names in the te_bridge
documentation.

## Layout

```
config/     config.default.lua: settings, vehicles, parking spots, yards (your changes in config/config.lua)
locales/    texts de/en as JSON (keys ui_* go to the NUI)
shared/     settings loader, tiers, vehicles, plates
server/
  core/     te_bridge access, security, minigame checks, console, log
  reputation  reputation
  offers      order book
  orders      course, vehicle, hints, reconnect
  tracker     tracker, police alert, trackings
  yard        inspection and payout
  broker      place of the broker and calls from the book
client/      broker, hints and card, tracker, yard
html/        UI (TE UI, no build step). In a browser: html/index.html?view=broker|yard, &card, &running
```
