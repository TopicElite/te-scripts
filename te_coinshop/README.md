# te_coinshop

Vehicles for coins: players buy coins in your Tebex store (or get voucher codes), redeem the transaction id in
the game and spend the coins in a showroom with test drives. Catalogue, prices, discounts, stock, coin
packages and live settings are edited in the TE Admin Panel (module **coinshop**); without the panel the
catalogue and the packages come from the config and everything else from the admin commands below. Works with
ESX, QBCore and Qbox through te_bridge.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_coinshop

set sv_tebexSecret "your-tebex-secret-key"   # set, never setr
add_ace group.admin te_coinshop.admin allow
```

Needs te_bridge 1.2.0 or newer. Tables are created at the first start (`te_coinshop_*`). Settings: copy lines from `config.default.lua` into a
`config.lua` next to it. A logo goes into `web/assets/`, a line `'web/assets/<file>'` into `files` in `fxmanifest.lua` and its
file name into `brand.logo` (or `brand.logo` is a full URL).

A bought vehicle is parked in `garage` of the settings (a name as your garage script stores it). Left empty, te_bridge
picks a public garage of the running garage script (te_garage, qb-garages, qbx_garages, esx_garage 2: a central one, else
the first) and the shop names it before and after the purchase. The name goes into the column that script reads
(`garage_id`, `garage` or `parking`). A garage script te_bridge cannot ask needs a name in `garage`; without one the
column stays empty, the shop names no garage and the console says so once.

Bought vehicles are painted in `vehiclePaint` (GTA paint numbers, default metallic white); the test drive shows the same
paint. Pictures of the catalogue best show it too.

## In the game
- `/coinshop` (German `/muenzshop`) opens the shop (closed shop: only for `te_coinshop.admin`).
- Wallet: redeem a Tebex transaction id (prefix `tebex.prefix`, default `tbx-`) or a voucher code, history. A Tebex id is credited once,
  a voucher once per player (Rockstar license), whichever character is loaded.
- Test drive in an own routing bucket for `testDrive.seconds`, back to the start afterwards.

## Admin commands (ACE `te_coinshop.admin` or console)
`/coinshop_give`, `/coinshop_remove`, `/coinshop_set <server id | character id> <coins>`,
`/coinshop_coins <…>`, `/coinshop_code <coins> [uses] [code]`, `coinshop_reload`;
console only `coinshop_release <tebex id> <reason>` lets a Tebex id be redeemed once more.

With `locale = "de"` every command also has a German name: `coinshop_geben`, `coinshop_abziehen`,
`coinshop_setzen`, `coinshop_guthaben`, `coinshop_gutschein`, `coinshop_neuladen`, `coinshop_freigeben`
(`givecoins`/`removecoins` stay). The English names always work. Your own names go into `commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

## Exports (server)
`GetCoins(characterId)`, `AddCoins(characterId, amount, reason, ref)`, `RemoveCoins(…)`, `Reload()`;
client `Open()`.

## Catalogue without the panel
Put the showroom into `catalog` of your `config.lua` (categories with their vehicles: `model`, `label`, `price`,
optional `discount`, `stock`, `storage`, `image`, `testdrive`, `enabled`; example in `config.default.lua`). It is
written into `te_coinshop_categories` and `te_coinshop_items` at a start **only while both tables are empty**.
Once they hold rows, from the config, the panel or SQL, the tables win and the file is not read again, so the
panel never loses a change. To take a changed list from the file, empty the tables and restart:

```sql
DELETE FROM te_coinshop_items; DELETE FROM te_coinshop_categories;
```

Prices, discounts or stock of single vehicles can also be changed by SQL in `te_coinshop_items`; the shop picks
the change up within `catalogRefresh` seconds.

## Tebex
Create packages in Tebex and enter their ids with the coin amount in the panel, or without it in `packages` of
the config (`{ id = <Tebex package id>, label = "1000 coins", coins = 1000 }`). Like the catalogue, the list goes
into `te_coinshop_packages` only while that table is empty (`DELETE FROM te_coinshop_packages;` and a restart
take a changed list); single rows can be added by SQL:
`INSERT INTO te_coinshop_packages (id, label, coins) VALUES (6123456, '1000 coins', 1000);`. A
redeemed transaction must be `Complete`; each id is credited once. With the meta value `tebex_since`
(`te_coinshop_meta`, ISO date) purchases before that date are refused.
