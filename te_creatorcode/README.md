# te_creatorcode

Creator codes: a new player redeems a streamer's code once, the player and the creator get the rewards of the
creator's tier. Codes, tiers and rewards are managed in the TE Admin Panel (Twitch → Creator codes, module
**creator-codes**) or, without the panel, with the console commands below and `seedRewards` of the config. Works
with ESX, QBCore and Qbox through te_bridge.

Written by **mrenvi** and **TopicElite**.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_economy    # optional: money per tier from the economy catalogue
ensure te_coinshop   # optional: coin rewards
ensure te_creatorcode
```

Needs te_bridge 1.2.0 or newer. Tables are created at the first start (`te_creatorcode_codes`, `te_creatorcode_redemptions`, `te_creatorcode_pending`,
`te_creatorcode_rewards`; reference in `sql/te_creatorcode.sql`). Settings: copy lines from
`config.default.lua` into a `config.lua` next to it.

## In the game
- `/creatorcode <Twitch name>` redeems (without a name an input dialog opens). Once per player (Rockstar license;
  `redeemPer = "character"` allows it with every character), never the own code, only below `maxPlaytimeHours` of play time and, with `requireImmigration`, after immigration.
- `/creatorstats` shows a creator how often their code was redeemed (matched by Discord).
- With `locale = "de"` the commands are also `/codeeinloesen` and `/creatorstatistik`; the English names
  always work. Your own names go into `commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

## Codes without the panel
Restricted commands: the server console, or a player with the ACE `command.<English name>`
(`add_ace group.admin command.creatorcode_add allow`).

| Command | Does |
|---|---|
| `creatorcode_add <code> <Twitch name> <Discord id> <tier>` | creates a code. The code is stored in lower case (a-z, 0-9, `_`, 2–50 characters); the Discord id (digits, `discord:` and `<@…>` are taken off) is the creator's account for the rewards and `/creatorstats`; tier 1–3. One code per Discord account |
| `creatorcode_remove <code>` | deletes a code. Its redemptions stay, so nobody can redeem a second code, and pending creator rewards are still paid |
| `creatorcode_list` | lists every code with Twitch name, tier, Discord id and how often it was redeemed |

With `locale = "de"` they are also `creatorcode_anlegen`, `creatorcode_loeschen` and `creatorcode_liste`. Codes made
here show up in the panel and the other way round. Rewards come from `seedRewards`, which fills
`te_creatorcode_rewards` once when the table is created; later changes without the panel by SQL in that table
(`tier`, `recipient` = `player` | `creator`, `kind` = `item` | `vehicle` | `coins`, `name`, `amount`).

## Rewards
- **Player:** right away: money, items, vehicle (parked in `garage`; empty = a public garage of the garage script), coins.
- **Creator:** right away when online (Discord match), otherwise in `te_creatorcode_pending` until the next login.
- **Money** per tier comes from te_economy (`event.creatorcode.tier<N>_player` / `_creator`, started from
  `tiers` in the config). Is te_economy running but a key missing, nothing is redeemed. Without te_economy the
  config amounts are paid.
- **Coins** go to te_coinshop; without it the creator's coins wait.

## Export
```lua
exports.te_creatorcode:GetCreatorStats('discord:123456789') -- or a bare Discord id or a server id
-- → redeem_count (number)
```
