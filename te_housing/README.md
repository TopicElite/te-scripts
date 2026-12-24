# te_housing

Houses for FiveM: buying and renting through a real estate office (agents, viewings, contracts), keys with single
rights, one or two house stashes, furnishing inside and on a drawn plot, surveillance cameras, upkeep (house plant,
power on credit, defects), house garages with te_garage, a mailbox, a doorbell and burglaries with traces for the
police.

## Requirements

- [te_bridge](https://github.com/TopicElite/te-admin-panel/tree/main/te_bridge): framework (ESX, QBCore, Qbox), inventory with stashes (stash logs
  need ox_inventory or qb-inventory 2.1 and newer), target script, messages, dialogs, minigames (te_hud), dispatch,
  duty, log and business accounts (area `society`).
- `bob74_ipl` (or a similar resource) for the office interiors and the Eclipse penthouses of the default list; the
  other default interiors are part of the game. No extra map is needed.
- oxmysql. The tables (`te_housing_*`) are created at start; `sql/install.sql` is only to read.
- Optional: `te_garage` (house garages), `te_economy` (prices), `te_hud` (radial menu entries, skill games), a
  postal code list (`Config.Postals`) and shell models of your choice (`Shells` in the config). The default list
  names the K4MB1 Starter Shells, which do not come with this resource; a shell whose model is not streamed is left
  out of the agent lists by itself, and the server console names it once. A player who tries to enter a house
  whose shell is missing gets a message ("Interior not available") instead of being let in; a burglary of such a
  house does not start.
- Stashes are opened only by your inventory resource (through te_bridge), at the spot where the residents placed
  them in the house; the burglar's loot stash as well. The house menu only shows weight, slots and upgrades, it has
  no item view of its own and needs no item images.
- No music ships with this resource: build mode plays its own calm soundscape. For a track of your own put an
  `.ogg` into `html/dist` and set `Props.music.file`.

## Setup

1. `ensure te_housing` after `te_bridge` and `oxmysql`.
2. Settings: `config/config.default.lua` holds every setting with its default (stash types, burglary, upkeep,
   furniture catalogue, interiors, shells). Do not change it - put only what you change into a new
   `config/config.lua` in the same layout (`return { Agents = { job = 'realestate' } }`), an update keeps it. Change
   at least the job of the real estate office (`Agents.job`, its business account gets rent, deposits and
   commission), the office location, authority jobs and prices. A list (Interiors, Shells.list, Catalog ...) replaces
   the default list as a whole.
3. Admins: `add_ace group.admin te_housing.admin allow` in the server.cfg.
4. Burglary loot: `Robbery.stash` decides whether a burglar finds things of the residents, random loot or both, with
   limits, item lists and protection for offline residents. Settings and three examples: `docs/housing.md` in the
   documentation (Housing, "Burglary loot"). Mistakes are named in the console at the start.
5. Language of the texts: `Locale` (`en` or `de`), texts in `locales/`.

## Items

`install/items/` holds the items of te_housing (`lockpick` for the burglary and its gold loot): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

## Commands

Every command answers to its English name and, with `Locale = 'de'`, also to the German one in brackets. The
English name always works (and is the one to use for key bindings). Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation. The script checks the
permission itself (`te_housing.admin`, agents), there is no command ACE.

| Command | Who | What |
|---|---|---|
| `/furnish` (de `/einrichten`) | residents | build mode in the house or on the own plot |
| `/leavehouse` (de `/hausverlassen`) | everybody inside a house | the way out when the option at the exit is missing (a target script that fails); within 10 m of the exit |
| `/createhouse` (de `/hauserstellen`) | admins, agents | house creator |
| `/evicthouse <house>` (de `/hausraeumen`) | admins, agents | ends the tenancy or ownership after a question; the house stays and can be given away again |
| `/deletehouse <house>` (de `/hausloeschen`) | admins, agents | removes the house from the catalogue after a question; a resident loses it |
| `/housebuild` (de `/hausbau`), `/housetools` (de `/hauswerkzeug`) | agents | furnishing mode of the agent, agent tools |
| `/houseplot [house]` (de `/grundstueck`), `/showhouseplots` (de `/grundstueckezeigen`) | admins, agents | draw a plot, show the borders nearby |
| `/gethousepoint <point>` (de `/hauspunktlesen`), `/showhousepoints [interior]` (de `/hauspunktezeigen`), `/shellpoints` (de `/shellpunkte`) | admins, agents | read a point for the config, show the points of an interior, walk the points of a shell |
| `/fixhousepoints` (de `/hauspunktereparieren`) | admins, agents | add missing points to every house |
| `/givehouseprop <house> <model> [amount]` (de `/hausmoebelgeben`), `/houserobreset [house]` (de `/einbruchzuruecksetzen`) | admins, console | give furniture, lift the lock after a burglary |

The UI is Vue 2 in `html/src` and `html/public`, built into `html/dist` (`npm ci`, `npm run build` in `html/`).

Exports: `GetOwnedHouses(identifier)`, `GrantHouseProp(houseId, model, amount)` (server).

The UI uses TE UI 5 from te_bridge (`html/public/te-ui/`, copied by `scripts/sync-te-ui.sh`, do not edit there) and
follows the look set in the panel or in te_bridge's `Config.ui`. The bundled fonts Fira Sans, Fira Mono, DM Sans and
DM Mono are under the SIL Open Font License 1.1 (`OFL-*.txt` next to the font files), Homemade Apple under the Apache License 2.0 (`LICENSE-HomemadeApple.txt`); three.js and its
TransformControls (`html/public/vendor/`) under the MIT License.

Written by TopicElite. Licensed like the TE Admin Panel (AGPL-3.0).
