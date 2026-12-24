# te_paintball_arena

Map for [`te_arena`](../te_arena/README.md): an indoor paintball arena under the Kortz Center with cover
(barrels, pallets, plywood walls, sandbags, a shack and a tower).

## Installation

```cfg
ensure te_paintball_arena
ensure te_arena
```

The streamed files (`te_paintball_arena*`, `te_pb_*`) reference each other by name and hash inside the binary
files; rename them only together.

## Restarting

Restart te_arena and te_paintball_arena only while no player is in the arena, better while no player is connected,
otherwise with the next server restart. A client still uses the streamed models (weapon, props, map) while the resource
unloads them, and the game can crash.
