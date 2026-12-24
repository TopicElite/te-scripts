-- Command economy (German name from locales) and the game menu. The server console gets read and write
-- subcommands; a player with the ACE command.economy gets the menu. Every menu callback checks the ACE again,
-- validates on the server (server/rules.lua, server/write.lua) and is rate limited; every write goes to the log of
-- te_bridge as a team action.

local ACE = 'command.economy'
local writes = EconomyRules.limiter({ gap = 1500, window = 600000, max = 40 })
local reads = EconomyRules.limiter({ gap = 1000, window = 60000, max = 30 })

local function Log(msg, ...)
    print(('[te_economy] ' .. msg):format(...))
end

-- Id of the menu as an admin tool of te_bridge (area admin): the hub and te_staff list it and open it.
local TOOL = 'economy'

-- The ACE always counts; TE.admin.allowed adds the staff right te_bridge may let count (te_staff running).
local function Allowed(src)
    if src == nil or src <= 0 then return false end
    -- a te_bridge without admin tools registers commands without restriction, so command.economy is open to all: refuse
    if not TE.admin then return false end
    return TE.admin.allowed(src, TOOL, ACE)
end

local function PlayerAuthor(src)
    return EconomyRules.author('game', GetPlayerName(src) or tostring(src))
end

local function Record(src, revision, comment, applied, rollbackOf)
    local data = { revision = revision, comment = comment, changes = applied, rollbackOf = rollbackOf }
    local team = { category = 'economy' }
    if not src or src == 0 then team.actor = { name = 'console' } end
    pcall(function()
        exports.te_bridge:log(rollbackOf and 'CatalogRollback' or 'CatalogChanged', 'info', src ~= 0 and src or nil,
            data, { category = 'economy', team = team })
    end)
end

local function Answer(revision, why, min, max)
    if not revision then return { ok = false, code = why, min = min, max = max } end
    return { ok = true, revision = revision, data = TeEconomy.MenuData() }
end

--- Rights and rate limit of a menu call; nil = allowed, else the answer.
local function Gate(src, limiter)
    if not Allowed(src) then return { ok = false, code = 'not_allowed' } end
    local ok = limiter.allow(src, GetGameTimer())
    if not ok then return { ok = false, code = 'too_fast' } end
    return nil
end

local function Write(src, changes, comment, base)
    local refused = Gate(src, writes)
    if refused then return refused end
    local revision, applied, min, max = TeEconomy.Apply(changes, PlayerAuthor(src), comment, { base = base })
    if revision then Record(src, revision, comment, applied) end
    return Answer(revision, applied, min, max)
end

TE.callback.register('menu', function(src)
    local refused = Gate(src, reads)
    if refused then return refused end
    return { ok = true, data = TeEconomy.MenuData() }
end)

TE.callback.register('menuRevision', function(src, revision)
    local refused = Gate(src, reads)
    if refused then return refused end
    return { ok = true, changes = TeEconomy.RevisionChanges(revision) }
end)

TE.callback.register('menuSetPrice', function(src, key, value, comment, base)
    if type(key) ~= 'string' then return { ok = false, code = 'key_invalid' } end
    return Write(src, { { kind = 'price', key = key, value = value } }, comment, base)
end)

TE.callback.register('menuResetPrice', function(src, key, comment, base)
    if type(key) ~= 'string' then return { ok = false, code = 'key_invalid' } end
    return Write(src, { { kind = 'price', key = key } }, comment, base)
end)

TE.callback.register('menuSetMultiplier', function(src, category, value, comment, base)
    if type(category) ~= 'string' then return { ok = false, code = 'key_invalid' } end
    return Write(src, { { kind = 'multiplier', key = category, value = value } }, comment, base)
end)

TE.callback.register('menuRollback', function(src, target, comment, base)
    local refused = Gate(src, writes)
    if refused then return refused end
    local revision, applied, min, max = TeEconomy.Rollback(target, PlayerAuthor(src), comment, base)
    if revision then Record(src, revision, comment, applied, tonumber(target)) end
    return Answer(revision, applied, min, max)
end)

AddEventHandler('playerDropped', function()
    writes.forget(source)
    reads.forget(source)
end)

local function ConsoleWrite(label, revision, applied, ...)
    if revision then
        Record(0, revision, select(1, ...), applied)
        Log('%s: revision %d', label, revision)
    else
        local min, max = select(2, ...)
        Log('%s: %s%s', label, tostring(applied),
            (min or max) and (' (%s … %s)'):format(tostring(min or '-'), tostring(max or '-')) or '')
    end
end

local function Console(args, rest)
    local state, seeds = TeEconomy.State()
    local action, arg = args[1], args[2]
    if action == 'price' and arg then
        Log('Price(%s) = %s, Value = %s', arg, tostring(TeEconomy.Price(arg)), tostring(TeEconomy.Value(arg)))
    elseif action == 'prices' then
        for key, value in pairs(TeEconomy.Prices(arg or '')) do Log('%s = %s', key, tostring(value)) end
    elseif action == 'multiplier' and arg and args[3] then
        local comment = rest:match('^%S+%s+%S+%s+%S+%s*(.*)$')
        if comment == '' then comment = 'console: multiplier ' .. arg end
        local revision, applied, min, max = TeEconomy.Apply({ { kind = 'multiplier', key = arg, value = args[3] } },
            'console', comment)
        ConsoleWrite('multiplier ' .. arg, revision, applied, comment, min, max)
    elseif action == 'multiplier' and arg then
        Log('Multiplier(%s) = %s', arg, tostring(TeEconomy.Multiplier(arg)))
    elseif action == 'set' and arg and args[3] then
        local comment = rest:match('^%S+%s+%S+%s+%S+%s*(.*)$')
        if comment == '' then comment = 'console: set ' .. arg end
        local revision, applied, min, max = TeEconomy.Apply({ { kind = 'price', key = arg, value = args[3] } },
            'console', comment)
        ConsoleWrite('set ' .. arg, revision, applied, comment, min, max)
    elseif action == 'reset' and arg then
        local comment = rest:match('^%S+%s+%S+%s*(.*)$')
        if comment == '' then comment = 'console: reset ' .. arg end
        local revision, applied = TeEconomy.Apply({ { kind = 'price', key = arg } }, 'console', comment)
        ConsoleWrite('reset ' .. arg, revision, applied, comment)
    elseif action == 'rollback' and arg then
        local comment = rest:match('^%S+%s+%S+%s*(.*)$')
        if comment == '' then comment = 'console: rollback to ' .. arg end
        local revision, applied = TeEconomy.Rollback(arg, 'console', comment)
        ConsoleWrite('rollback ' .. arg, revision, applied, comment)
    elseif action == 'reload' then
        local result = TeEconomy.Reload(tonumber(arg) or MySQL.scalar.await('SELECT revision FROM te_economy_state WHERE id = 1'))
        Log('Reload: %s', type(result) == 'table' and result.error or tostring(result))
    else
        Log('revision %s, %d entries, %d seeds, %d categories', tostring(state.revision), TeEconomy.Count(state.items),
            TeEconomy.Count(seeds), TeEconomy.Count(state.categories))
    end
end

TE.command('economy', { restricted = true }, function(source, args, _, rest)
    if source == 0 then return Console(args, rest or '') end
    if Allowed(source) then TriggerClientEvent('te_economy:openMenu', source) end
end)

if TE.admin then
    TE.admin.register({
        id = TOOL,
        label = { en = 'Price catalogue', de = 'Preiskatalog' },
        description = { en = 'Prices, multipliers and revisions', de = 'Preise, Multiplikatoren und Revisionen' },
        icon = 'cash',
        ace = ACE,
        staffRight = type(Config.staffRight) == 'string' and Config.staffRight ~= '' and Config.staffRight or nil,
        open = { event = 'te_economy:openMenu' },
        page = 'web/index.html',
    })
end
