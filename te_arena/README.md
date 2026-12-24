# te_arena

Paintball for FiveM: open or private lobbies, two teams, rounds with a timer, hits until out, spectating,
a live scoreboard in the arena and a top list. Played in the map
[`te_paintball_arena`](../te_paintball_arena/README.md) under the Kortz Center.

## Requirements

- `te_bridge` 1.2.0 or newer (framework ESX, QBCore or Qbox; messages, interaction, HUD, needs, inventory lock, voice
  radio and anti-cheat through its areas)
- `oxmysql`
- `te_paintball_arena` (the map)

## Installation

1. Put `te_arena` and `te_paintball_arena` into your resources and start them after `te_bridge`:
   ```cfg
   ensure oxmysql
   ensure te_bridge
   ensure te_paintball_arena
   ensure te_arena
   ```
2. Settings: `config.default.lua` holds every setting with its default. Put only what you change into a
   `config.lua` next to it (it returns a table as well); updates then never overwrite your values.
   Language: `Locale = "de"` or `"en"` (texts in `locales/`).
   Worth a look: entrance, team radio, test mode.
3. Optional test mode with practice targets: `add_ace group.admin te_arena.test allow`.

In the lobby `/paintball` (German `/paintballmenue`) opens the lobby menu again. The English name always
works, whatever the language. Your own name goes into `Commands` of the config (`{ paintball = 'lobby' }`,
`false` turns it off); see Command names in the te_bridge documentation.

The tables `te_arena_stats` and `te_arena_matches` are created on the first start.

## Restarting

Restart te_arena and te_paintball_arena only while no player is in the arena, better while no player is connected,
otherwise with the next server restart. A client still uses the streamed models (weapon, props, map) while the resource
unloads them, and the game can crash.

## Notes

- Without a voice script with radio, a HUD script or an anti-cheat the matching feature simply does nothing.
- The names inside the streamed files (`te_pb_*`) are used in the setting `Assets`; keep both in step.
