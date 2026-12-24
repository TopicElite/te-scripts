# te_transport

Cash transport for a security company on ESX, QBCore and Qbox. A member plans a route in a planner
(`/transport`), picks up cases at stations, hands them over one by one at the chosen bank and returns
the van. The business account of the job gets a share of the value. Other players can rob the van with
thermite or C4; security can remove or defuse the charge and secure the scattered money.

Framework, items, money, keys, target, progress bar and police alert come from te_bridge.

## Install

```cfg
ensure te_bridge
ensure te_transport
```

Needs te_bridge 1.2.0 or newer. No tables: sessions and secured money live in memory and are gone after a restart.

## Items

`install/items/` holds the items of te_transport (`thermite`, `c4_bomb`, and `markedbills` as loot where the framework has no black money): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

## Setup (`config.default.lua`; put the lines you change into a `config.lua` next to it)

Your `config.lua` must return a table like the default file: keep `local Config = {}` above and `return Config` below the `Config.…` lines you copy.

- `Config.Job`: the job that runs transports and its minimum grade (example `security`, grade 3).
- `Config.SpawnPoint`, `Config.DeliveryPoints`, `Config.Stations`: places; the station labels and
  coordinates are examples.
- A bank employee (`Config.DeliveryPedModel`) stands at every delivery point. When te_banking runs and has its own
  employee within 3 m of a delivery point, te_transport puts its options on that employee instead, so only one
  stands behind the counter; with te_banking stopped (or its employees switched off) the own one comes back.
  The z of a delivery point may be the floor or a player's standing height: the employee is put on the floor below.
- Client exports for other scripts: `DeliveryPoints()` and `Stations()`, read-only copies
  `{ { id, label, coords = { x, y, z, w } } }` of the places in use.
- `Config.Levels`, `Config.PayoutPercent`: what a transport is worth and which share is paid to the
  business account (te_bridge area `society`; without a banking script nothing is paid and the driver
  is told so).
- `Config.CaseRange` (150 m): how far from the van somebody may walk with a case in the hands, see "Cases" below.
- `Config.Thermite`, `Config.C4`: items and timers; `Config.LootItem` is paid where the framework has no
  black money. `Config.LootItemMode = 'worth'` (default) gives one piece per pile with the value in its metadata `worth`,
  as QBCore scripts expect it of `markedbills` (keep the item `unique` there); `'amount'` gives as many pieces as the
  pile is worth, for an item without weight.
- The options to attach thermite or C4 are only shown to players who carry the item and whose job is not `Config.Job`.
- `Config.Locale`: `en` or `de`.
- `Config.Commands`: your own names for the planner command `/transport` (de `/werttransport`, from
  `command.transport` in `locales/<lang>.json`), keyed by the English name, which always works; `false` turns it
  off. See Command names in the te_bridge documentation.

- `Config.Map`: no map image ships with the resource. Without one the route planner draws the places
  on a neutral grid and, while it is open, shows every station and bank as a blip on the map of the
  pause menu (ESC), and for two more minutes after closing it. To use your own image, put it into `html/assets/` (png, jpg or webp), add the line
  `'html/assets/<file>'` to `files` in `fxmanifest.lua`, set `image = 'assets/<file>'` and `bounds` to the GTA coordinates of its left, right, bottom and top edge.

## Keys

The van gets a key for the whole job (te_bridge area `keys`), wherever the driver stands when he starts the tour. A key
script that only knows keys per player gives the driver his key when he walks up to the van. Do not run `qb-vehiclekeys` or
`qbx_vehiclekeys` next to te_garage: they lock the van for everybody (README of te_garage, "Other garage and key scripts").

## Cases

The server knows where every case is: at its station, in somebody's hands, in the trunk or handed over. It never just
disappears:

- Getting into the van with a case stores it in the trunk; any other vehicle is refused until the case is stored.
- Dead, disconnected or further than `Config.CaseRange` from the van: the case goes back to where it was taken from (the
  trunk, or its station, which then opens again). The player reads where it is.
- Robbed: a case in the hands belongs to the loot. Cases the bank already took do not. The empty van is then returned as
  usual, without a payout.
- The van deleted by something else, the driver leaving or the resource stopping ends the tour with its cases.

The options on the van are there for everybody each time the van comes into sight, also after a death, a long walk or
for somebody who joins the company later. Members with the rank can take cases out and hand them over; picking up at the
stations and the return belong to the driver.
