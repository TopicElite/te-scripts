-- Staff tools (console and players with the ACE permission command.<English name>, which covers the name in the
-- language as well). Output in English, like the console.

local S = Heist.State

local function status()
    local phase = Heist.Phase()
    local lines = { 'Phase: ' .. phase }

    if phase == 'cooldown' then lines[#lines + 1] = 'Locked until ' .. Heist.CooldownText() end
    if phase == 'contract' then
        lines[#lines + 1] = ('Access runs %d more min'):format(math.floor(math.max(0, S.contractUntil - os.time()) / 60))
    end
    if phase == 'breached' then
        lines[#lines + 1] = ('Way in: %s, alarm %d %%, stage %d, cameras %s'):format(
            S.method or '?', math.floor(S.alarm), S.stage, S.camerasUntil > os.time() and 'off' or 'on')
        local crates = {}
        for i, n in ipairs(S.crates) do crates[#crates + 1] = ('%s %d'):format(Config.Crates.list[i].goods, n) end
        lines[#lines + 1] = 'Crates: ' .. table.concat(crates, ', ')
    end

    local missing = Heist.MissingUnits()
    lines[#lines + 1] = missing and ('Missing units: ' .. missing) or 'Enough units on duty'

    return table.concat(lines, '\n')
end

-- name: the English name (the operator's own names: Config.Commands).
local function command(name, fn)
    TE.command(name, { restricted = true }, function(src) fn(src ~= 0 and src or nil) end)
end

command('humanelabs', function(src)
    local text = status()
    print(('[te_humanelabs] status\n%s'):format(text))
    if src then Notify(src, text, 'info') end
end)

command('humanelabsreset', function(src)
    Heist.ClearCooldown()
    print('[te_humanelabs] cooldown cleared')
    if src then Notify(src, TE.locale('admin_reset'), 'success') end
end)

command('humanelabsstop', function(src)
    Heist.End('admin')
    if src then Notify(src, TE.locale('admin_stopped'), 'info') end
end)

command('humanelabspoint', function(src)
    if src then TriggerClientEvent('te_humanelabs:debug:point', src) end
end)

-- Report missing items at the start, so loot and ways in do not fail silently.
CreateThread(function()
    Wait(3000)

    local wanted = { Config.Keycard.item, Config.Vent.item, Config.Drill.item, Config.Vault.reward }
    for item in pairs(Config.Goods) do wanted[#wanted + 1] = item end

    local missing = {}
    for _, item in ipairs(wanted) do
        if not Inv.Exists(item) then missing[#missing + 1] = item end
    end

    if #missing > 0 then
        table.sort(missing)
        Log.Box('warn', {
            'te_humanelabs: these items are missing in the inventory:',
            table.concat(missing, ', '),
            'see README.md for the item entries',
        })
    end
end)
