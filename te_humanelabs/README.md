# te_humanelabs

A heist on the Humane Labs research lab for FiveM.

1. **Contact:** sells access to the lab for a down payment (dirty money), only when enough units are on
   duty. Then the crew has 90 minutes to break in.
2. **Three ways in:** take the keycard from a lab employee at gunpoint and swipe it (quiet), cut the vent
   grille with a bolt cutter (minigame, risky) or drill the roller door motor (loud, full alarm).
3. **Alarm level 0–100:** rises with time, loot, noise and shots. A silent sensor call to the police, then a
   security team, at 100 full alarm with more teams in waves. Cameras can be shut down once (minigame).
4. **Loot:** carry crates to a vehicle and load them into the trunk, search lockers, open the cold room for
   the sample case (minigame).
5. **Buyer:** buys everything at once, from the pockets and from the trunk of the vehicle next to him.

After a heist the lab stays closed for 72 hours.

## Requirements

- `te_bridge` 1.2.0 or newer with a framework (ESX, QBCore or Qbox) and an inventory; the trunk needs an inventory that has
  trunks (ox_inventory, qb-inventory 2.x)
- `oxmysql`
- Optional through te_bridge areas: a target script, a dispatch script, a duty script, a minigame script
  (the vent, cameras and cold room need one), a log script

## Installation

1. `ensure te_humanelabs` after `te_bridge`.
2. Settings: `config.default.lua` holds every setting with its default. Put only what you change into a
   `config.lua` next to it (it returns a table as well); updates then never overwrite your values.
   Language: `Locale = "de"` or `"en"` (texts in `locales/`).
   Worth a look: jobs, prices, coordinates, items.
3. Create the items in your inventory: `hl_keycard`, `boltcutter`, `drill`, `sample_case` and the goods
   `chemical_canister`, `research_crates`, `cryo_container`, `prototype_parts`, `data_drive`,
   `research_papers` (ready-made entries: [Items](#items)). Missing items are listed in the console at the start.
4. Staff commands by ACE, e.g. `add_ace group.admin command.humanelabs allow` (also `humanelabsreset`,
   `humanelabsstop`, `humanelabspoint`). In German they are also `laborstatus`, `laborzuruecksetzen`,
   `laborstopp`, `laborpunkt`; the English names always work and the ACE of the English name covers both.
   Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

The tables `te_humanelabs_state` and `te_humanelabs_cases` are created on the first
start.

## Items

`install/items/` holds the items of the heist (keycard, tools, sample case, goods): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

On QBCore keep `hl_keycard` `unique = true` as in `qbcore.lua`: qb-inventory puts items that are not unique into one stack by
name alone, and the piece loses its metadata (the heist it belongs to). Servers that added them earlier with `unique = false`:
change it and restart; stacks that already mixed keep the first card's.
