# te_sellshop

Merchants that buy items from players: a ped stands at a fixed place, the player addresses it through the target
script, picks what to sell in a window and gets paid in cash, dirty money or to the bank. Each merchant buys its own
list at its own prices, optionally only from certain jobs, only at certain in-game hours and only up to a limit per
player. Works with ESX, QBCore and Qbox through te_bridge (inventory, money, target, progress bar, messages, log).

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_sellshop
```

Needs te_bridge 1.2.0 or newer. Tables are created at the first start (`te_sellshop_counters`, `te_sellshop_sales`,
`te_sellshop_pending`; reference in `sql/te_sellshop.sql`). Settings: copy the lines you change from
`config/config.default.lua` into `config/config.lua` next to it. Texts come in English and German (`locale`).

## Merchants

Each entry of `merchants` in the config:

| Field | |
|---|---|
| `id` | fixed key (letters, digits, `_`, `-`); limits and statistics are stored under it, so do not rename it |
| `label` | name in the window and on the target entry |
| `coords` | `{ x, y, z, h }` of the ped, `z` on the ground |
| `ped` | `{ model, scenario }` or `{ model, anim = { dict, clip } }` |
| `blip` | `{ sprite, colour, scale, label }` or `false` |
| `account` | `cash`, `black` or `bank`; QBCore and Qbox have no `black`: change it for the example merchant `fence` |
| `jobs` | optional `{ allow = { police = 2 }, deny = { "police" } }`: allowed jobs with their lowest grade, refused jobs; under QBCore/Qbox gang names count the same way |
| `hours` | optional `{ from = 8, to = 20 }` in game hours; `from` above `to` spans midnight |
| `limit` | optional pieces per player at this merchant: `{ amount = 100, period = "hour" \| "day" \| "week" }` |
| `items` | `{ item, price, limit, label }` per item: price per piece, an own limit for this item, an own name |

An invalid merchant is skipped with a line in the server console. A price of 0 means the item is only bought while
a price source (below) names a price.

The example merchants buy items such as `gold_ring`, `goldchain`, `rolex` or `copper`. A merchant only buys what the
inventory of the server knows; items it does not know are left out, and a merchant with none left says that nothing is
being bought at the moment. Replace the examples with items of your own server.

## How a sale works

1. The window shows every item the merchant buys with a price, how many the player has and how many a limit still
   allows. Items the player does not carry stay visible but greyed out.
2. On **Sell** the server checks everything (merchant, distance, job, hours, items, prices, possession, limits) and
   only then starts the progress bar of te_bridge with an animation. The window steps aside meanwhile.
3. After the bar the server checks again and books: it takes the pieces, pays the total and counts the limits. If an
   item cannot be taken, everything taken goes back and nothing is paid. If the payment fails, the items go back;
   whatever cannot go back is stored in `te_sellshop_pending` and paid at the next login.

The client sends only the merchant and the wanted amounts; prices, the list and possession come from the server.
A price change between opening and selling cancels the sale with a notice (`abortOnPriceChange`).

## Settings

| Setting | Default | |
|---|---|---|
| `interactDistance` | `2.0` | target distance |
| `serverDistance` | `5.0` | distance the server accepts for opening and selling |
| `spawnDistance` | `60.0` | peds exist only this close to a player |
| `pedGround`, `pedHeightOffset` | `true`, `0.0` | peds stand on the ground below their position (foot or player-height coordinates both fit); offset in metres |
| `sellDuration` | `2500` | milliseconds of the progress bar; the server refuses to book earlier; `0` = no bar, no shortest duration |
| `cooldown` | `1500` | milliseconds after a finished sale before the next one |
| `sellAnim` | give/take | animation during the bar, `false` = none |
| `maxLines`, `maxPerLine` | `50`, `1000` | bounds of one sale |
| `abortOnPriceChange` | `true` | cancel when a price changed since the window opened |
| `metadata` | `{ mode = "any" }` | `any`: every slot at full price, `plain`: only slots without metadata (keys in `ignore` do not count; the window says when a player owns the item only with metadata), `durability`: price × durability / 100 |
| `imageSource`, `imageUrl` | `inventory` | pictures from the inventory resource, or `url` with `%s` for the item |
| `priceSource` | `true` | ask the price area of te_bridge first; at start the file prices go to the catalogue as starting values for missing items |
| `dynamic` | off | every piece sold lowers the price (`dropPerUnit`, at least `floor`), recovering with `halfLife` minutes |
| `logCategory` | `sellshop` | log category; the Discord webhook is the ConVar `te_bridge_log_webhook_sellshop` of te_bridge |

### Opening hours

The game clock lives on the clients. With a weather script that te_bridge knows (area `weather`), the server reads
the in-game minute from there; without one it uses the minute the player's client reports. Opening hours only decide
whether a merchant deals, never an amount of money.

### Prices from a catalogue

With `priceSource = true` te_sellshop asks te_bridge's area `prices` (`exports.te_bridge:getItemPrice(item,
context)`) first. te_economy is a built-in provider of that area (keys `items.<item>`, picked under `auto` while it
runs); another catalogue script plugs in there with `export:<resource>:<function>`. Its price wins over the
config; without an answer the config price applies. The config prices reach the catalogue as starting values, also when
te_economy starts after te_sellshop.

### Managed in the panel

The merchant list is read in one place (`server/source.lua`). A list published through te_bridge's config channel
(resource `te_sellshop`, block `merchants`) replaces the file at run time: peds, blips and targets are rebuilt, open
windows close. A published list with an invalid merchant is refused as a whole and the last valid one stays. The
panel has no page of its own for it: the block shows as JSON on *FiveM config → Live configuration*. Without a published
revision the file applies.

## Log

Through the log area of te_bridge, category `sellshop`:

- `Sale` (info): player, merchant id and name, account, total, pieces and the items with amount and subtotal.
- `Suspicious` (warn): requests that cannot come from the window (unknown item, invalid amounts, too far away,
  progress bar skipped).
- `SaleFailed` (warn), `PayoutLost` (error): a sale that was undone, a debt that could not be stored.

`sellshoplogtest` (server console only) sends two test entries, a `Sale` and a `Suspicious`, to check the log targets.

## Export

```lua
exports.te_sellshop:GetMerchants() -- { { id, label, coords, ped, blip } } of the merchants in use
-- client side: a read-only copy of the same list
exports.te_sellshop:Merchants()    -- { { id, label, coords = { x, y, z, h } } }
```
