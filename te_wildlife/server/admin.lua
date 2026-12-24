-- Staff tools for setting up the areas, no game content. Restricted by ACE: add_ace group.admin
-- command.wildlife allow (same for the other commands; the ACE of the English name covers the
-- name in the language as well). Output in English like the console.

-- name: the English name (the operator's own names: Config.Commands).
local function command(name, fn)
    TE.command(name, { restricted = true }, function(src) fn(src ~= 0 and src or nil) end)
end

command('wildlife', function(src)
    local lines = {}

    for _, zone in ipairs(Spawner.Status()) do
        lines[#lines + 1] = ('%s: %d/%d alive, %d killed%s'):format(
            zone.label, zone.alive, zone.wanted, zone.dead, zone.active and '' or ' (resting)')
    end

    local text = table.concat(lines, '\n')
    print(('[te_wildlife] status\n%s'):format(text))

    if src then Notify(src, text, 'info', 'Wildlife') end
end)

-- Zones command: borders in the game and on the map, plus every animal as a dot on the map. Clients only
-- see animals near them, so the server sends the positions of all animals every WATCH_MS to every staff
-- member who switched it on.
local WATCH_MS = 2000
local watchers = {}

local function animalPositions()
    local list = {}

    for entity, record in pairs(Animals.All()) do
        if DoesEntityExist(entity) then
            local coords = GetEntityCoords(entity)
            list[#list + 1] = {
                id = record.netId, s = record.species, alive = record.alive,
                x = coords.x, y = coords.y,
            }
        end
    end

    return list
end

command('wildlifezones', function(src)
    if not src then return end
    watchers[src] = not watchers[src] or nil

    TriggerClientEvent('te_wildlife:debug:zones', src, watchers[src] == true)
    if watchers[src] then TriggerClientEvent('te_wildlife:debug:animals', src, animalPositions()) end
end)

CreateThread(function()
    while true do
        Wait(WATCH_MS)

        if next(watchers) then
            local list = animalPositions()
            for src in pairs(watchers) do TriggerClientEvent('te_wildlife:debug:animals', src, list) end
        end
    end
end)

-- Trace of the predators a client sends while the zones command is on.
RegisterNetEvent('te_wildlife:debug:trace', function(text)
    local src = source
    if not watchers[src] or type(text) ~= 'string' then return end
    if not Security.RateLimit('trace', 30, 5000, src) then return end

    Log.Info('te_wildlife:trace', 'player %d: %s', src, text:sub(1, 240))
end)

AddEventHandler('playerDropped', function()
    watchers[source] = nil
end)

command('wildlifepoint', function(src)
    if src then TriggerClientEvent('te_wildlife:debug:point', src) end
end)

--- To the player who typed the command, or into the console.
local function reply(src, text, kind)
    if src == 0 then return print(('[te_wildlife] %s'):format(text)) end
    Notify(src, text, kind)
end

local running = {}

TE.command('huntinglicense', {
    restricted = true,
    help = TE.locale('command.huntinglicense.help'),
    params = {
        { name = 'id', help = TE.locale('command.param.id') },
        { name = 'remove', help = TE.locale('command.param.remove') },
    },
}, function(src, args)
    local target, action = tonumber(args[1]), args[2]
    if not target or (action and action ~= 'remove') then return reply(src, TE.locale('license_usage'), 'error') end
    -- a license script answers with a delay, a second call would not see the first one yet
    if running[target] then return reply(src, TE.locale('busy'), 'error') end

    running[target] = true
    local ok, result, why = pcall(action and Licenses.Withdraw or Licenses.Issue, target)
    running[target] = nil
    if not ok then
        Log.Error('te_wildlife:license', '%s', tostring(result))
        return reply(src, TE.locale('failed'), 'error')
    end

    local name = FW.GetName(target) or tostring(target)
    if not result then
        local key = 'license_error_' .. tostring(why)
        local text = TE.locale(key, Config.LicenseRule.item, Config.LicenseRule.name)
        return reply(src, text == key and TE.locale('failed') or text, 'error')
    end
    reply(src, TE.locale('license_' .. result, name), 'success')

    if result == 'issued' or result == 'revoked' then
        Notify(target, TE.locale('license_you_' .. result), result == 'issued' and 'success' or 'warn')
        Log.Event(result == 'issued' and 'LicenseIssued' or 'LicenseRevoked', 'info', src ~= 0 and src or nil,
            { target = target, name = name, license = Config.LicenseRule.name })
    end
end)

local LOG_SAMPLES = {
    AnimalHunted      = { 'info', { animal = 'Deer', species = 'deer', zone = 'Senora National Park', zoneId = 'senora', cause = 'Musket', causeKey = 'cause_musket' } },
    AnimalRuined      = { 'info', { animal = 'Deer', species = 'deer', zone = 'Senora National Park', zoneId = 'senora', cause = 'Pistol', causeKey = 'cause_weapon' } },
    AnimalDied        = { 'info', { animal = 'Deer', species = 'deer', zone = 'Senora National Park', zoneId = 'senora', cause = 'Musket', causeKey = 'cause_hunted' } },
    AnimalGutted      = { 'info', { animal = 'Deer', species = 'deer', zone = 'Senora National Park', zoneId = 'senora', loot = '4x Deer meat', items = { { item = 'deer_meat', amount = 4 } } } },
    Roadkill          = { 'info', { animal = 'Coyote', species = 'coyote', zone = 'Braddock Pass', zoneId = 'braddock' } },
    Poaching          = { 'warn', { animal = 'Mountain lion', species = 'mtlion', zone = 'Paleto Forest', zoneId = 'paleto_forest', reason = 'Protected species' } },
    CarcassRemoved    = { 'info', { animal = 'Boar', species = 'boar', zone = 'Paleto Forest', zoneId = 'paleto_forest', condition = 'Rotten' } },
    ProtectionChanged = { 'info', { animal = 'Mountain lion', species = 'mtlion', protected = true } },
    GameSold          = { 'info', { items = '4x Deer meat', total = 1600 } },
    FenceSold         = { 'info', { items = '1x Mountain lion hide', total = 3750 } },
    EquipmentBought   = { 'info', { items = '1x Musket, 20x Musket ammo', total = 2500, account = 'bank' } },
    LicenseIssued     = { 'info', { target = 1, name = 'Test', license = 'hunting' } },
    LicenseRevoked    = { 'info', { target = 1, name = 'Test', license = 'hunting' } },
}

TE.command('wildlife_logtest', { restricted = true }, function(src, args)
    if src ~= 0 then return end

    local which = args[1] or 'all'
    local actor = tonumber(args[2]) or args[2]
    local names = {}

    if which == 'all' then
        for name in pairs(LOG_SAMPLES) do names[#names + 1] = name end
        table.sort(names)
    elseif LOG_SAMPLES[which] then
        names[1] = which
    else
        print(('[te_wildlife] unknown event %s, known: all, %s'):format(which, 'AnimalHunted AnimalRuined AnimalDied AnimalGutted Roadkill Poaching CarcassRemoved ProtectionChanged GameSold FenceSold EquipmentBought LicenseIssued LicenseRevoked'))
        return
    end

    for _, name in ipairs(names) do
        local sample = LOG_SAMPLES[name]
        local data = {}
        for key, value in pairs(sample[2]) do data[key] = value end
        data.test = true

        Log.Event(name, sample[1], actor, data)
    end

    print(('[te_wildlife] %d test log entries sent to the log script (te_bridge area log)'):format(#names))
end)
