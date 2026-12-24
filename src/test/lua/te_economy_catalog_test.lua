-- te_economy outside of FiveM: key mapping for te_bridge's area "prices", seeds of foreign keys (te_banking,
-- te_sellshop), prices over the bridge, writes as revisions (console and game menu), rollback, rights and rate
-- limit of the menu, and a load that must not fail on seeded categories.
-- The database is a small in-memory fake that understands the statements of te_economy's server files.
-- Start from the repository root: lua5.3 src/test/lua/te_economy_catalog_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")   -- calls between resources lose what FiveM loses
local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

-- ---- fake database ----
local db = { revision = 0, categories = {}, items = {}, seeds = {}, state = {}, revisions = {}, changes = {} }

local function has(sql, text) return sql:find(text, 1, true) ~= nil end

local function seedOpen()
    local out = {}
    for key, s in pairs(db.seeds) do
        if s.adopted == 0 and not db.items[key] then out[#out + 1] = s end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

local function list(map)
    local out = {}
    for _, row in pairs(map) do out[#out + 1] = row end
    table.sort(out, function(a, b) return (a.key or "") < (b.key or "") end)
    return out
end

local function ensureCategory(params)
    if not db.categories[params[1]] then
        db.categories[params[1]] = { key = params[1], label = params[2], multiplier = 1, min_multiplier = 0.1,
            max_multiplier = 5, revision = db.revision }
    end
end

local function opt(flag, value) if flag == 1 then return value end return nil end

local locks, order = 0, {}
-- one statement inside a transaction; false = the database refuses it
local function run(sql, p)
    order[#order + 1] = sql:match("^(%u+ %u* ?%u*)") .. (sql:match("te_economy_%w+") or "")
    if has(sql, "FOR UPDATE") then
        locks = locks + 1
    elseif has(sql, "INSERT IGNORE INTO te_economy_category") then
        ensureCategory(p)
    elseif has(sql, "INSERT INTO te_economy_revision") then
        if db.revisions[p[1]] then return false end
        db.revisions[p[1]] = { revision = p[1], author = p[2], comment = p[3], at = "2026-12-18T12:00:00Z",
            rollback_of = opt(p[4], p[5]) }
    elseif has(sql, "INSERT INTO te_economy_item") then
        db.items[p[1]] = { key = p[1], category = p[2], label = p[3], base_value = p[4], unit = p[5],
            min_value = opt(p[6], p[7]), max_value = opt(p[8], p[9]), resource = p[10], revision = p[11] }
    elseif has(sql, "UPDATE te_economy_category SET multiplier") then
        db.categories[p[3]].multiplier = p[1]
    elseif has(sql, "INSERT INTO te_economy_change") then
        db.changes[#db.changes + 1] = { id = #db.changes + 1, revision = p[1], kind = p[2], key = p[3],
            old_value = opt(p[4], p[5]), new_value = opt(p[6], p[7]) }
    elseif has(sql, "DELETE FROM te_economy_item") then
        db.items[p[1]] = nil
    elseif has(sql, "UPDATE te_economy_seed SET adopted = 0") then
        if db.seeds[p[1]] then db.seeds[p[1]].adopted = 0 end
    elseif has(sql, "UPDATE te_economy_state") then
        db.revision = p[1]
        db.state = { by = p[2], comment = p[3] }
    else
        error("unexpected statement " .. sql)
    end
    return true
end

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

MySQL = {
    query = setmetatable({
        await = function(sql, params)
            params = params or {}
            if has(sql, "LIMIT ? OFFSET ?") and params[2] > 0 then return {} end
            if has(sql, "FROM te_economy_change") then
                local out = {}
                for _, c in ipairs(db.changes) do
                    if has(sql, "revision > ?") and c.revision > params[1] then out[#out + 1] = c end
                    if has(sql, "revision = ?") and c.revision == params[1] then out[#out + 1] = c end
                end
                return out
            end
            if has(sql, "FROM te_economy_revision") then
                local out = list(db.revisions)
                table.sort(out, function(a, b) return a.revision > b.revision end)
                return out
            end
            if has(sql, "FROM te_economy_seed s") then return seedOpen() end
            if has(sql, "FROM te_economy_seed") then return list(db.seeds) end
            if has(sql, "FROM te_economy_category") then return list(db.categories) end
            if has(sql, "FROM te_economy_item") then return list(db.items) end
            error("unexpected query " .. sql)
        end,
    }, { __call = function(_, _, keys, cb)
        local wanted, out = {}, {}
        for _, k in ipairs(keys) do wanted[k] = true end
        for _, s in ipairs(seedOpen()) do if wanted[s.key] then out[#out + 1] = s end end
        cb(out)
    end }),
    scalar = { await = function(sql, params)
        if has(sql, "SELECT revision FROM te_economy_state") then return db.revision end
        if has(sql, "SELECT 1 FROM te_economy_item") then return db.items[params[1]] and 1 or nil end
        if has(sql, "SELECT 1 FROM te_economy_revision") then return db.revisions[params[1]] and 1 or nil end
        error("unexpected scalar " .. sql)
    end },
    single = { await = function(sql, params)
        if has(sql, "te_economy_category") then return db.categories[params[1]] end
        if has(sql, "te_economy_item") then return db.items[params[1]] end
        return db.seeds[params[1]]
    end },
    insert = function(sql, params, cb)
        if has(sql, "te_economy_category") then
            ensureCategory(params)
        else
            for i = 1, #params, 10 do
                local key = params[i]
                if not db.seeds[key] then
                    db.seeds[key] = { key = key, category = params[i + 1], label = params[i + 2],
                        base_value = params[i + 3], unit = params[i + 4], min_value = opt(params[i + 5], params[i + 6]),
                        max_value = opt(params[i + 7], params[i + 8]), resource = params[i + 9], adopted = 0 }
                end
            end
        end
        if cb then cb() end
    end,
    update = function() end,
    transaction = { await = function(queries)
        local saved = { items = copy(db.items), revisions = copy(db.revisions), changes = copy(db.changes),
            revision = db.revision, seeds = {}, categories = {} }
        for k, v in pairs(db.seeds) do saved.seeds[k] = copy(v) end
        for k, v in pairs(db.categories) do saved.categories[k] = copy(v) end
        for _, q in ipairs(queries) do
            if not run(q.query, q.values) then
                for k, v in pairs(saved) do db[k] = v end
                return false
            end
        end
        return true
    end },
}

-- ---- FiveM and te_bridge stubs ----
local printed = {}
print = function(text) printed[#printed + 1] = tostring(text) end -- luacheck: ignore 121
local function printedMatch(text)
    for _, line in ipairs(printed) do if line:find(text, 1, true) then return true end end
    return false
end
GlobalState = {}
local clock = 0
GetGameTimer = function() return clock end
Wait = function() coroutine.yield() end
local thread
CreateThread = function(fn) thread = coroutine.create(fn) end
local aces, opened, logged = {}, {}, {}
IsPlayerAceAllowed = function(src, ace) return ace == "command.economy" and aces[tonumber(src)] == true end
GetPlayerName = function(src) return "Admin" .. src end
TriggerClientEvent = function(name, target) opened[#opened + 1] = name .. "@" .. target end
local handlers = {}
AddEventHandler = function(name, fn) handlers[name] = fn end
GetCurrentResourceName = function() return "te_economy" end
local exported, callbacks, command, restricted = {}, {}, nil, nil
exports = fx.exports(setmetatable({ -- luacheck: ignore 111
    te_bridge = { log = function(_, event, level, actor, data, options)
        logged[#logged + 1] = { event = event, level = level, actor = actor, data = data, options = options }
    end },
}, { __call = function(_, name, fn) exported[name] = fx.cross(fn) end }))
TE = {
    command = function(name, def, fn) if name == "economy" then command, restricted = fn, def.restricted end end,
    callback = { register = function(name, fn) callbacks[name] = fn end },
    admin = {
        register = function() return "te_economy:economy" end,
        allowed = function(src, _, ace) return IsPlayerAceAllowed(tostring(src), ace) == true end,
    },
}
TeEconomy = { AwaitSchema = function() end }
Config = { locale = "en" }

dofile("te_economy/server/keys.lua")
dofile("te_economy/server/rules.lua")

-- ---- key mapping ----
local function mapped(key)
    local k, c = EconomyKeys.foreign(key)
    return tostring(k) .. "|" .. tostring(c)
end
check(mapped("te_banking:sharedAccount") == "te_banking.shared_account|te_banking",
    "keys: <resource>:<name> goes to category <resource>, camelCase to snake_case")
check(mapped("water") == "items.water|items" and mapped("WEAPON_PISTOL") == "items.weapon_pistol|items",
    "keys: a plain item name goes to category items, lower case")
check(mapped("shop.general.water") == "shop.general.water|shop", "keys: a te_economy key stays as it is")
check(EconomyKeys.foreign("bad-item") == nil and EconomyKeys.foreign("a:b:c") == nil and EconomyKeys.foreign("") == nil
    and EconomyKeys.foreign(("x"):rep(130)) == nil and EconomyKeys.foreign(5) == nil,
    "keys: other characters, two colons, empty, too long or no string have no mapping")
local seeds = EconomyKeys.foreignSeeds({ { key = "te_banking:card", price = 100, label = "Card" },
    { key = "bad-item", price = 1 }, { key = "water", price = -1 }, "junk", { key = "bread", price = 2 } })
check(#seeds == 2 and seeds[1].key == "te_banking.card" and seeds[1].category == "te_banking" and seeds[1].unit == "usd"
    and seeds[1].min == 0 and seeds[2].key == "items.bread" and seeds[2].label == "bread",
    "keys: seeds of te_bridge become te_economy seeds, entries without mapping or price left out")
check(table.concat(EconomyKeys.categories({ { category = "items" }, { category = "fee" }, { category = "items" },
    { category = "Bad" } }), ",") == "fee,items", "keys: distinct valid categories, sorted")

-- ---- catalogue ----
dofile("te_economy/server/catalog.lua")
dofile("te_economy/server/write.lua")
dofile("te_economy/server/admin.lua")
check(restricted == true, "console: economy is a restricted command")
local poll = thread
local function tick() assert(coroutine.resume(poll)) end
tick()
check(printedMatch("catalog loaded: revision 0, 0 entries, 0 seeds"), "catalog: empty catalogue loads")

-- te_banking and te_sellshop seed through te_bridge
check(exported.BridgeSeed({ { key = "te_banking:sharedAccount", price = 1500, label = "te_banking · sharedAccount" },
    { key = "te_banking:card", price = 100 } }, "te_banking") == 2, "bridge: te_banking seeds are accepted")
check(exported.BridgeSeed({ { key = "goldchain", price = 180, label = "Pawn · Gold chain" } }, "te_sellshop") == 1,
    "bridge: te_sellshop seeds are accepted")
check(db.seeds["te_banking.shared_account"] and db.seeds["items.goldchain"].resource == "te_sellshop",
    "bridge: the seeds land in te_economy_seed under their mapped key")
check(db.categories.te_banking and db.categories.items and db.categories.te_banking.multiplier == 1,
    "bridge: seeding creates the missing categories with multiplier 1")
check(exported.BridgePrice("te_banking:sharedAccount") == 1500 and exported.BridgePrice("goldchain") == 180,
    "bridge: getPrice answers with the seed")
printed = {}
check(exported.BridgePrice("te_banking:unknown") == nil and exported.BridgePrice("bad-item") == nil and #printed == 0,
    "bridge: an unknown key has no price and prints nothing")

exported.Seed("te_mechanic", { { key = "workshop.towing", category = "workshop", label = "Towing", value = 350, min = 100, max = 1000 } })
check(db.categories.workshop ~= nil, "seed: te_economy's own seeds create their category as well")

-- console: set, reset, multiplier, rollback
command(0, { "set", "te_banking.card", "150", "card", "fee" }, nil, "set te_banking.card 150 card fee")
check(db.revision == 1 and db.items["te_banking.card"].base_value == 150 and db.state.by == "console"
    and db.revisions[1].comment == "card fee" and db.revisions[1].author == "console",
    "console: set writes the item and a revision row with author and comment")
check(#db.changes == 1 and db.changes[1].old_value == nil and db.changes[1].new_value == 150 and db.changes[1].kind == "price",
    "console: set records old (none) and new value")
check(locks == 1 and order[1]:find("SELECT", 1, true) and order[#order]:find("te_economy_state", 1, true)
    and order[#order - 1]:find("te_economy_change", 1, true) and order[#order - 2]:find("te_economy_revision", 1, true),
    "write: lock the state row first, then values, revision, changes, state")
check(exported.Revision() == 1 and exported.BridgePrice("te_banking:card") == 150,
    "console: set is live at once, te_bridge gets the new price")
check(#logged == 1 and logged[1].event == "CatalogChanged" and logged[1].options.team.category == "economy"
    and logged[1].options.team.actor.name == "console", "console: every write is logged as a team action")

command(0, { "set", "te_banking.card", "175" }, nil, "set te_banking.card 175")
check(db.revision == 2 and db.revisions[2].comment == "console: set te_banking.card", "console: a missing comment gets a default")
command(0, { "multiplier", "te_banking", "2", "double", "fees" }, nil, "multiplier te_banking 2 double fees")
check(db.revision == 3 and db.categories.te_banking.multiplier == 2 and exported.BridgePrice("te_banking:card") == 350,
    "console: multiplier writes the category, it counts for foreign keys")

printed = {}
command(0, { "set", "te_banking.card", "-5" }, nil, "set te_banking.card -5")
check(db.revision == 3 and printedMatch("value_range"), "console: set refuses a value below the seed's minimum")
command(0, { "set", "workshop.towing", "5000" }, nil, "set workshop.towing 5000")
check(db.items["workshop.towing"] == nil and printedMatch("(100 … 1000)"), "console: set refuses a value above the seed's maximum")
command(0, { "set", "nothing.here", "5" }, nil, "set nothing.here 5")
check(db.items["nothing.here"] == nil and printedMatch("no_seed"), "console: set needs a seed or a price")
command(0, { "set", "te_banking.card", "abc" }, nil, "set te_banking.card abc")
check(printedMatch("value_invalid"), "console: set needs a number")
command(0, { "set", "te_banking.card", "175" }, nil, "set te_banking.card 175")
check(db.revision == 3 and printedMatch("nothing_changed"), "console: the same value is no new revision")
command(0, { "multiplier", "nowhere", "2" }, nil, "multiplier nowhere 2")
check(printedMatch("unknown_category"), "console: multiplier needs an existing category")
command(0, { "multiplier", "items", "9" }, nil, "multiplier items 9")
check(db.categories.items.multiplier == 1 and printedMatch("(0.1 … 5)"), "console: multiplier stays within its range")

command(0, { "reset", "te_banking.card" }, nil, "reset te_banking.card")
check(db.items["te_banking.card"] == nil and db.seeds["te_banking.card"].adopted == 0 and db.revision == 4
    and exported.BridgePrice("te_banking:card") == 200, "console: reset drops the price, the seed counts again")
printed = {}
command(0, { "reset", "te_banking.card" }, nil, "reset te_banking.card")
check(printedMatch("no_own_price") and db.revision == 4, "console: reset without an own price changes nothing")
command(5, { "set", "te_banking.card", "1" }, nil, "set te_banking.card 1")
check(db.items["te_banking.card"] == nil and #opened == 0, "console: a player without the ACE gets nothing")

command(0, { "rollback", "2", "undo", "multiplier" }, nil, "rollback 2 undo multiplier")
check(db.revision == 5 and db.categories.te_banking.multiplier == 1 and db.items["te_banking.card"].base_value == 175
    and db.revisions[5].rollback_of == 2 and db.revisions[5].comment == "undo multiplier",
    "rollback: restores every value changed after the revision, as a new revision")
command(0, { "rollback", "0" }, nil, "rollback 0")
check(db.revision == 6 and db.items["te_banking.card"] == nil and db.categories.te_banking.multiplier == 1,
    "rollback: to 0 removes every own price written since")
printed = {}
command(0, { "rollback", "6" }, nil, "rollback 6")
check(db.revision == 6 and printedMatch("revision_unknown"), "rollback: not to the current or a later revision")

-- conflict: another writer took the next revision number first
db.revisions[7] = { revision = 7, comment = "panel", author = "panel:x" }
printed = {}
local changesBefore = #db.changes
command(0, { "set", "te_banking.card", "120" }, nil, "set te_banking.card 120")
check(db.items["te_banking.card"] == nil and printedMatch("conflict") and #db.changes == changesBefore,
    "write: a revision taken by another writer refuses the whole write")
db.revisions[7] = nil

-- game menu
command(3, {}, nil, "")
check(#opened == 0, "menu: no ACE, no menu")
aces[3] = true
command(3, {}, nil, "")
check(opened[1] == "te_economy:openMenu@3", "menu: the ACE opens the menu")
local answer = callbacks.menu(3)
local entries = {}
for _, e in ipairs(answer.data.entries) do entries[e.key] = e end
check(answer.ok and entries["te_banking.card"] and entries["te_banking.card"].own == nil
    and entries["te_banking.card"].seed == 100 and entries["te_banking.card"].price == 100
    and #answer.data.categories >= 3 and answer.data.revisions[1].revision == 6,
    "menu: entries with start value and price, categories, revisions newest first")
check(callbacks.menu(4).code == "not_allowed", "menu: every callback checks the ACE")

clock = 10000
answer = callbacks.menuSetPrice(3, "te_banking.card", "130", "x")
check(not answer.ok and answer.code == "comment_missing", "menu: a comment is required")
clock = 12000
answer = callbacks.menuSetPrice(3, "te_banking.card", "130", "new card price")
check(answer.ok and answer.revision == 7 and db.revisions[7].author == "game:Admin3"
    and logged[#logged].actor == 3 and logged[#logged].data.comment == "new card price",
    "menu: set price writes a revision with the player as author and logs it")
answer = callbacks.menuSetPrice(3, "te_banking.card", "140", "again")
check(not answer.ok and answer.code == "too_fast", "menu: writes are rate limited")
clock = 20000
answer = callbacks.menuSetMultiplier(3, "items", "1.5", "items up")
check(answer.ok and db.categories.items.multiplier == 1.5 and exported.Price("items.goldchain") == 270,
    "menu: set multiplier applies at once")
clock = 30000
answer = callbacks.menuResetPrice(3, "te_banking.card", "back to start")
check(answer.ok and db.items["te_banking.card"] == nil, "menu: reset to the start value")
clock = 40000
answer = callbacks.menuRevision(3, 7)
check(answer.ok and #answer.changes == 1 and answer.changes[1].new == 130, "menu: changes of a revision")
answer = callbacks.menuRollback(3, 7, "back to 7")
check(answer.ok and db.items["te_banking.card"].base_value == 130 and db.categories.items.multiplier == 1
    and logged[#logged].event == "CatalogRollback", "menu: rollback to a revision")

-- load stays whole: taking over a seeded foreign key never meets a missing category
clock = 50000
callbacks.menuSetPrice(3, "items.goldchain", "200", "gold")
check(exported.Revision() == db.revision and exported.Price("items.goldchain") == 200,
    "catalog: a seeded foreign key taken over loads, its category exists")
db.items["x.y"] = { key = "x.y", category = "nowhere", label = "x", base_value = 1, unit = "usd", resource = "sql" }
db.revision = db.revision + 1
printed = {}
tick()
check(printedMatch("category nowhere of x.y is missing") and exported.Price("items.goldchain") == 200,
    "catalog: an item written by hand without category still keeps the previous state")

-- te_bridge's config hint reloads without waiting for the poll
db.items["x.y"] = nil
db.items["items.goldchain"].base_value = 210
db.revision = db.revision + 1
handlers["te_bridge:configChanged"]("te_jobs", "catalog")
check(thread == poll, "hint: another resource's hint is ignored")
handlers["te_bridge:configChanged"]("te_economy", "catalog")
assert(coroutine.resume(thread))
check(exported.Revision() == db.revision and exported.Price("items.goldchain") == 210,
    "hint: te_bridge:configChanged for catalog reloads at once")

print = io.write -- luacheck: ignore 121
if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
