# te_mechanic

Workshop system for ESX, QBCore and Qbox: workshops with lifts, dyno and paint booth, orders with a catalog of services,
spare parts from a workshop stash, wear and damage, tuning, towing, police inspection, billing, and a
React NUI (tablet, catalog, HUD). Player, jobs, money, items and stashes, usable items, target, menus,
text hints, vehicle properties, duty and multijob go through te_bridge.

The vehicle table is the one of the framework (ESX `owned_vehicles`, QBCore/Qbox `player_vehicles`, named by
te_bridge); te_mechanic adds its columns there (`mileage`, `wear`, `service_log`, `inspection_until`,
`inspection_fake`, `vin`, on QBCore/Qbox also `owner`). The vehicle and progress displays use the HUD script
te_hud when it runs.

Billing: a finished order is charged to the customer while he is online (bank account, else cash) and paid
to the business account of the workshop job (te_bridge area `society`). The business account only gets what was
really taken from the customer, and of that the share in `Pricing.workshopShare` (80 %; bills, deposits and custody alike). The customer is charged at most what he agreed to: the price of an order he placed
himself (catalog, his own car), an estimate he accepted, the towing fee he called for. An order written up for
somebody else (for example an owner who is away) can be worked on, but it is only billed after the owner accepts the
estimate the mechanic sends him (the tablet offers it until he agreed, also after the work). If the customer is
offline the order stays DONE: bill it when he is around, or he pays when he collects the car from custody. Each
order is billed once. Repair work added to a tow order needs an accepted estimate as well: the bill then asks for it
(`WorkGuard.overAgreedShare` tolerates small price changes).

Deposit (`Pricing.deposit`, by default the parts of an order from $10,000): the customer sees it in the catalog and in
the estimate, and it is taken from his bank account when he orders or accepts. Without cover there is no order. It
counts towards the bill, and the workshop gets it when the order ends. If the order is cancelled, he gets back what no
finished work stands against (offline: when he is back). If he cancels after the workshop accepted, or takes the car
out of custody early, the workshop keeps it (`forfeitOnReclaim`).

A customer who takes his car back out of custody pays the finished work he agreed to first (bank account, else cash);
if he cannot, the car stays. Work he did not agree to keeps the car until he accepts the estimate, or until
`Custody.reclaimFreeAfterHours` (48) have passed: then he gets it back and pays only the agreed part. With
`Custody.reclaimWithoutPayment = true` the car always goes back at once. `Custody.limitHours` ends custody in any case.
The former setting `Custody.releaseWithoutPayment` had no effect and is gone.

Workshop key: once the customer agreed, everybody on duty at that workshop can lock, drive and park his car, so it
can go into the workshop garage without him handing over a key. He agrees by placing the order himself, by accepting
the estimate, or by calling a tow the workshop accepted; it has to be the owner, a member of the faction that owns the
car, or somebody with a key. An order the mechanic writes up alone gives no key until the owner accepts the estimate. The
key is for this car and this workshop only and goes away when the order is cancelled, collected or reclaimed, when the
time limit ends, and while nobody of the workshop is on duty; as long as the car is in custody it stays. After billing
(also *Finish* on the tablet, which bills) the workshop keeps it for `Custody.keyGraceMinutes` (15), so the car can still
be parked for pickup; that time ends early when the car is parked or handed over, a restart does not extend it, and 0
takes the key with the billing. A billed car parked in the workshop garage is released for pickup right away. The key
holds after the customer logged out and after a restart. A key the customer gave somebody himself is never touched. It
needs te_garage as the key script (te_bridge area `keys`) for cars te_garage did not bring out; cars of another key
script are left alone.

The workshop storage opens only at a shelf, for employees of that workshop; the server checks both.

The server also checks the work itself: orders, estimates and scrapping need the vehicle on site (net id with the
right plate near the player), a step starts and finishes only near the vehicle and counts only after half its
duration (`WorkGuard` in the settings), and a finished tuning step stores only the tier that was sold. A tow can
only be called by the owner, his faction or a key holder, and is delivered only at the workshop.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_garage
ensure te_mechanic
```

| Resource | Needed | What for |
|---|---|---|
| te_bridge 1.2.0+ | **required** | framework, inventory and stashes, target, menus, money, log (`dependencies` in `fxmanifest.lua`) |
| te_garage | **required** | the workshop garage (vehicles in custody), keys and owner lookups of every order (`dependencies`; without it te_mechanic stays inactive and says so in the console) |
| oxmysql | **required** | database |
| te_hud | optional | vehicle condition display and the progress bar of the work steps; without it the work runs without a bar |
| te_economy | optional | prices from the price catalogue; without it all prices come from the settings |
| te_phone | optional | the customer's number on a towing order |
| te_staff | never needed | its Vehicles tab shows the admin tool next to Full tune while it runs (see Admin) |

The TE Admin Panel is not needed: everything is set in `config/config.lua`.

**te_carwax is not needed with te_mechanic.** te_mechanic brings car wax and paint sealant itself
(`Config.Protection.enabled = true`, the default) and refuses to start while te_carwax runs, because both
write `te_vehicle_protection`. Remove `ensure te_carwax` from your `server.cfg`. Only if you want to keep
te_carwax for wax and sealant, set `Protection.enabled = false` in your `config/config.lua`. te_mechanic also
refuses to start next to `rcore_tuning`.

te_economy is optional: without it, all prices come from the settings.

**Other workshop scripts.** `qb-mechanicjob` (part of the QBCore recipe) and `qbx_mechanicjob` save tuning and repairs into
the same column of the vehicle table, so the last one to write wins, and they repair without te_mechanic's wear, orders and
prices; `esx_mechanicjob` repairs with its workshop and the item `fixkit`. te_mechanic runs next to them and names each one
once in the console. Remove them, or keep them away from the same vehicles.

Tables are created at the first start (`server/core/schema.lua`): `te_mechanic_*`,
`te_mechanic_tuning`, and `te_vehicle_protection` (shared with te_carwax). The workshop stash needs
an inventory with stashes (ox_inventory, qb-inventory, lj-inventory, ps-inventory, qs-inventory). Every item in `Parts` (settings)
must exist in the inventory (item images are not included, see below).

## Items

`install/items/` holds the items of the workshop storage (`Parts` in the settings): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet; `nos_bottle` is made usable by te_mechanic itself. `car_wax` and `paint_sealant` are the
same items te_carwax uses.

On QBCore keep these two `unique = true` as in `qbcore.lua`: qb-inventory puts items that are not unique into one stack by
name alone, and the piece loses its metadata (which wax or sealant it is). Servers that added them earlier with `unique = false`:
change it and restart; stacks that already mixed keep the first one.

`tuning_module` is the module a tuner installs from the driver seat (pops & bangs, ESP); which one it is comes from
its metadata `kind` (`antilag`, `esp`), so it is a unique item.

Older versions named four items in German: `autowachs` is now `car_wax`, `lackversiegelung` is now `paint_sealant`,
`tuner_nos_flasche` is now `nos_bottle`, `tuning_modul` is now `tuning_module`. Add the new items to your inventory first. At start te_mechanic then moves
the old items in every workshop storage to the new names, with count and tier (`LegacyItems` in the settings; it
warns and leaves them while the new item is missing). Items players carry stay under the old name: rename them in
your inventory data, or keep the old items defined until they are used up. Shops, crafting recipes and other scripts
that hand out the old names need the new ones too. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

## Setup

Settings: `config/config.default.lua` holds all of them with their defaults (do not change it, every update
replaces it); your own `config/config.lua` (not part of the release) holds only the keys you change, same
layout, e.g. `return { Locale = 'de', Pricing = { workshopShare = 70 } }`. te_bridge merges it into the defaults
(export `loadConfig`): tables key by key, a list replaces the default list as a whole, and so do `Workshops` and
`Pricing.vehicleValues` (maps you fill with your own keys: your map replaces the examples). An unknown key or a
value of the wrong type is reported in the server console and ignored. Plain data only: points are
`{ x = , y = , z = , w = heading }`, not `vector4`; a model written `'@<key>'` is the model `Models.<key>`.
Changes count after a restart of te_mechanic.

- `Workshops`: workshops (job, points, lifts, stations); see The default workshop below.
- `Pricing`, `Parts`, `Services`: prices, parts, services.
- `Tuning`, `Protection`, `Wear`: tuning, wax/sealant, wear.
- Commands have a name per language (`command.<name>` in `locales/<lang>.lua`); the English name always
  works, a restricted command checks the ACE `command.<English name>` for every spelling. Admin tuning:
  `/admintuning` needs the ACE `command.admintuning`. Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.
  The setting `AdminGroup` is gone: it never took part in the check. Remove it from your `config/config.lua`, te_bridge
  reports it as an unknown setting otherwise.
- Admin: `/admintuning` (install catalogue parts on the current vehicle, free of charge) is also an admin tool of
  te_bridge, listed in `/teadmin` (or on te_staff's Vehicles tab next to Full tune while te_staff runs; place `vehicles.tuning`). Its ACE
  `command.admintuning` always counts; `AdminTuningStaffRight` lets a te_staff right count too (default `false`) in `/teadmin` and on te_staff's tab; the
  command `/admintuning` itself always needs the ACE.
- ACE overview: `command.admintuning` (admin tuning), `te_mechanic.admin` (`AdminAce`: install catalogue items at once
  without an order, cancel or close orders of any workshop), `command.mechanic_stock` (debug restock). Example:
  `add_ace group.admin command.admintuning allow`.
- Player commands: `/engine` (de `/motor`, default key G), `/roadsiderepair` (de `/notreparatur`),
  `/inspectionsticker` (de `/pruefplakette`), `/tuning`, `/uifix` (de `/fensterfix`, closes every window when
  the mouse cursor is stuck).
- Keys only (fixed names, changeable in the FiveM key settings): `indicator_left`/`indicator_right`/`hazards`
  (arrow keys), `teneon` (U), `teantilag` (K), `tedrift` (left Shift), `+tenitro` (left Ctrl), `+tepurge`
  (left Alt).
- Debug commands (`Debug = true`): `/mechanic_grip` (de `/mechaniker_griff`), `/mechanic_bones`
  (de `/mechaniker_knochen`), `/grip_off` (de `/griff_aus`), `/mechanic_lifts` (de `/mechaniker_buehnen`),
  `/mechanic_prop` (de `/mechaniker_objekt`), server `/mechanic_stock` (de `/mechaniker_lager`, fills the storage
  of every workshop, needs the ACE `command.mechanic_stock`).

## The default workshop

te_mechanic ships **one** workshop that works on the plain GTA V map, without any building map: `mechanic`
("Airfield Garage") on the open apron of the Sandy Shores Airfield. It has every station type, so every feature can
be tried right after installing: two car lifts, a truck lift, a bike lift, a paint booth with compressor, a dyno, a
spot for planes and helicopters, four tool carts, a shelf per storage area, the counter (tablet, blip), two catalog
spots and the workshop garage (custody). Vehicles leaving custody go to te_garage's public garage
`sandy_shores_hangar` on the same airfield.

- **Job:** the workshop key is the job name. `mechanic` exists on a fresh QBCore and Qbox. On ESX, create it with
  `install/jobs/esx.sql` (or use your own job: rename the key in your `config/config.lua`).
- **Moving it:** every point is relative to `anchor = { x, y, z, w }` (`right`, `forward`, `up`, `turn` in metres
  and degrees, seen along the anchor heading). Change only the anchor to move or turn the whole workshop; change a
  single point to move one station. Heights are measured on the ground in game when a player comes near, so
  `up = 0` means "on the floor". Absolute points `{ x = , y = , z = , w = }` keep working.
- **Catalog spots:** a catalog spot belongs to the station whose centre is nearest to it, within
  `Catalog.stationReach` (8 m, flat). The catalog there takes the vehicle on that station, not the one nearest to the
  customer, so a car on the next lift is never picked. A spot without a station that close looks around the player
  (`VehicleDistance`), as `/tuning` does elsewhere.
- **Floors that are not flat:** the truck lift, the paint booth and the dyno are measured at their centre and at the
  four corners of their model and stand on the highest of them, so no corner sinks into the ground; on a slope the
  downhill side stands a little above the floor.
- **Your own place:** put your own `Workshops` into `config/config.lua`; it replaces the default list as a whole.

### Workshops for building maps (`config/workshops.example.lua`)

Earlier versions shipped `bennys`, `peters` and `deadframe` as defaults. Each of them needs a matching building map
(MLO) that is not part of te_mechanic: on the plain map their lifts stand in walls or in the open air. They are now
examples in `config/workshops.example.lua`, which te_mechanic never loads.

**If you used one of them:** copy its entry (and the storage list at the top of the example file) into `Workshops` of
your `config/config.lua`, keep the key, and make sure the building map runs. With the same key everything saved
stays: orders (`te_mechanic_orders`), the stock of its storage (stash `mechanic_<key>`), the business account of the
job and vehicles in its workshop garage. Their `custody.returnGarage` names garages (`bennys_motorworks`, `peters`,
`deadframe`) that te_garage's example garages do not have: add them to te_garage or name a public garage.
At start te_mechanic warns once for every workshop garage or `returnGarage` te_garage does not know.
While a key is not configured, its orders and stock stay untouched in the database, nobody can work there, and
vehicles in its workshop garage come back to their owners when the custody time limit (`Custody.limitHours`) ends.

## Workshop management

The boss grade of the workshop job sees all orders of the workshop and may release, cancel, complete and bill those of
colleagues: `isboss` of the grade on QBCore and Qbox, the grade name `boss` on ESX. With `manage` set for a workshop
(`Workshops`), everyone from that grade on may do the same.

## Restarting te_mechanic

Restart te_mechanic, and te_bridge or te_garage which take it along, only while no player is connected, otherwise with
the next server restart. A client that has loaded the streamed props still uses them while the resource unloads them,
and the game can crash, also far away from a workshop. Chameleon paints look white after such a restart until the player reconnects.

## Times and statements

Order times, service book entries, the inspection date and the te_tablet workshop app show the player's own time zone:
the server sends Unix times (UTC), the page formats them. Times in the database are written and read in the database's
own time zone, so a database in UTC next to a server in another zone does not shift them.

Every booking names the order on both statements, for example "Airfield Garage · Order #12 · Repair" on the customer's
bank account and on the business account (texts `banking.reason.*` in `locales/`). Business accounts keep the text
with te_banking; other society scripts have no field for it.

## Streamed files

The workshop props (`stream/ina_*`: lifts, dyno, paint booth, parts in hand) are included. They are 3D models by
Inaarix ([forum.cfx.re/u/inaarix](https://forum.cfx.re/u/inaarix/summary)), published as open source with
the author's permission; please keep this credit when you reuse them (see `stream/NOTICE.md`). All model names are in `Models` (settings); you can put your own models there instead. The item
images are not part of this package.

The chameleon paint data (`data/carcols_gen9.meta`, `data/carmodcols_gen9.meta`, `data/carmodcols.ymt`,
`stream/vehicle_paint_ramps.ytd`) is included. It is taken unchanged from
[BJDevelopes/esx-chameleonpaint](https://github.com/BJDevelopes/esx-chameleonpaint) (state of 2025-09-13) and stays
under that repository's GPL-3.0, not under te_mechanic's AGPL-3.0: origin in `data/NOTICE.md`, license text in
`data/LICENSE-GPL-3.0.txt`. Without these files the 16 chameleon paints show black.

## The NUI

`web/` is the source (React, Vite); `html/` the built files. Build with `npm install && npm run build`
in `web/`. The message contract is in `web/NUI-CONTRACT.md`; exports for a car-play UI in
`CARPLAY_EXPORTS.md`.

Server export `GetWorkshops()`: job name → `{ label, duty, coords }` of every workshop (`duty` = lowest grade that works
there, `coords` = the counter); an illegal workshop only `{ private = true, duty }`. te_tablet's workshop app uses it.
`CancelOwnOrder(source, orderId)` lets a customer cancel his own order (→ `true`, or `false` and the reason as text);
`DepositKeptOnCancel()` says whether the workshop keeps the deposit once it accepted the order. In te_tablet the
customer cancels under *My orders*.
