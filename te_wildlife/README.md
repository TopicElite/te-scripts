# te_wildlife

Wild animals, hunting, a game dealer and ranger tools for FiveM.

- **Animals** (deer, boar, coyote, mountain lion, fox with an add-on model) live in hunting areas while
  players are near, only on walkable ground, never in closed areas. Each species has its own behaviour.
- **Hunting** with the musket: only animals killed with it can be gutted (with a knife). The musket does not
  hurt players. Carcasses stay for 10 minutes.
- **Rangers** (jobs in `Ranger.jobs` of the config): poaching and roadkill alerts (blips and a dispatch script),
  inspect and remove carcasses, a ranger station with the license register, species protection and the
  list of alerts.
- **Game dealer:** equipment (weapons with a serial, entered into a weapon register if
  there is one), buys game of unprotected species. **Fence:** buys everything for dirty money, more for
  protected species.

## Requirements

- `te_bridge` 1.2.0 or newer with a framework (ESX, QBCore or Qbox) and an inventory
- Optional through te_bridge areas: a target script, a license script (hunting/fishing licenses), a
  dispatch script, a duty script, a log script

**Hunting license:** `LicenseRule` in the config decides what needs one (buying, selling, weapons, hunting) and what counts: the
license of a license script, the item `hunting_license`, or either (default). With a license script (QBCore and Qbox always
have one, ESX with esx_license) everything needs the license; without one everybody may sell and buy ammunition, weapons and
hunting need the item. An item issued to somebody else does not count (`borrowed`).

`/huntinglicense <server id> [remove]` (German `/jagdschein`, console, ACE `command.huntinglicense`) issues it or takes it away. ESX with
esx_license needs the type once: `INSERT INTO licenses (type, label) VALUES ('hunting', 'Hunting license');`, then restart
esx_license. No licenses at all: `LicenseRule = { required = false }`.

Every setting with examples per framework: [leisure guide](https://topicelite.github.io/te-admin-panel/leisure/#hunting-license).

## Installation

1. `ensure te_wildlife` after `te_bridge`.
2. Settings: `config.default.lua` holds every setting with its default. Put only what you change into a
   `config.lua` next to it (it returns a table as well); updates then never overwrite your values.
   Language: `Locale = "de"` or `"en"` (texts in `locales/`).
   Worth a look: jobs, areas, prices.
3. Create the items in your inventory: `deer_meat`, `deer_hide`, `deer_antler`, `boar_meat`, `boar_hide`,
   `boar_tusk`, `coyote_meat`, `coyote_hide`, `mtlion_meat`, `mtlion_hide`, `fox_hide`, `hunting_license`, plus `WEAPON_MUSKET`,
   `ammo-musket` and `WEAPON_KNIFE` if your inventory needs them (ready-made entries: [Items](#items)). Missing
   items are listed in the console.
4. Staff commands by ACE, e.g. `add_ace group.admin command.wildlife allow` (also `wildlifezones`,
   `wildlifepoint`, `huntinglicense`); the console command `wildlife_logtest` sends sample events to the log script. In German
   they are also `wildtiere`, `wildzonen`, `wildpunkt`, `jagdschein`, `wildtiere_logtest`; the English names always work and
   the ACE of the English name covers both. Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

Exports: `HasLicense(source | characterId, type)`, `IsProtected(speciesId)`.

## Items

`install/items/` holds the items of the hunt (meat, hides, antler, tusk) and the hunting license: `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet; `WEAPON_MUSKET`, `ammo-musket` and `WEAPON_KNIFE` come with ox_inventory (on QBCore the dealer sells `shotgun_ammo` instead of `ammo-musket`, see `instead` in
`Shop.equipment`; what your inventory does not know is not offered). Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.
