--- Money of the players for the HUD (cash, bank, black) and weapon names. te_bridge has no money event, so the
--- server reads the accounts of the loaded characters every few seconds and only sends what changed.

local bridge = exports.te_bridge
local INTERVAL_MS = 2000

local last = {}   -- [src] = 'cash|bank|black'

local function send(src, force)
    local money = bridge:getMoney(src)
    if type(money) ~= 'table' then return end
    local key = ('%s|%s|%s'):format(money.cash, money.bank, money.black)
    if not force and last[src] == key then return end
    last[src] = key
    TriggerClientEvent('te_hud:money', src, { cash = money.cash, bank = money.bank, black = money.black })
end

RegisterNetEvent('te_hud:server:money', function()
    send(source, true)
end)

AddEventHandler('te_bridge:characterLoaded', function(src)
    send(src, true)
end)

AddEventHandler('playerDropped', function()
    last[source] = nil
end)

CreateThread(function()
    while true do
        Wait(INTERVAL_MS)
        for _, src in ipairs(bridge:getCharacterSources() or {}) do send(src, false) end
    end
end)

-- ---------------------------------------------------------------------------
-- Weapon names for the weapon display: the label of the item whose name hashes to the weapon.
-- ---------------------------------------------------------------------------

local weaponLabels = nil   -- [hash] = label, built once

TE.callback.register('weaponLabel', function(_, hash)
    hash = tonumber(hash)
    if not hash then return nil end
    if not weaponLabels then
        weaponLabels = {}
        for name, item in pairs(bridge:getItems() or {}) do
            if type(name) == 'string' and name:upper():sub(1, 7) == 'WEAPON_' then
                weaponLabels[GetHashKey(name)] = item.label
            end
        end
    end
    return weaponLabels[hash]
end)
