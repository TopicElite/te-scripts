# TE scripts

FiveM resources for ESX, QBCore and Qbox: garages, workshop, heists, leisure, phone, tablet, economy, HUD, radio
and housing. Every resource talks to the framework, the inventory, target, menus and other scripts only through
**te_bridge**, so the same code runs on all three frameworks and with the scripts you already use.

te_bridge itself, the staff menu and the TE Admin Panel live in a separate repository:
[TopicElite/te-admin-panel](https://github.com/TopicElite/te-admin-panel). The documentation website covers
both: **<https://topicelite.github.io/te-admin-panel/>**.

## Resources

| Resource | What it is |
|---|---|
| [te_garage](te_garage/README.md) | Public, job and impound garages, keys with lock picking and hot-wiring, job fleets, garage halls |
| [te_mechanic](te_mechanic/README.md) | Workshops with lifts, dyno and paint booth, orders, spare parts, wear, tuning, towing, inspection |
| [te_carwax](te_carwax/README.md) | Car wax and paint sealant applied by a workshop job |
| [te_carsteal](te_carsteal/README.md) | Car theft to order at a broker |
| [te_transport](te_transport/README.md) | Cash transport for a security company, with a route planner |
| [te_arena](te_arena/README.md) | Paintball: lobbies, teams, rounds, spectating, scoreboard |
| [te_paintball_arena](te_paintball_arena/README.md) | Map for te_arena: an indoor paintball arena |
| [te_humanelabs](te_humanelabs/README.md) | A heist on the Humane Labs research lab |
| [te_wildlife](te_wildlife/README.md) | Wild animals, hunting, a game dealer and ranger tools |
| [te_phone](te_phone/README.md) | Smartphone: calls, messages, camera, gallery, app store |
| [te_apps](te_apps/README.md) | Apps for te_phone and te_tablet (social media, marketplace, mail, notes …) |
| [te_tablet](te_tablet/README.md) | Tablet: home screen, app store, online banking, workshop orders, games, the apps of te_apps |
| [te_economy](te_economy/README.md) | One price catalogue for every script, changed live in the game, the console or the panel, with money flow statistics |
| [te_coinshop](te_coinshop/README.md) | Vehicles for coins bought in a Tebex store, with test drives |
| [te_creatorcode](te_creatorcode/README.md) | Creator codes with rewards for the player and the creator |
| [te_banking](te_banking/README.md) | Bank: personal, shared and business accounts, invoices, standing orders, ATMs, garnishment |
| [te_sellshop](te_sellshop/README.md) | Merchants that buy items from players, with limits, opening hours and job rules |
| [te_crafting](te_crafting/README.md) | Workbenches with recipes and a personal crafting queue that survives restarts |
| [te_hud](te_hud/README.md) | HUD, messages, progress bars, dialogs, radial menu and skill games (te_bridge provider) |
| [te_radio](te_radio/README.md) | Radio with four channels, faction frequency ranges and a short-wave radio |
| [te_housing](te_housing/README.md) | Houses: real estate office, keys, stashes, furnishing, upkeep, burglaries |

Each README names what the resource needs, how to set it up and its settings.

## Installation

1. Install **te_bridge** first and start it before every resource of this repository: see
   [te_bridge → Install](https://topicelite.github.io/te-admin-panel/bridge/#install). The TE Admin Panel is
   optional for every resource; te_bridge is not (only the map te_paintball_arena runs without it). Each resource names the oldest te_bridge it works with as
   `te_bridge_min` in its `fxmanifest.lua`; with an older te_bridge it prints one line in the server console at start
   (see [Versions](https://topicelite.github.io/te-admin-panel/bridge-api/#versions)).
2. Download the resources you want, either the archive of a release (`<resource>-vX.Y.Z`, one release per
   resource) or a clone of this repository, and put each folder into your server's `resources`.
3. Start them after te_bridge in your `server.cfg`, for example:

   ```cfg
   ensure te_bridge
   ensure te_garage
   ensure te_mechanic
   ```

4. Where a resource has a `config.default.lua` (in its folder or in `config/`), put a `config.lua` next to it with
   only what you change; it is never overwritten by an update. The README of each resource names its settings.
5. Items: resources that need inventory items bring them in `install/items/` (ox_inventory, ESX, QBCore); add the
   ones your server does not have yet.

Which framework, inventory, target, menu, dispatch or voice script is used is decided by te_bridge, not by the
resources: see [Bridge interface](https://topicelite.github.io/te-admin-panel/bridge-api/).

## Help and contributing

- Bugs and ideas: [issues](https://github.com/TopicElite/te-scripts/issues) of this repository. Problems of
  te_bridge, the staff menu or the panel belong to
  [te-admin-panel](https://github.com/TopicElite/te-admin-panel/issues).
- Security problems: never in an issue, see [SECURITY](SECURITY.md).
- Pull requests are welcome: see [CONTRIBUTING](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md).

## License

[GNU Affero General Public License v3.0](LICENSE) or any later version (`AGPL-3.0-or-later`). Parts made by
others keep their own licenses: see [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES.md).
