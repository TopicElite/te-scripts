Inventory = {}

local bridge = exports.te_bridge

function Inventory.isAvailable()
    return GetResourceState('te_bridge') == 'started'
end

--- Opens a workshop stash. The stash is server-only: the server checks job and shelf and opens it
--- (te_mechanic:openStash); an inventory that opens on the client gets the name back.
function Inventory.openStash(workshop)
    TriggerServerEvent('te_mechanic:openStash', workshop)
    return true
end

RegisterNetEvent('te_mechanic:openStashClient', function(workshop)
    if type(workshop) ~= 'string' then return end
    bridge:openStash(Const.StashId(workshop))
end)

-- How many of an item the player carries, only to decide whether a target option is offered:
-- canInteract runs constantly while aiming and must not wait for the server. The server checks again
-- before anything happens. The answer is cached for a moment and refreshed in the background.
local counts = {}
local REFRESH_MS = 2000

function Inventory.count(item)
    if type(item) ~= 'string' then return 0 end

    local entry = counts[item]
    local now = GetGameTimer()
    if not entry or (now - entry.at > REFRESH_MS and not entry.asking) then
        entry = entry or { count = 1, at = 0 }
        counts[item] = entry
        entry.asking = true
        CreateThread(function()
            local count = TE.callback.await('te_mechanic:itemCount', item)
            entry.count, entry.at, entry.asking = tonumber(count) or 0, GetGameTimer(), false
        end)
    end
    return entry.count
end
