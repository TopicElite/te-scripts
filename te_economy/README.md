# te_economy

One price catalogue for every script: shops, jobs and rewards ask te_economy for a price instead of keeping their
own. Each script reports its start values once (`Seed`); you change a price or a whole category (a multiplier on all
its prices) in the game menu, the server console, the TE Admin Panel (module **economy**) or the database, and the game server picks the change up at once
(within 10 seconds for writes straight to the database), without a restart. It also
keeps money flow statistics (who paid how much for what, per hour and per character and day) from the bookings
te_bridge sees. No framework code of its own: it runs on ESX, QBCore and Qbox through te_bridge.

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_economy
# then the scripts that ask it for prices, e.g. te_mechanic, te_housing, te_creatorcode
```

Needs te_bridge 1.2.0 or newer and oxmysql. The tables are created at every start (`sql/te_economy.sql`, only
statements that can run again). Settings: copy the lines you change from `config.default.lua` into a `config.lua`
next to it.

The scripts that use te_economy run without it as well and then take their prices from their own config.

## Prices

| Table | |
|---|---|
| `te_economy_seed` | start values that scripts report with `Seed`: key, category, label, value, unit, min, max, resource. Used as long as the key is not in `te_economy_item` |
| `te_economy_item` | your prices; a row here wins over the seed of the same key (the seed is then marked `adopted`) |
| `te_economy_category` | one row per category with its `multiplier` (clamped to `min_multiplier` … `max_multiplier`) |
| `te_economy_state` | one row, `revision`: raise it after every change, te_economy reloads when it differs (checked every 10 seconds) |
| `te_economy_revision` | one row per revision: `applied_at` (UTC), `applied_by` (free text such as `game:<name>`, `console`, `panel:<user>`), `comment` (required), `rollback_of` |
| `te_economy_change` | what a revision changed: `kind` `price` (base value, `NULL` = no own price, the seed counts) or `multiplier`, `key`, `old_value`, `new_value` |

Effective price = base value × multiplier of the category, clamped to `min_value`/`max_value`, rounded by unit.
Seeds count with multiplier 1 until their category has a row.

The quickest way to change a price is the game menu: `/economy` (with `locale = "de"` also `/wirtschaft`) for
players with the ACE `command.economy`:

```
add_ace group.admin command.economy allow
```

It lists every key with its start value (seed) and your own price, filtered by category, resource and search text,
changes prices and category multipliers, puts a price back to its start value and rolls back to an earlier revision.
Every change needs a comment and becomes a new revision with your name and the time; putting a price back and rolling
back ask first. What you typed stays when a change is refused. A change applies at once and is
logged through te_bridge (`log`, team action `economy`). Values must lie within the seed's `min_value`/`max_value`,
multipliers within the category's range; a player may save at most every 1.5 seconds and 40 times in 10 minutes.

The server console does the same (see [Console](#console)):

```
economy set shop.general.water 7 cheaper water
economy reset shop.general.water
economy multiplier shop 1.2 summer prices
economy rollback 12 back before the summer prices
```

`set` takes a key that has a seed or a price of its own and a value within the seed's `min_value`/`max_value`;
`reset` drops your price so the seed counts again; `rollback <revision>` writes, for every value changed after that
revision, the value it had then. Each is a new revision (`applied_by = console`, the rest of the line as `comment`,
without one a short default) and applies at once.

Other tools (for example a web panel) may write the same tables. One write is one transaction in this order: lock
the row of `te_economy_state` (`SELECT … FOR UPDATE`), take its revision + 1, write the items or categories, insert
the revision into `te_economy_revision` (its primary key refuses a number another writer took first), one
`te_economy_change` row per value, then set `te_economy_state.revision` to the new number. te_economy picks the new
revision up at once when the tool sends te_bridge's config hint for `te_economy`/`catalog` (server event
`te_bridge:configChanged`), otherwise within 10 seconds.

With plain SQL (no history row), copy the seed into `te_economy_item`, set your value and raise the revision:

```sql
INSERT IGNORE INTO te_economy_category (`key`, label, multiplier, revision) VALUES ('shop', 'Shops', 1.000, 1);
INSERT INTO te_economy_item (`key`, category, label, base_value, unit, min_value, max_value, resource, revision)
    SELECT `key`, category, label, 7, unit, min_value, max_value, resource, 1
    FROM te_economy_seed WHERE `key` = 'shop.general.water'
    ON DUPLICATE KEY UPDATE base_value = VALUES(base_value);
UPDATE te_economy_state SET revision = revision + 1 WHERE id = 1;
```

Every item needs a row of its category in `te_economy_category`; each seed creates that row with multiplier 1 when it
is missing, so only items you write by hand can lack one. When the catalogue cannot be read completely (a
missing category, an unknown unit, an empty value), te_economy keeps the prices it had and prints the reason in
the server console. A whole category: change `multiplier` in its row of `te_economy_category`, then raise the
revision.

Units: `usd` (whole dollars), `usd_km`, `usd_h` (two decimals), `pct`, `ratio`, `count` (`pct`, `ratio` and `count`
ignore the multiplier). Keys: lower case, `category.name[.more]`, at most 128 characters.

## For script authors (server)

```lua
if GetResourceState('te_economy') == 'started' then
    exports.te_economy:Seed(GetCurrentResourceName(), {
        { key = 'shop.general.water', category = 'shop', label = 'Water', value = 5, unit = 'usd', min = 1 },
    })
end
local price = exports.te_economy:Price('shop.general.water')   -- nil when the key is unknown
```

| Export | Returns |
|---|---|
| `Price(key)` | effective value; waits up to 10 seconds for the first catalogue, `nil` (and one console line per key) when the key is unknown |
| `Value(key)` | base value without multiplier |
| `Multiplier(category)` | current multiplier of the category |
| `Prices(prefix)` | `{ [key] = price }` of all keys starting with prefix (also a client export) |
| `Revision()` | loaded catalogue revision |
| `Seed(resource, entries)` | number of accepted start values; a seed never overwrites a price in `te_economy_item` |
| `Reload(revision)` | reloads and checks that this revision is now active; `{ error = … }` otherwise |
| `BridgePrice(key)`, `BridgeSeed(entries, resource)` | the provider functions of te_bridge's area `prices` (below); call te_bridge's `getPrice`/`getItemPrice`/`seedPrices` instead |

## te_bridge area `prices`

While te_economy runs, te_bridge 1.2.0 or newer picks it for its area `prices` (setting `integrations.prices = "auto"`). Scripts
that ask that area instead of te_economy, such as te_banking (`priceSource = 'auto'`, its default) and te_sellshop
(`priceSource = true`), then seed and read their prices here. Their keys are mapped onto te_economy keys:

| Key of the area | te_economy key | Category |
|---|---|---|
| `te_banking:sharedAccount` | `te_banking.shared_account` | `te_banking` |
| `goldchain` (an item) | `items.goldchain` | `items` |
| `shop.general.water` | unchanged | `shop` |

`<resource>:<name>` gets the category `<resource>`, a plain item name the category `items`; camelCase turns into
snake_case. A key with other characters (`-`, a second `:`) has no catalogue price, the caller keeps its own. These
seeds use the unit `usd` (whole dollars) with minimum 0.

On every load te_economy sets `GlobalState.economyRev` to the revision, so a script can react to a change with a
state bag handler instead of asking again and again.

## Console

`economy [price <key> | prices <prefix> | multiplier <category> [<value> [comment]] | reload [revision] |
set <key> <value> [comment] | reset <key> [comment] | rollback <revision> [comment]]` in the server console; a player
with the ACE `command.economy` gets the game menu instead. With `locale = "de"` also `wirtschaft`, the English name
always works. Without arguments it prints the revision and the number of entries. Your own command names go into
`commands`.

## Money flow

`te_economy_flow_hourly` (per hour, resource, reason, account, direction) and `te_economy_char_daily` (per day,
character, account) hold money flow statistics. te_economy writes them once a minute from the bookings te_bridge
reports (area `banking`, setting `integrations.banking` of te_bridge):

- a banking script that te_bridge knows (for example te_banking) or `qb-core`: every add and remove of cash and bank,
- `events`: only what your banking script reports with `exports.te_bridge:reportTransaction(data)`,
- fallback: only money changes made through te_bridge's own money exports.

Accounts are `cash`, `bank`, `black`. Times are the server's local time. Rows older than `flowKeepDays` are
deleted; `flowEnabled = false` switches the statistics off.

## Settings

| Setting | Default | |
|---|---|---|
| `locale` | `"en"` | language of the game menu and the German command name: `en` or `de` |
| `commands` | `{}` | own command names ([command names](https://topicelite.github.io/te-admin-panel/bridge/#command-names)) |
| `flowEnabled` | `true` | money flow statistics on or off |
| `flowKeepDays` | `30` | days the statistics are kept, `0` = never delete |
