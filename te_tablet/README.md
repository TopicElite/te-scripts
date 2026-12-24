# te_tablet

A tablet for FiveM: home screen with dock, folders and widgets, app store, settings, online banking, contacts
(from te_phone), games with a leaderboard, a workshop app for te_mechanic, and the apps of **te_apps** (mail,
social networks, Trendy, notes, photos, garage, services). Works with ESX, QBCore and Qbox through **te_bridge**.

## Requirements
- `te_bridge`, `oxmysql`
- optional: `te_apps` (most apps), `te_phone` (contacts), `te_mechanic` (workshop app), a banking script te_bridge
  knows for the bank app (te_banking, Renewed-Banking, qb-banking …; areas `banking` and `billing`)

## Setup
1. `ensure te_tablet` after `te_bridge` and `oxmysql`, then `te_apps`. The tables `te_tablet_*` are created on start.
2. Add the inventory item named like `Item` in the config (default `tablet`, see [Items](#items)).
3. Change settings in a `config.lua` next to `config.default.lua` (only the keys you change), for example the
   language `Locale` (`en` or `de`, texts in `locales/`).

## Items

`install/items/` holds the item of te_tablet (`tablet`): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the one
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the item there
instead (FiveM config → Items).

## Apps
- Built-in apps are listed in `Apps` of the config; an entry with `resource` only shows while that resource runs.
- Other resources add their apps with the export `RegisterApp` (te_apps does this for its apps). A page in a frame gets
  `tablet=1`, `theme`, `text` and `radii` (`panel:0,ctrl:0,…`, the corners of the tablet's own apps) in its address and the
  message `{ action: 'te:theme', theme, radii }` after a change of the UI theme.
- Web apps (a page in a frame) and changes to built-in apps (name, jobs, order, on/off) can be stored in the table
  `te_tablet_apps` (`id`, `type = 'web'`, `name`, `title`, `icon`, `url`, `color`, `jobs`, `enabled`, `sort`); it is
  read at start.
- Home screen: the tiles for mail and Life Invader get their content from te_apps; a tile is missing while te_apps does
  not run or the player may not open the app.
- Workshop app: the workshops come from te_mechanic (its export `GetWorkshops`), illegal ones as private. A customer
  cancels his own order under *My orders* until the first work step is done. `Workshops` in
  the config overrides single values of one, keyed by the job name: `{ label, coords = { x, y, z }, duty, private }`
  (`coords` for the route, `duty` = lowest grade that sees the order board, `private = true` hides name, place and
  mechanic from customers). Customers see
  their orders, staff the order board, bosses (the boss grade of the job) can export the orders of the last days as
  JSON or CSV. Names of customers in the export are known only while they are online.

## Commands
`/te_tablet_open` (de `/tablet`) opens the tablet, key `Key` in the config (players can change it in the game
settings). With `Locale = 'de'` the German name works as well; the English name always works and keeps the key
binding. Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

## Exports
Server: `RegisterApp(def)`, `UnregisterApp(id)`, `CanUseApp(src, id)` (the player has the app right now: jobs, switched
off). Client: `SendApp(id, payload)`, `IsOpen()`, `Close()`,
`OpenApp(id)`, `OpenWorkshop(message)`. Event: `te_tablet:ready` (server).
