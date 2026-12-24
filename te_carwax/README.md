# te_carwax

Car wax and paint sealant for ESX, QBCore and Qbox. A workshop job uses an item on a vehicle, walks
round it point by point and the vehicle stays clean (wax) or gathers less dirt (sealant) for a while.
Framework, inventory, target, menu and progress bar come from te_bridge.

**Using te_mechanic? Then you do not need te_carwax.** te_mechanic brings wax and sealant itself and refuses
to start while te_carwax runs. Remove `ensure te_carwax` from your `server.cfg`. te_carwax is meant for
servers without te_mechanic.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_carwax
```

Needs te_bridge 1.2.0 or newer. Table (created at the first start): `te_vehicle_protection` (plate → wax and sealant), shared with
te_mechanic, which offers the same treatment inside its workshop orders.

## Switching from the old name

te_carwax was formerly te_autowachs. The server does not pick up the new name by itself:

1. Stop the server, delete the old folder `te_autowachs` and put `te_carwax` in its place.
2. In `server.cfg` change `ensure te_autowachs` to `ensure te_carwax`.
3. Move your `config.lua` into the new folder, if you had one; the settings keep their names.
4. Garage scripts that fire the take-out events must use the new names (`te_carwax:client:onTakeOut`,
   `te_carwax:server:syncOnTakeOut`, see Setup).

Saved data stays: wax and sealant live in `te_vehicle_protection`, which keeps its name, and the items
(`car_wax`, `paint_sealant`) are the same. Nothing has to be migrated.

## Items

`install/items/` holds the items of te_carwax (`car_wax`, `paint_sealant`): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

On QBCore keep both items `unique = true` as in `qbcore.lua`: qb-inventory puts items that are not unique into one stack by
name alone, and the piece loses its metadata (which wax or sealant it is). Servers that added them earlier with `unique = false`:
change it and restart; stacks that already mixed keep the first one.

## Setup

- `config.default.lua` (copy the lines you change into a `config.lua` next to it): jobs per vehicle class (`Config.JobsByClass`), the services with duration and item,
  language (`Config.Locale` = `en` or `de`). Your `config.lua` must return a table like the default file: keep `local Config = {}` above and `return Config` below the `Config.…` lines you copy.
- Items: every wax uses one item, every sealant another (`car_wax`, `paint_sealant` in the example);
  which service it is comes from `metadata.tier` = service id, set by the shop or the recipe.
- Garage scripts that restore the dirt level after taking a vehicle out can trigger
  `te_carwax:client:onTakeOut` (client, vehicle) and `te_carwax:server:syncOnTakeOut` (server,
  plate, net id) so the protection holds.
