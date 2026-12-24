# Third-party notices

The TE scripts are licensed under the AGPL-3.0 (see `LICENSE`). They ship the following parts made by others, each
under its own license. The full license text of every part lies next to its files as well; this list is the
overview. te_bridge and the parts it ships are listed in the
[TE Admin Panel repository](https://github.com/TopicElite/te-admin-panel/blob/main/THIRD_PARTY_NOTICES.md).

## Fonts in the game resources

All under the [SIL Open Font License 1.1](https://openfontlicense.org). The license text with the copyright line of
the family lies in the same folder as the font files (`OFL-<family>.txt`).

| Family | Copyright | Where |
|---|---|---|
| Fira Sans, Fira Sans Condensed | © The Mozilla Foundation and Telefonica S.A. | `te_apps/web/kit/`, `te_arena`, `te_carsteal`, `te_coinshop`, `te_garage`, `te_housing/html/`, `te_humanelabs`, `te_hud`, `te_mechanic`, `te_phone/web/te-ui/fonts/`, `te_radio`, `te_transport`, `te_wildlife`, and every shared UI copy `te-ui/fonts/` |
| Fira Mono | © The Mozilla Foundation and Telefonica S.A. | the same resources except `te_apps` |
| [DM Sans](https://github.com/googlefonts/dm-fonts), [DM Mono](https://github.com/googlefonts/dm-mono) (latin subset) | © The DM Sans Project Authors, © The DM Mono Project Authors | every shared UI copy `te-ui/fonts/` (copied from `te_bridge/ui/fonts/` into each resource that uses the shared UI; in Vite resources under `web/public/` and the built `html/`) |
| Barlow | © The Barlow Project Authors | `te_hud` |
| Chakra Petch | © The Chakra Petch Project Authors | `te_hud` |
| Exo 2 | © The Exo 2 Project Authors | `te_hud` |
| Inter | © The Inter Project Authors | `te_hud` |
| Orbitron | © The Orbitron Project Authors, Reserved Font Name "Orbitron" | `te_hud` |
| Oswald | © The Oswald Project Authors | `te_hud` |
| Rajdhani | © Indian Type Foundry | `te_hud` |

One family is under the Apache License 2.0 instead:

| Family | Copyright | Where | License text |
|---|---|---|---|
| Homemade Apple | © 2010 Font Diner, Inc. | `te_housing/html/src/assets/fonts/`, `te_housing/html/dist/fonts/` | `LICENSE-HomemadeApple.txt` next to the font |

In resources with a build step (`te_garage`, `te_housing`, `te_hud`, `te_mechanic`) the fonts and their license texts lie both in
the sources (`web/`) and in the built interface (`html/assets/`).

## JavaScript libraries in the game resources

| Part | Version | License | Where | License text |
|---|---|---|---|---|
| [React](https://react.dev), React DOM, Scheduler | 18.3 | MIT, © Meta Platforms, Inc. and affiliates | bundled into the built interfaces `te_garage/html/assets/`, `te_hud/html/assets/`, `te_mechanic/html/assets/` | `LICENSE-react.txt` in `html/` of each resource |
| [Vue](https://v2.vuejs.org) 2 | 2.7.16 | MIT, © Evan You | bundled into `te_housing/html/dist/js/chunk-vendors.*.js` | `te_housing/html/{public,dist}/LICENSE-vue.txt` |
| [three.js](https://threejs.org) and its example `TransformControls` | r147 | MIT, © 2010-2022 Three.js Authors | `te_housing/html/{public,dist}/vendor/three.min.js`, `TransformControls.js` | `LICENSE-three.txt` next to the files |

The build tools (Vite and its React plugin, MIT; for `te_housing` the Vue CLI) are only needed to rebuild an interface and are
not shipped; they are listed in `web/package.json` and `web/package-lock.json` of each resource (`te_housing/html/` for te_housing).

## Game imagery

Many of the workshop props in `te_mechanic/stream/ina_*` contain textures, and some may contain model parts, that come
from Grand Theft Auto V (© Rockstar Games / Take-Two Interactive), as is usual for FiveM props. They are covered neither
by the AGPL-3.0 of this project nor by the permission of the props' author, and only run with a licensed copy of the game.

No map pictures are shipped: te_phone and te_transport ask you to add one yourself; the map artwork belongs to Rockstar
Games.

## Game data in the game resources

| Part | Version | License | Files | License text |
|---|---|---|---|---|
| Chameleon paint data from [BJDevelopes/esx-chameleonpaint](https://github.com/BJDevelopes/esx-chameleonpaint) (the 16 chameleon paints and their colour ramps; that repository names `MrZedo/Cameleon-Color` as the source of the data) | commit `a5469ca` (2025-09-13), files unchanged | GPL-3.0 | `te_mechanic/data/carcols_gen9.meta`, `te_mechanic/data/carmodcols_gen9.meta`, `te_mechanic/data/carmodcols.ymt`, `te_mechanic/stream/vehicle_paint_ramps.ytd` | `te_mechanic/data/LICENSE-GPL-3.0.txt`, origin in `te_mechanic/data/NOTICE.md` |
| Weapon data of the musket from [CyCoSnag/snag_weapon_metas](https://github.com/CyCoSnag/snag_weapon_metas) (`metas/weapons/weaponmusket.meta`), changed: no damage to players and vehicles, no push on vehicles | taken in October 2026 | GPL-3.0; the original values are game data of Grand Theft Auto V (© Rockstar Games / Take-Two Interactive) | `te_wildlife/data/weapon_musket.meta` | `te_wildlife/data/LICENSE-GPL-3.0.txt` |

The GPL-3.0 may be combined with the AGPL-3.0 (section 13 of both); these files stay under the GPL-3.0. The paint
names are the ones Rockstar Games uses for these paints in Grand Theft Auto V.

## 3D models in the game resources

| Part | Author | License | Files | Notice |
|---|---|---|---|---|
| Workshop props and vehicle parts (lifts, tools, racks, car parts) | Inaarix ([forum.cfx.re/u/inaarix](https://forum.cfx.re/u/inaarix/summary)) | published as open source with the author's permission (December 2026); please keep this credit when you reuse them | `te_mechanic/stream/ina_*` (`.ydr`, `.ytyp`) | `te_mechanic/stream/NOTICE.md` |
