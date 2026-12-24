-- Orders from the admin panel (table te_phone_actions) and the same three from the console without the panel:
-- new number, remove the screen code, reset settings. The phone keeps its device in memory, so neither writes
-- te_phone_devices from outside. Results are in English, for the panel and the console.
local function sourceOf(identifier)
    local xPlayer = TE.getPlayerByIdentifier(identifier)
    return xPlayer and xPlayer.source or nil
end

local function finish(id, state, result)
    MySQL.update.await('UPDATE te_phone_actions SET state = ?, result = ?, done_at = NOW() WHERE id = ?', { state, result and tostring(result):sub(1, 160) or nil, id })
end

local function retag(src, old, number)
    local slots = PhoneItem.slots(src)
    for _, item in pairs(type(slots) == 'table' and slots or {}) do
        local meta = item.metadata or {}
        if meta.number == old then
            meta.number = number
            PhoneItem.setMetadata(src, item.slot, meta)
        end
    end
end

local run = {}

function run.number(row, src, value)
    if src and Calls.Busy(src) then return 'retry', 'player is on a call' end
    local number = value ~= nil and value ~= '' and value or Devices.NewNumber()
    if not number then return 'failed', 'no free number found' end
    local old = row.number
    local ok = Devices.SetRowNumber(row, number, src)
    if not ok then return 'failed', 'number invalid or taken' end
    if src and old ~= number then
        retag(src, old, number)
        TriggerClientEvent('te_phone:client:numberChanged', src)
    end
    return 'done', ('%s -> %s'):format(old, number)
end

function run.pin(row, src)
    MySQL.update.await('UPDATE te_phone_devices SET pin = NULL WHERE id = ?', { row.id })
    row.pin = nil
    if src then TriggerClientEvent('te_phone:client:numberChanged', src) end
    return 'done', 'code removed'
end

function run.settings(row, src)
    row.settings = Devices.Sanitize()
    MySQL.update.await('UPDATE te_phone_devices SET settings = ? WHERE id = ?', { json.encode(row.settings), row.id })
    if src then TriggerClientEvent('te_phone:client:numberChanged', src) end
    return 'done', 'settings reset'
end

--- Runs one action for a character: state ('done', 'failed', 'retry') and the result text.
local function perform(action, owner, value)
    local fn = run[action]
    if not fn then return 'failed', 'unknown action' end
    local src = sourceOf(owner)
    local row = src and Devices.Of(src)
    if not row or row.owner ~= owner then row = Devices.Load(owner) end
    if not row then return 'failed', 'no phone for this character' end
    local ok, state, result = pcall(fn, row, src, value)
    if not ok then return 'failed', 'script error' end
    return state, result
end

local function handle(action)
    local state, result = perform(action.action, action.owner, action.value)
    if state == 'retry' then
        MySQL.update.await('UPDATE te_phone_actions SET result = ? WHERE id = ?', { result, action.id })
        return
    end
    finish(action.id, state, result)
end

CreateThread(function()
    DB.Wait()
    while true do
        local ok, rows = pcall(MySQL.query.await, "SELECT id, action, owner, value FROM te_phone_actions WHERE state = 'pending' ORDER BY id LIMIT 10")
        if ok and type(rows) == 'table' then
            for i = 1, #rows do handle(rows[i]) end
        end
        Wait(5000)
    end
end)

-- Console commands for servers without the panel. A bare number is a server id, anything else a character id.
local function ownerOf(arg)
    if type(arg) ~= 'string' or arg == '' then return nil end
    if arg:match('^%d+$') then
        local xPlayer = TE.getPlayer(tonumber(arg))
        return xPlayer and xPlayer.identifier or nil
    end
    return arg
end

local function console(name, action, usage)
    TE.command(name, { restricted = true }, function(src, args)
        if src ~= 0 then return end
        local owner = ownerOf(args[1])
        local value = args[2]
        if not owner or (action ~= 'number' and value) then
            return print(('[te_phone] usage: %s %s'):format(TE.commandName(name), usage))
        end
        if action == 'number' and value and not value:match('^%d+$') then
            return print('[te_phone] the number may only hold digits')
        end
        CreateThread(function()
            local state, result = perform(action, owner, value)
            if state == 'retry' then result = (result or '') .. ', try again later' end
            print(('[te_phone] %s %s: %s'):format(name, owner, tostring(result or state)))
        end)
    end)
end

console('te_phone_number', 'number', '<server id | character id> [new number]')
console('te_phone_pin', 'pin', '<server id | character id>')
console('te_phone_reset', 'settings', '<server id | character id>')
