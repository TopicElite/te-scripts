Stash = {}

-- The stash itself is shown through the ox_inventory view; the tablet keeps no
-- stock list of its own.
--
-- What remains is the low-stock warning: it needs no UI, it goes to the
-- workshop.

--- Does this part belong in this workshop's storage at all? A part with
--- kind = 'illegal' (the nitrous bottle) has no place in a legal workshop, where
--- a "stock too low" warning would be wrong.
function Stash.carries(workshopId, part)
    local workshop = Config.Workshops[workshopId]
    if not workshop or type(part) ~= 'table' then return false end

    return Const.KindMatches(workshop.kind, part.kind)
end

function Stash.lowStock(workshopId)
    local low = {}
    if not Inventory.storageReadable(workshopId) then return low end

    for item, part in pairs(Config.Parts) do
        if not Stash.carries(workshopId, part) then goto continue end

        for _, entry in ipairs(part.tiers or { false }) do
            local tier = entry and entry.tier or nil
            local count = tier
                and Inventory.tieredCount(workshopId, item, tier)
                or Inventory.stashCount(workshopId, item)

            local minStock = entry and (entry.minStock or part.minStock) or part.minStock

            if count < minStock then
                low[#low + 1] = {
                    item = Const.PartKey(item, tier),
                    label = entry and entry.label or part.label,
                    count = count,
                }
            end
        end

        ::continue::
    end

    return low
end

function Stash.has(workshopId, item, count)
    if not Config.Parts[item] then return false end

    return Inventory.stashCount(workshopId, item) >= count
end

--- Is the player at one of the workshop's shelves? The same points and reach as the
--- client's target and tablet button (Const.StoragePoints, Config.Storage.reach).
function Stash.atShelf(src, workshopId)
    local workshop = Config.Workshops[workshopId]
    local ped = GetPlayerPed(src)
    if not workshop or not ped or ped == 0 then return false end

    local reach = ((Config.Storage and Config.Storage.reach) or Config.InteractionDistance) + 1.5
    local here = GetEntityCoords(ped)

    for area in pairs(workshop.storage or {}) do
        for _, point in ipairs(Const.StoragePoints(workshop, area)) do
            if #(here - vector3(point.x, point.y, point.z)) <= reach then return true end
        end
    end

    return false
end

--- Down or restrained: the inventory checks that itself only when the client opens.
local function helpless(src)
    if Safe.Export('te_bridge', 'getDownState', src) ~= nil then return true end

    local state = Player(src).state
    return state.isDead == true or state.dead == true
        or state.isHandcuffed == true or state.isCuffed == true
end

RegisterNetEvent('te_mechanic:openStash', function(workshopId)
    local src = source
    if type(workshopId) ~= 'string' or not Config.Workshops[workshopId] then return end

    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not Permissions.isWorkingFor(xPlayer.job, workshopId) then
        return TriggerClientEvent('te_mechanic:notify', src, 'error', 'general.no_permission')
    end

    if helpless(src) then
        return TriggerClientEvent('te_mechanic:notify', src, 'error', 'storage.not_now')
    end

    if not Stash.atShelf(src, workshopId) then
        return TriggerClientEvent('te_mechanic:notify', src, 'error', 'storage.too_far')
    end

    if not Inventory.openStashFor(src, workshopId) then
        TriggerClientEvent('te_mechanic:openStashClient', src, workshopId)
    end
end)
