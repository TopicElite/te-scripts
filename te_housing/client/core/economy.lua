-- Prices of the keys "housing.*": from te_economy (an own script, optional) when it runs, else the prices of the
-- settings from the server.

local prices = {}
local stamp = 0

local function refresh()
    CreateThread(function()
        local result
        if GetResourceState('te_economy') == 'started' then
            local ok, list = pcall(function() return exports.te_economy:Prices('housing.') end)
            result = ok and list or nil
        end
        if type(result) ~= 'table' or next(result) == nil then
            result = TE.callback.await('economyDefaults')
        end
        prices = type(result) == 'table' and result or {}
        stamp = stamp + 1
    end)
end

function Economy.Price(key)
    return prices[key]
end

function Economy.Stamp()
    return stamp
end

AddStateBagChangeHandler('economyRev', 'global', function()
    refresh()
end)

FW.OnPlayerLoaded(refresh)

CreateThread(function()
    if TE.isLoaded() then refresh() end
end)
