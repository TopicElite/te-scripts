# te_radio

Radio for FiveM: a radio window with four channels received at the same time, secured frequency ranges per
faction, frequencies a faction locks for itself until the next restart, a short-wave radio for everybody of a
faction within a radius, saved frequencies, radio name and an animation while talking.

## Requirements

- [te_bridge](https://github.com/TopicElite/te-admin-panel/tree/main/te_bridge) with a voice script that has the radio device of the area `voice` (built in:
  yaca-voice, SaltyChat, pma-voice, mumble-voip; with pma-voice and mumble-voip only the selected channel is heard and
  there is no short-wave radio) and an inventory for the radio item.
- oxmysql (table `te_radio_profiles`, created at start).

## Setup

1. `ensure te_radio` after `te_bridge` and the voice script.
2. Copy the lines you want to change from `config.default.lua` into a new `config.lua` next to it: factions
   (`groups`), ranges, item, commands, language (`en` or `de`).
3. Create the radio item (`itemName`, default `radio`, see [Items](#items)). te_radio makes it usable itself on ESX,
   QBCore and Qbox, with ox_inventory as well as with the inventory of the framework; nothing to enter there. Stop
   another radio script that uses the same item (`qb-radio`, `qbx_radio`), or its window opens instead.
   `/radiomenu` opens the radio without the item in the hand.

## Items

`install/items/` holds the items of te_radio (`radio`): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

## Commands

Every command answers to its English name and, with `locale = 'de'`, also to the German one in brackets. The
English name always works. Your own names go into `commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

| Command | What |
|---|---|
| `/radio [channel] [frequency]` (de `/funk`) | join or leave a channel; without arguments a dialog |
| `/radiomenu` (de `/funkmenue`) | open the radio |
| `/radioui` (de `/funkui`) | arrange the windows |
| `/radiofocus` (de `/funkfokus`) | free the mouse when it stays caught |
| `/shortwave` (de `/kurzwelle`) | short-wave radio on/off |
| `/radioblock <frequency>` (de `/funksperre`), `/radiounblock <frequency>` (de `/funkfreigabe`), `/radiolist` (de `/funkliste`) | lock a frequency for your faction, lift the lock, list the locks |

Keys (players can change them in the game settings, the binding names are never translated): talk on short wave
(`+teRadioShortwave`, `shortwave.key`), next and previous channel (`teRadioNext`, `teRadioPrev`, `keys`).

Other scripts may set the player state bags `radioName` (name shown to listeners) and `radioDeadZone` (no
reception, e.g. in a tunnel). Server export `forceLeave(playerId)`, client export `leaveAllChannels()`.

Written by TopicElite. Licensed like the TE Admin Panel (AGPL-3.0).
