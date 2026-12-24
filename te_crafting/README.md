# te_crafting

Workbenches where players make items from ingredients. Recipes are grouped in categories, each workbench offers
some categories (and single recipes) and can be limited to jobs. Every order takes time and runs in a personal
queue; finished orders are collected at the workbench. Orders are stored in the database, so they survive a
reconnect and a server restart.

Framework, inventory, target, messages, HUD and log only go through [te_bridge](https://topicelite.github.io/te-admin-panel/bridge/),
so te_crafting runs on ESX, QBCore and Qbox with any inventory te_bridge supports.

## Requirements

- `te_bridge` 1.2.0 or newer, `oxmysql`
- te_bridge areas used: `framework` (job, character), `multijob` (optional), `inventory`, `target`, `notify`,
  `hud` (optional timer), `log`

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_crafting

add_ace group.admin command.crafting_orders allow
add_ace group.admin command.crafting_cancel allow
```

The table `te_crafting_orders` is created at the first start (`sql/te_crafting.sql`).

## Settings

Copy the keys you change from `config/config.default.lua` into `config/config.lua` next to it (same layout).

| Key | Meaning |
|---|---|
| `locale` | `en` or `de` (texts in `locales/`) |
| `range.open`, `range.work` | metres to open a workbench / to keep an order's clock running |
| `objectDistance` | distance at which visible workbench objects are placed |
| `blip`, `targetIcon` | look of map markers and the target option |
| `refundOnFail` | ingredients of failed runs come back on collecting (a recipe can override it) |
| `collect` | `'here'`: finished orders are picked up only at the workbench they started at; `'anywhere'`: at any workbench the player may open (a workbench can override it) |
| `hud` | show the running order on the HUD (te_bridge area `hud`) |
| `jobTypes` | which framework job types count as state service or criminal group, plus single jobs by name |
| `example` | load `config/catalog.example.lua` while the catalog is empty (testing only): a food stand on Legion Square and a tool bench in Murrieta Heights, no map add-on needed |
| `catalog` | limits, categories, recipes, workbenches (below) |

### Catalog

```lua
catalog = {
    limits = { active = 5, total = 10 },   -- per character: running + waiting / including finished
    categories = {
        kitchen = { label = 'Kitchen', image = 'burger', jobs = { 'chef' } },
    },
    recipes = {
        burger = {
            category = 'kitchen', item = 'burger', count = 1, min = 1, max = 10, duration = 20, chance = 100,
            image = 'burger',                     -- optional: item name or https address
            ingredients = { { item = 'bread', count = 1 }, { item = 'meat', count = 1 }, { item = 'spatula', count = 0 } },
            variants = { { id = 'single' }, { id = 'double', label = 'Double burger', item = 'burger_double', duration = 35 } },
        },
    },
    workbenches = {
        diner_kitchen = {
            label = 'Diner kitchen', coords = { x = 0.0, y = 0.0, z = 0.0 }, heading = 90.0,
            model = 'prop_tool_bench02',          -- optional visible object, else an invisible target point
            categories = { 'kitchen' },
            onlyRecipes = nil,                    -- optional { 'burger' }: only these recipes of the categories
            extraRecipes = { },                   -- recipes outside the categories, offered as well
            jobs = { chef = 1 },                  -- job = minimum grade; main job, a multijob or the gang
            blockedJobs = { 'police' }, noCrime = false, noState = false,
            tool = nil, time = 'range', collect = nil, blip = true,
            marker = true,                        -- optional ground marker, or { type, colour, size, distance }
        },
    },
}
```

- An ingredient with `count = 0` is a tool: needed, not used up. `tool` on a workbench works the same.
- `chance` below 100 rolls every run when the order finishes; failed runs give nothing.
- `time = 'range'`: the clock runs only while the player is within `range.work` of the workbench where the order
  started (checked by the server); `'offline'`: also while the player is offline after logging out within range;
  `'always'`: it keeps running while the player is away or offline (`background = true` means the same).
- `onlyRecipes` narrows the categories down to single recipes; `extraRecipes` adds recipes from other categories.
  A list under the old name `recipes` is reported at start and not used, since its meaning was ambiguous.
- Pick-up: with `collect = 'here'` a player goes back to the workbench of the order; `'anywhere'` lets them pick it up
  at any workbench they may open.
- A recipe's picture is its own `image`, else its category's, else the result's. An item without a picture, or with one
  that does not load, shows a box icon.
- When the catalog loads, the log (`CatalogNotice`) names every recipe with a chance
  below 100 % and every category limited to jobs.
- **Keep workbench ids stable**: open orders refer to them. Orders keep the values they were started with, so
  changing or deleting a recipe never changes an order that already runs.

With the TE Admin Panel the catalog also shows as JSON on *FiveM config → Live configuration*; a revision published
there replaces the one of this file, without a restart. Without one the file applies.

## Commands and exports

| Command (ACE `command.<name>`) | |
|---|---|
| `crafting_orders <server id or character id>` | list the open orders of a character |
| `crafting_cancel <order> [refund]` | cancel an order; `refund` (or `1`, `true`) gives the ingredients back (owner online) |

Both work in the server console and for players with the ACE of the English name. With `locale = 'de'` they are also
`herstellauftraege` and `herstellabbruch`; the English names always work. Your own names go into `commands` of the
config, keyed by the English name (`false` turns a command off); see Command names in the te_bridge documentation.

Server exports: `GetOrders(characterId)` → list of orders, `CancelOrder(orderId, refund, actorName)` → `true` or
`{ error = 'order' | 'offline' | 'failed' }`.

Client export: `Benches()` → a read-only copy of the workbenches in use, `{ { id, label, coords = { x, y, z }, heading,
model } }`.

## Log

Through te_bridge (area `log`): `CraftStarted`, `CraftFinished`, `CraftRunsFailed`, `CraftCollected`,
`CraftCancelled` (team action), `CraftSuspicious` (requests no honest client sends), `CatalogLoaded`,
`CatalogProblem`.
