# te_garage

Garages for ESX, QBCore and Qbox: public, job and impound garages, keys with lock picking and hot-wiring, job fleets,
garage halls (interiors with several floors), a React NUI. Player, money, inventory, keys, fuel, target,
text hints, skill check, vehicle properties, business accounts and log go through te_bridge.

> **Vehicle table:** te_garage reads and writes the vehicle table of the framework: `owned_vehicles` on
> ESX, `player_vehicles` on QBCore/Qbox (names from te_bridge, `@te_bridge/imports/vehicledb.lua`). At the
> first start it adds its own columns there (`garage_id`, `type`, `fuel`, `engine`, `body`, `nickname`,
> `min_grade`, `server/schema.lua`; existing ones are kept). On QBCore/Qbox it also adds an `owner` column:
> personal vehicles get the citizenid there, job fleets `job:<name>`. Vehicles other scripts create are
> taken over automatically before a garage list is read.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_garage
```

The tables and columns are created at the first start (`server/schema.lua`, `sql/install.sql`).

Needs te_bridge 1.2.0 or newer and oxmysql. Optional: te_economy (prices in its catalogue), `bob74_ipl` (interiors of
the garage halls), the `lockpick` resource (minigame for lock picking, else the skill check of te_bridge), a target
script, an inventory with item hooks such as ox_inventory (guard against opening the trunk of a twin vehicle) —
all through te_bridge. Neither the TE Admin Panel nor te_staff is needed.

## Other garage and key scripts

te_garage brings garages **and** keys. Next to another script for the same job vehicles end up locked or in two places at
once, so take these out of `server.cfg` (te_garage names each one that runs once in the console and never stops it):

| Script | What happens next to te_garage |
|---|---|
| `qb-vehiclekeys` (part of every QBCore recipe), `qbx_vehiclekeys` | locks every vehicle it gave no key for as soon as somebody tries to get in and switches its engine off. te_bridge gives keys to te_garage only, so vehicles from te_garage and job vehicles such as the van of te_transport stay shut |
| `esx_vehiclelock` | a second lock key that opens owned vehicles past te_garage |
| `qb-garages`, `qbx_garages`, `esx_garage` | write into the same column whether a vehicle is parked (`state` / `stored`), but keep the garage in another one: vehicles are missing in one of the two or can be taken out twice. The migration of `esx_garage` also turns vehicles te_garage impounded into parked ones |

Any other key or garage script (wasabi_carlock, qs-vehiclekeys, cd_garage …) is a second system in the same way, te_garage
does not check for those. After removing `qb-vehiclekeys`, vehicles of scripts that do not use te_bridge (police cars, taxis
of the QBCore jobs) have no key system: everybody may drive them, and the lock key answers "This vehicle has no key
system." qb-newsjob asks `qb-vehiclekeys` directly and has to be adapted.

## Items

`install/items/` holds the items of te_garage (`lockpick` for breaking in and hotwiring): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

## Setup

- `config/config.default.lua`: all settings with their defaults — blips, peds, impound jobs and fees, lock
  picking (`Lockpick`, minigame `skillcheck` through te_bridge or the `lockpick` resource), spawn behaviour,
  log, garage halls (`Halls`: interiors, floors, prices; prices of job halls are paid from the business
  account, te_bridge area `society`). Do not change it, every update replaces it.
- `config/config.lua` (your own, not part of the release): only the keys you change, same layout, e.g.
  `return { ImpoundFee = { car = 600 }, Halls = { floorPrice = 75000 } }`. te_bridge merges it into the
  defaults (export `loadConfig`): tables key by key, a list replaces the default list as a whole, and so do
  `BlipCategoryLabels`, `GaragePeds.overrides` and `Halls.assign` (maps you fill with your own keys). An
  unknown key or a value of the wrong type is reported in the server console and ignored. Plain data only:
  points are `{ x = , y = , z = , w = heading }`, not `vector4`. Changes count after a restart of te_garage.
- `config/garages.lua` (yours, never shipped): the garages. The TE Admin Panel writes this file (module
  garages); without the panel copy `config/garages.default.lua` to it and edit the copy. It is a script of its own
  (`Config.Garages`, with `vector3`/`vector4`) and not merged like the settings. Because it is not part of the
  release, unpacking an update keeps it. An existing `garages.lua` keeps working.
- `config/garages.default.lua` (shipped, replaced by every update): the example garages (public garages and impounds
  of the GTA map), used only while there is no `config/garages.lua`.
- `config/garages.local.lua` (yours, never shipped, never written by the panel): optional changes on top. It runs
  right after the garages in the same way, so it can replace the list or change it:

  ```lua
  -- only my garages
  Config.Garages = {
      ['legion_square'] = {
          label = 'Legion Square', type = 'car', kind = 'public',
          coords = vector3(215.8, -810.1, 30.7),
          spawn = { vector4(229.7, -800.1, 30.6, 157.8) },
          blip = { sprite = 357, color = 3 },
      },
  }
  -- or keep the example garages and add or drop single ones
  -- Config.Garages['pd_garage'] = { label = 'Police', type = 'car', kind = 'job', jobs = { police = 0 }, … }
  -- Config.Garages['alamo_sea'] = nil
  ```

  The key is the `garage_id` stored at every parked vehicle: change a label freely, never a key. With the panel,
  leave this file away: it would change the panel's garages after them. An error in any of these files is reported in
  the server console and the file is skipped; a broken `garages.lua` does not bring the example garages back.

  Older versions of the example used German keys. te_garage moves vehicles, impound records and hall slots parked
  under them to the English keys by itself at the first start (one line "Old garage ids moved" in the log, nothing on
  later starts). A key that is still in your `Config.Garages` (an own or panel-generated file with the old names)
  stays as it is, and nothing moves while one of the garage files fails to load. The keys: `alamo_see` → `alamo_sea`, `cayo` → `el_burro_heights` (the place is in El Burro Heights), `flughafen` → `airport`, `flughafen_flugzeug` →
  `airport_planes`, `grapeseed_hangar_flugzeug` → `grapeseed_hangar_planes`, `hafen` → `port`, `impound_stadt` →
  `impound_city`, `pacific_bluffs_boot` → `pacific_bluffs_boats`, `parkhaus` → `car_park`,
  `sandy_shores_hangar_flugzeug` → `sandy_shores_hangar_planes`, `stadt` → `city`, `vespucci_helikopterplatz` →
  `vespucci_helipad`, `vespucci_helikopterplatz_flugzeug` → `vespucci_helipad_planes`.

### Installing on an existing server

Vehicles from your old garage script, and those other scripts keep adding (a vehicle shop, a coin shop), have no
`garage_id`. Nothing to migrate, they are resolved whenever a garage opens (`server/home.lua`):

- A stored vehicle without a te_garage garage lives in the public garage its old column names (QBCore/Qbox `garage`,
  ESX `parking`), directly or through `ExistingVehicles.legacyGarages` (`{ pillboxgarage = 'car_park' }`). Without one
  it is offered at every public garage of its type, or only at `ExistingVehicles.defaultGarage[<type>]`. "All
  locations" says "Any public garage", the waypoint leads to the nearest. Taking it out gives it a normal `garage_id`.
  A `garage_id` whose garage you removed counts the same.
- Vehicles out at a restart are parked again at the next start, with or without `garage_id`; one an officer took out of
  the impound goes back to the lot. After `restart te_garage` the vehicle itself still stands in the world: storing it
  removes it and keeps the condition from the database, taking it out of the list removes it too.
- Impounded by another script (state 2 without a te_garage impound record): released at any impound lot of its type,
  at once, for `depotprice` of the old script or `ImpoundFee`. The release fee is paid in cash, else from the bank account. te_garage's own impounds keep deadline and lot.
- Fleet vehicles (`job:<name>`) only show up in their faction's job garages, ESX society vehicles (column `job`) in
  none (set `owner` to `job:<name>` to make them fleet vehicles), vehicles of a registered house or workshop garage only there.
- No colours stored (only plate and model, or `{}` from qb-vehicleshop): the game would roll new ones each time. te_garage
  fills colours, pearl, rims and plate style with te_bridge's fixed look (`VehicleLook`) in every list and at the first
  take-out, and stores them then, one vehicle at a time. Extras and livery are kept from the first roll for the session
  and stored when parking. Parking only fills values that are missing; stored paint, tuning and damage stay.

### Settings at a glance

| Key | What it does |
|---|---|
| `Locale`, `Commands` | language, own command names (see below) |
| `Debug`, `Log` | debug lines (F8 console of every player near a vehicle and extra lines in the log file; off by default), own log file and console level (everything also goes to te_bridge `log`) |
| `Marker`, `BlipScale`, `BlipCategory`, `BlipCategoryLabels` | marker in a vehicle, blips of the garages |
| `GaragePeds` | the NPC at every garage (model, scenario, `overrides` per garage key) |
| `InteractKey`, `InteractDistance`, `InteractDistanceVehicle`, `ParkAtSpawnPoints` | opening and storing |
| `ServerCheckRadius`, `ParkMaxSpeed`, `ParkChaseBlock` | what the server checks itself: distance to the garage when taking out and storing, speed when storing, no storing with a player of the listed jobs close by (off by default) |
| `ImpoundFee`, `ImpoundJobs`, `ImpoundAdminJobs`, `ImpoundMaxDays`, `ImpoundReasonMinLen`, `ImpoundMaxDistance`, `ImpoundAdminPageSize`, `ImportLegacyImpound` | impound: fees per vehicle type, who may impound and release, limits |
| `ExistingVehicles` | vehicles without a te_garage garage: `legacyGarages` (old name → garage key), `defaultGarage` per type (see above) |
| `Spawn…`, `Unpark…`, `SpawnVerify`, `Preview` | taking out: free slot check, time budgets, checks of plate and tuning, preview |
| `LockEffects`, `Lockpick` | lock sounds/lights, lock picking and hot-wiring (item, minigame, alarm) |
| `FleetAce`, `FleetRenameByMembers`, `FleetMaxPerAdd`, `FleetPlatePrefixMaxLen`, `FleetPlateDigits` | job fleets |
| `Halls` | garage halls: interiors, floors, prices, `toolAce`, `assign` (garage key → hall) |

### Prices without te_economy

The impound fees (`ImpoundFee`), hall styles (`Halls.types.<hall>.style.price`) and extra floors (`Halls.floorPrice`)
come from these settings. When te_economy runs, te_garage seeds them into its price catalogue at the start and
takes the catalogue value from then on (`garage.impound.<type>`, `garage.hall.style.<hall>`, `garage.hall.floor`);
a price removed there is not for sale.

### What the server checks

Taking out and storing only work at the garage (marker, NPC or a spawn point within `ServerCheckRadius`), storing
only from the driver's seat of a vehicle at rest, and only the vehicle the plate belongs to. Own, house and job
garages take the owner's vehicles, a workshop's custody garage those of the owner or a key holder, the impound any
vehicle its manager drives there. The stored condition is read from the vehicle on the server
(engine and body health, the fuel script's `fuel` state bag); the client's values only fill a gap. A vehicle an
officer took out of the impound goes back only to the impound, and its owner gets no key for it. The key and lock
state bags are kept by the server: a value it did not set is put back, so no ConVar is needed for it.
`GiveKeys` (te_bridge `giveKeys`) hands out keys only for vehicles nobody secured yet.

## Permissions (ACE)

| ACE | For |
|---|---|
| `te_garage.fleet` (`FleetAce`) | the "Fleet" tab in job garages: add, rename and delete job vehicles |
| `te_garage.halls` (`Halls.toolAce`) | the layout tool of the garage halls (slots, gates, lifts of the interiors) |

```cfg
add_ace group.admin te_garage.fleet allow
add_ace group.admin te_garage.halls allow
```

The commands need no ACE: `/givekey` and `/removekey` are for every player, impounding and the impound management go
by job and grade (`ImpoundJobs`, `ImpoundAdminJobs`).

The hall layout tool is also an admin tool of te_bridge: `/teadmin` lists it for everyone with the ACE (and in
the staff menu te_staff when that runs). te_garage needs neither te_staff nor the panel.

## Commands and keys

Every command has a name per language (`command.<name>` in `locales/<lang>.json`); the English name always
works. Your own names go into `Commands` of the config, keyed by the English name (per language
`{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in
the te_bridge documentation.

- `/impound` (de `/beschlagnahmen`): impound a vehicle nearby (impound jobs only).
- `/givekey` (de `/schluesselgeben`), `/removekey` (de `/schluesselnehmen`): give the nearest player a key to
  the nearby vehicle or take it away.
- Keys (fixed names, changeable in the FiveM key settings): `+garage_togglelock` (M, lock/unlock),
  `+garage_hotwire` (H or `Lockpick.hotwire.key`, only with hot-wiring switched on).

## Language

`Locale` in the settings (`config/config.lua`) picks the language of all texts in the game and in the NUI:
`'en'` (default) or `'de'`. The texts live in `locales/en.json` and `locales/de.json` (flat key → text,
loaded through te_bridge `TE.locale`); a key missing in one language falls back to English. Lua texts use
`string.format` placeholders (`%s`, `%d`), NUI texts (keys starting with `ui_`) use `{name}` placeholders.
Notifications sent by the server carry a key (e.g. `cant_remove_owner`), the text is `notify_<key>`.
The NUI reads the locale files at build time, so after changing a `ui_` text run the build again (see
below). For another language add `locales/<lang>.json` with the same keys; the NUI only knows `en` and
`de` until it is added in `web/src/hooks/useLocale.js` and rebuilt.

The labels of the halls (`Halls.types`) and in `config/garages.lua` are plain config data, not locale keys;
the blip category heading and the lock pick option take their text from the locale files while they are `''`.
Impound reasons written by the system (e.g. "Stored by the police") are stored in the database in the
language active at that moment.

## Other resources

Exports for other resources (house garages of a housing script, a workshop script): `RegisterGarage`,
`UnregisterGarage`, `OpenGarage`, `ParkVehicle`, keys (`GiveKey`, `RemoveKey`, `HasKey`, `SecureVehicle`,
`RemoveVehicleKey`, `HasVehicleKey`, `GiveJobKey`), `DeleteWorldVehicle(plate)`, `ListGarages()` (the public garages), `DescribeVehicle(vehicle)` (where a stored or
impounded vehicle can be collected, also without a te_garage garage; te_bridge hands it to `getOwnedVehicles`), see
`server/api.lua`, `server/keys.lua`, `server/vehicledata.lua`, `client/api.lua`. te_bridge uses te_garage as its
built-in provider for the areas `keys` and `garage`.

For a workshop script there are also `RemoveJobKey(netId, job)` (counterpart of `GiveJobKey`), `FindVehicleByPlate(plate)`
(`{ netId, takenOutBy }` of the car in the world, by te_garage's own record before the plate text) and
`PlateForNetId(netId)`.

## With the TE Admin Panel (optional)

te_garage runs on its config files and te_bridge alone. With the TE Admin Panel the script modules **Garages** (edits
`config/garages.lua`) and **Fleet** (job vehicles, written straight into the vehicle table) belong to te_garage; switch
them on under *Settings → Modules*. Without the panel the same is done in game: garages in `config/garages.local.lua`,
fleets in the "Fleet" tab of a job garage (`te_garage.fleet`).

## The NUI

`web/` is the source (React, Vite); `html/` the built files the resource serves. Build with
`npm install && npm run build` in `web/`.
