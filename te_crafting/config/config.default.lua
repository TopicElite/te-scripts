-- Defaults of te_crafting. Do not change this file, every update replaces it: put only the keys you change into
-- config/config.lua next to it, same layout (return { ... }), merged by te_bridge (export loadConfig). Tables are
-- merged key by key; a list replaces the default list as a whole, and so do catalog.categories, catalog.recipes and
-- catalog.workbenches (maps you fill with your own ids). Plain data only: no functions, no vector3 - a point is
-- { x = , y = , z = }. Changes count after a restart of the resource.
--
-- The catalog (categories, recipes, workbenches, limits) is the part the TE Admin Panel can publish live later on;
-- the file stays the default for a server without the panel. Everything else is file only.
return {

    -- Language of the texts in the game and in the window: 'en' or 'de' (locales/<language>.json).
    locale = 'en',

    -- Command names, keyed by the English name: { crafting_orders = 'x' }, per language { crafting_orders = { de = 'x' } },
    -- false turns a command off. ACE stays on the English name: command.crafting_orders, command.crafting_cancel.
    commands = {},

    -- Distances in metres. open: how close a player has to stand to open a workbench and to start or collect an
    -- order (checked on the server). work: how far a player may walk away before an order of a workbench without
    -- `background` pauses.
    range = {
        open = 3.0,
        work = 15.0,
    },

    -- Visible workbench objects (workbenches with `model`) are placed when a player comes closer than this and
    -- removed again beyond it plus 20 m.
    objectDistance = 60.0,

    -- Map marker for workbenches with `blip = true` (or their own { sprite, colour, scale }).
    blip = { sprite = 566, colour = 5, scale = 0.7 },

    -- Icon of the target option (Font Awesome name, translated by te_bridge for scripts without icons).
    targetIcon = 'fa-solid fa-screwdriver-wrench',

    -- Ingredients of the failed runs of a recipe with a success chance below 100 come back when the order is
    -- collected (true) or are lost (false). A recipe can set refundOnFail itself.
    refundOnFail = false,

    -- Where finished orders are picked up, unless a workbench sets `collect` itself: 'here' = only at the workbench
    -- the order was started at; 'anywhere' = also at any other workbench the player may open.
    collect = 'here',

    -- Show the running order as a small display of the HUD script (te_bridge area hud).
    hud = true,

    -- Load config/catalog.example.lua as the catalog while the catalog below is empty (a quick test without
    -- writing your own). Never on a live server: its workbenches stand in public places.
    example = false,

    -- Job types for the bans of a workbench (noCrime, noState). The type of a job comes from the framework through
    -- te_bridge (getJobs, field `type`, e.g. QBCore `leo`); these lists say which of them count as state service or
    -- as a criminal group. jobTypes.jobs sets the type of single jobs by name and wins over the framework.
    -- A gang (QBCore/Qbox, through te_bridge getGang) counts like a job of the type crime; name it in jobTypes.jobs
    -- to give it another type.
    jobTypes = {
        state = { 'leo', 'ems', 'state', 'police', 'doj', 'fire' },
        crime = { 'crime', 'gang', 'mafia', 'cartel' },
        jobs = {},
    },

    -- Extra lines in the server console.
    debug = false,

    catalog = {
        -- Orders per character: active = running and waiting, total = also the finished ones not collected yet.
        limits = { active = 5, total = 10 },

        -- [id] = { label, image?, jobs? }
        --   image  an item name (its picture) or an https address
        --   jobs   who may use the recipes of the category: { 'chef' } or { chef = 2 } (job = minimum grade)
        categories = {},

        -- [id] = {
        --   label?      name in the window (default: the label of the item)
        --   category    id of a category
        --   item        the result
        --   count       pieces per run (default 1)
        --   min, max    runs a player may order at once (default 1 and 1)
        --   duration    seconds per run
        --   chance      success chance per run in percent (default 100)
        --   refundOnFail  see refundOnFail above (default: that setting)
        --   image       optional picture: an item name (its inventory picture) or an https address; the window
        --               takes this, then the category's image, then the picture of the result
        --   metadata    item metadata of the result, handed to the inventory through te_bridge; on QBCore the item
        --               has to be `unique = true`, else qb-inventory stacks it by name and drops the metadata
        --   ingredients = { { item = 'flour', count = 2 }, { item = 'knife', count = 0 } }
        --                 per run; count 0 = needed but not used up (a tool)
        --   variants    optional choices with the same ingredients:
        --               { { id = 'double', label = 'Double', item = 'burger_double', count = 1, duration = 20 } }
        --               every field a variant leaves out comes from the recipe
        -- }
        recipes = {},

        -- [id] = {
        --   label        name in the window
        --   coords       { x = , y = , z = }, heading (degrees, for a visible object)
        --   model        optional: object placed at the point (e.g. 'prop_tool_bench02'), else an invisible target point
        --   blip         true or { sprite, colour, scale }: marker on the map
        --   categories   { 'kitchen' }: the recipes of these categories
        --   onlyRecipes  optional { 'burger' }: offer only these recipes of the categories (a choice within them)
        --   extraRecipes optional { 'coffee' }: recipes outside the categories, offered as well
        --   jobs         optional { 'chef' } or { chef = 1 } (job = minimum grade); main job, a multijob or the gang
        --                (QBCore/Qbox) counts
        --   blockedJobs  optional { 'police' }: holders of these jobs (also as a multijob or gang) may not
        --   noCrime      true: nobody with a job of the type crime
        --   noState      true: nobody with a job of the type state
        --   tool         optional item the player must carry (not used up)
        --   time         when the clock of an order runs: 'range' (default) only while the player stands within
        --                range.work; 'offline' as well while the player is offline after logging out within range;
        --                'always' in the background, near or not, online or not (background = true means 'always')
        --   collect      'here' or 'anywhere', see collect above (default: that setting)
        --   marker       optional ground marker, only for finding the spot (use stays with target): true or
        --                { type = 25, colour = { 120, 160, 220, 140 }, size = 1.2, distance = 12.0 }
        -- }
        -- The id is the key of an order: renaming a workbench moves its open orders nowhere, so keep ids stable.
        workbenches = {},
    },
}
