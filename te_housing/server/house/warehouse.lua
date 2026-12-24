-- House stashes. The content lies in the inventory, not in a column of its own: the menu only shows slots and
-- weight, putting in and taking out happens only in the inventory resource (te_bridge area inventory).
--
-- The loot stash of a burglary is a temporary stash of the inventory (te_bridge createTemporaryStash).

local RES = GetCurrentResourceName()

-- houseId -> { stashId, manifest }: the temporary stash a burglar sees.
local robberyStash = {}

local function cleanMetadata(metadata)
    if type(metadata) ~= 'table' or next(metadata) == nil then return nil end
    return metadata
end

-- [house id as text] = true, later the state, while its robbery stash is being filled: things of the residents are on
-- the way.
local building = {}

--- Puts pieces into a stash. A te_bridge that is just restarting counts as a refusal.
local function putInto(stashId, entry)
    local ok, added = pcall(function()
        return exports.te_bridge:addStashItem(stashId, entry.name, entry.count, entry.metadata)
    end)
    return ok and added == true
end

--- Moves the picked things of the residents into the robbery stash. They really move, so nothing is there twice; what
--- does not fit goes back at once.
local function moveRealLoot(houseId, state, picked)
    for _, entry in ipairs(picked) do
        local home = Housing.StashId(houseId, entry.index)
        local metadata = cleanMetadata(entry.metadata)

        -- Remove by slot: without it RemoveItem would also reach into another stack with the same name.
        if exports.te_bridge:removeStashItem(home, entry.name, entry.count, metadata, entry.slot) == true then
            local moved = { index = entry.index, name = entry.name, count = entry.count, metadata = metadata }

            if putInto(state.stashId, moved) then
                state.manifest[#state.manifest + 1] = moved
            elseif not putInto(home, moved) then
                -- neither stash took it: it goes back with the rest after the burglary
                state.stranded[#state.stranded + 1] = moved
            end
        end
    end
end

--- Builds the robbery stash as Config.Robbery.stash says: random loot, things of the residents or both
--- (server/robbery/loot.lua decides what).
local function buildRobberyStash(houseId, src)
    local picked = Loot.PickReal(houseId, src)
    local generated, slots = Loot.DrawVirtual(houseId)

    local stashId = exports.te_bridge:createTemporaryStash({
        label     = Lang.warehouse.robbed_label,
        slots     = slots + #picked + 5,
        maxWeight = 500000,
        items     = generated,
    })

    if not stashId then return nil end

    local state = { stashId = stashId, manifest = {}, stranded = {}, src = src }
    building[tostring(houseId)] = state

    -- Whatever fails on the way, the state has to survive: it knows what has to go back.
    local ok, err = pcall(moveRealLoot, houseId, state, picked)
    if not ok then
        Log.Warn(RES, 'house %s: the loot stash of a burglary was only filled in part: %s', houseId, tostring(err))
    end

    Audit.Log('RobberyStash', src, houseId,
        'Rolled loot', #generated == 1 and '1 stack' or (#generated .. ' stacks'),
        'From the stash of the victim', #state.manifest == 1 and '1 stack' or (#state.manifest .. ' stacks'))

    return state
end

local RETRY_MS = 5000
local MAX_TRIES = 60

-- Loot stashes whose burglary is over but whose rest is not back with the victim yet: [state] = house id
local unsettled = {}

--- What is left in the loot stash. nil plus whether the stash is really gone: every other failure (somebody still has it
--- open, te_bridge restarts) only means "not now". Takes both forms of te_bridge, nil or false plus the reason.
local function readLoot(stashId)
    local ok, items, reason = pcall(function() return exports.te_bridge:getInventoryItems(stashId) end)
    if ok and type(items) == 'table' then return items end
    return nil, ok and reason == 'unknown_stash'
end

--- The share of the victim in what the burglar left behind, as { name, count, metadata }.
local function shareOfVictim(state, leftovers)
    local pool, owed = {}, {}
    for _, item in pairs(leftovers) do
        if item and (item.count or 0) > 0 then
            pool[#pool + 1] = { name = item.name, count = item.count, metadata = cleanMetadata(item.metadata) }
        end
    end

    -- First exactly (name and metadata), then by name only. Two passes, because ox
    -- does not always carry metadata over one to one when restacking.
    for _, exact in ipairs({ true, false }) do
        for i, entry in ipairs(state.manifest) do
            owed[i] = owed[i] or entry.count
            for _, item in ipairs(pool) do
                if owed[i] <= 0 then break end
                if item.count > 0 and item.name == entry.name
                    and (not exact or Util.matches(item.metadata, entry.metadata)) then
                    local take = math.min(owed[i], item.count)
                    item.count = item.count - take
                    owed[i] = owed[i] - take
                end
            end
        end
    end

    local back = {}
    for i, entry in ipairs(state.manifest) do
        if entry.count > owed[i] then
            back[#back + 1] = { index = entry.index, name = entry.name, count = entry.count - owed[i],
                metadata = entry.metadata }
        end
    end
    return back
end

--- One try to give the rest back. true when nothing is left to do. Whatever is not known yet stays with the state, so
--- a later try neither reads a second time nor gives anything twice.
local function settle(houseId, state)
    if not state.back then
        local leftovers, gone = readLoot(state.stashId)
        if leftovers then
            state.back = shareOfVictim(state, leftovers)
        elseif gone then
            -- vanished with a restart of the inventory: when in doubt, in favour of the victim
            state.back = {}
            for i, entry in ipairs(state.manifest) do state.back[i] = entry end
        else
            if state.src and GetPlayerPed(state.src) ~= 0 then
                exports.te_bridge:closeStashForPlayer(state.src, state.stashId)
            end
            return false
        end

        for _, entry in ipairs(state.stranded or {}) do state.back[#state.back + 1] = entry end
    end

    -- the stash of the victim can be open or full as well
    for i = #state.back, 1, -1 do
        local entry = state.back[i]
        if putInto(Housing.StashId(houseId, entry.index), entry) then table.remove(state.back, i) end
    end
    if #state.back > 0 then return false end

    pcall(function() exports.te_bridge:unloadInventory(state.stashId) end)
    return true
end

local function reportUnsettled(houseId, state)
    local names = {}
    for _, list in ipairs(state.back and { state.back } or { state.manifest, state.stranded or {} }) do
        for _, entry in ipairs(list) do names[#names + 1] = ('%dx %s'):format(entry.count, entry.name) end
    end
    Log.Error(RES, 'house %s: the rest of a burglary could not be returned (%s). %s', houseId, table.concat(names, ', '),
        state.back and 'These items are missing in the stash of the victim'
        or ('The loot stash %s could not be read, these were moved into it'):format(state.stashId))
end

--- Ends the robbery stash and gives everything the burglar left behind back to the
--- victim. What they took is gone - that is the loot. Does not wait: while the loot stash cannot be read it is tried
--- again in the background. last = no later try possible (the resource stops).
function Housing.CleanupRobberyStash(houseId, last)
    local key = tostring(houseId)
    local state = robberyStash[key]
    robberyStash[key] = nil
    if not state or settle(houseId, state) then return end
    if last then return reportUnsettled(houseId, state) end

    unsettled[state] = houseId
    CreateThread(function()
        for _ = 1, MAX_TRIES do
            Wait(RETRY_MS)
            if unsettled[state] == nil then return end
            if settle(houseId, state) then
                unsettled[state] = nil
                return
            end
        end
        unsettled[state] = nil
        reportUnsettled(houseId, state)
    end)
end

--- Waits until nothing of a burglary is outstanding for the house; false when it still is after maxMs. Before the
--- stashes are backed up and cleared the rest has to be back.
function Housing.AwaitLootReturned(houseId, maxMs)
    local waited = 0
    while true do
        local open = building[tostring(houseId)] ~= nil
        for _, id in pairs(unsettled) do open = open or tostring(id) == tostring(houseId) end
        if not open then return true end
        if waited >= maxMs then return false end
        Wait(500)
        waited = waited + 500
    end
end

local function wholePrice(key)
    local price = Economy.Price(key)
    return price and math.floor(price) or nil
end

TE.callback.register('warehouse:data', function(src, houseId, index)
    index = index == 2 and 2 or 1
    houseId = houseId and tostring(houseId)
    local house = houseId and Houses[houseId]
    if not house then
        return { success = false, message = Lang.common.no_house }
    end

    local ok, reason = Housing.Perm(src, houseId, 'warehouse')
    if not ok then
        return { success = false, message = reason }
    end

    local cfg = Housing.WarehouseConfig(house.interiorId, houseId)
    if not cfg then
        return { success = false, message = Lang.warehouse.no_data }
    end

    local spots = house.spots or {}
    local slots = Housing.StashSlots(houseId, index)

    -- What the page needs to know about both stashes, whichever one it is showing.
    local overview = {
        index       = index,
        placed      = { spots.storage1 ~= nil, spots.storage2 ~= nil },
        wardrobe    = spots.wardrobe ~= nil,
        second      = spots.slots2 ~= nil,
        secondPrice = wholePrice(Economy.Keys.warehouseSecond),
        upgradePrice = wholePrice(Economy.WarehouseKey(cfg.interior)),
        mayPlace    = Housing.Perm(src, houseId, 'build') == true,
    }

    -- The second stash is not bought yet: the page offers it.
    if not slots then
        return {
            success = true,
            overview = overview,
            warehouseslots = { min = cfg.slotsMin, current = 0, max = cfg.slotsMax },
            weights = { warehouse = { min = 0, max = 0 } },
        }
    end

    return {
        success = true,
        overview = overview,
        warehouseslots = { min = cfg.slotsMin, current = slots, max = cfg.slotsMax },
        weights = {
            warehouse = { min = Housing.StashWeight(houseId, index), max = Housing.MaxStorage(houseId, cfg.storage) },
        },
    }
end)

local function openStash(src, stashId)
    TriggerClientEvent('te_housing:warehouse:opened', src)

    -- inventories that open on the client get the name of the stash instead
    if not exports.te_bridge:openStashForPlayer(src, stashId) then
        TriggerClientEvent('te_housing:warehouse:openClient', src, stashId)
    end
end

-- The inventory may start after te_housing: how long the check below waits for it.
local INVENTORY_WAIT_MS, INVENTORY_STEP_MS = 60000, 2000

--- One line at the start when the inventory lets a client open a stash by its name past the checks below: te_bridge can
--- then close it again at most (qb-inventory 1.x, lj-inventory, ps-inventory) or does not see it (qs-inventory).
CreateThread(function()
    for _ = 0, INVENTORY_WAIT_MS, INVENTORY_STEP_MS do
        local features = exports.te_bridge:getInventoryFeatures()
        if type(features) == 'table' and features.stashes then
            if features.serverOnly == false then
                Log.Warn(RES, '%s does not let te_bridge keep players out of house stashes: whoever knows the name of a '
                    .. 'stash may open it from outside. ox_inventory and qb-inventory 2.x refuse that.',
                    tostring(exports.te_bridge:getInventorySystem()))
            end
            return
        end
        Wait(INVENTORY_STEP_MS)
    end
end)

-- A stash is opened where it stands (server/house/spots.lua), not from the house
-- menu. index: 1 or 2.
RegisterNetEvent('te_housing:warehouse:open', function(houseId, index)
    local src = source
    if type(houseId) ~= 'string' then return end

    index = index == 2 and 2 or 1

    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if not Spots.At(src, houseId, 'storage' .. index) then
        return Notify({ target = src, description = Lang.spots.not_here, type = 'error' })
    end

    -- Opened by the server, the checks ox does itself on the client are skipped.
    if FW.IsDead(src) then
        return Notify({ target = src, description = Lang.common.busy_dead, type = 'error' })
    end
    if FW.IsRestrained(src) then
        return Notify({ target = src, description = Lang.common.busy_cuffed, type = 'error' })
    end

    -- The burglar always gets to the stash, even without power: the lock is no obstacle
    -- for them anyway, they break it open.
    if house.robbing and ActiveRobbers[houseId] == src then
        local key = tostring(houseId)
        -- Reading and moving can yield; a second open in that time would otherwise build a second robbery stash, and
        -- the real items in the first would never get back to the victim.
        if building[key] then return end
        if not robberyStash[key] then
            building[key] = true
            local ok, state = pcall(buildRobberyStash, houseId, src)
            building[key] = nil

            if not ok then Log.Warn(RES, 'house %s: no loot stash for the burglary: %s', houseId, tostring(state)) end
            if not ok or not state then
                return Notify({ target = src, description = Lang.warehouse.unavailable, type = 'error' })
            end
            robberyStash[key] = state

            -- The burglary ended while the stash was being filled: its clean-up found nothing to give back yet.
            if ActiveRobbers[houseId] ~= src then return Housing.CleanupRobberyStash(houseId) end
        end

        return openStash(src, robberyStash[key].stashId)
    end

    -- Applies to everyone except the burglar, including the owner: the electronic lock
    -- makes no difference, and an exception for them would be a second rule for the
    -- same door. It can be turned off in
    -- Config.Upkeep.power.locksStorage.
    if Config.Upkeep.power.locksStorage and not Upkeep.HasPower(houseId) then
        return Notify({ target = src, description = Lang.warehouse.no_power, type = 'error' })
    end

    if house.robbing then
        -- The owner gets to their real stash even during the burglary.
        if house.owner == FW.GetIdentifier(src) then
            return openStash(src, Housing.StashId(houseId, index))
        end

        return Notify({ target = src, description = Lang.warehouse.locked_robbed, type = 'error' })
    end

    local ok, reason = Housing.Perm(src, houseId, 'warehouse')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    openStash(src, Housing.StashId(houseId, index))
end)

local function upgrade(src, houseId, index, seen)
    index = index == 2 and 2 or 1

    local ok, reason = Housing.Perm(src, houseId, 'warehouse')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    if not Security.Cooldown('te_housing:upgrade', Config.UpgradeCooldown * 1000, src) then
        return Notify({
            target = src,
            description = Lang.settings.upgrade_wait:format(Config.UpgradeCooldown),
            type = 'error',
        })
    end

    local house = Houses[houseId]
    local cfg = Housing.WarehouseConfig(house.interiorId, houseId)
    if not cfg then
        return Notify({ target = src, description = Lang.warehouse.no_data, type = 'error' })
    end

    local current = Housing.StashSlots(houseId, index)
    if not current then
        return Notify({ target = src, description = Lang.warehouse.second_missing, type = 'error' })
    end

    if current >= cfg.slotsMax then
        return Notify({ target = src, description = Lang.warehouse.upgrade_max, type = 'error' })
    end

    local price = Economy.Price(Economy.WarehouseKey(cfg.interior))
    if not price then
        return Notify({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end
    price = math.floor(price)
    if not Money.Agreed(src, price, seen) then return end

    if Money.Balance(src) < price then
        return Notify({
            target = src,
            description = Lang.warehouse.upgrade_cost:format(Audit.Money(price)),
            type = 'error',
        })
    end

    local booking = Lang.booking.stash_upgrade:format(houseId)

    if price > 0 and not Money.Remove(src, price, booking) then
        return Notify({ target = src, description = Lang.warehouse.pay_failed, type = 'error' })
    end

    local slots = math.min(current + cfg.step, cfg.slotsMax)
    local stored

    if index == 2 then
        stored = Spots.Store(houseId, function(spots) spots.slots2 = slots end)
    else
        stored = Housing.Set(houseId, 'slots', slots)
        if stored then house.slots = slots end
    end

    if not stored then
        if price > 0 then Money.Add(src, price, Lang.booking.refund:format(booking)) end
        Log.Error(RES, 'could not raise the slot count of house %s', houseId)
        return Notify({ target = src, description = Lang.warehouse.upgrade_fail, type = 'error' })
    end

    Housing.SetStashSlots(houseId, slots, index)
    Housing.Sync()

    Notify({ target = src, description = Lang.warehouse.upgrade_done:format(slots), type = 'success' })

    Housing.PaymentSlip(src, 'success', houseId, price, index == 2 and Lang.payment.warehouse2 or Lang.payment.warehouse)

    Audit.Log('WarehouseUpgraded', src, houseId,
        'Stash', index,
        'Slots now', slots,
        'Price', Audit.Money(price))
end

RegisterNetEvent('te_housing:warehouse:upgrade', function(houseId, index, seen)
    local src = source
    if type(houseId) ~= 'string' then return end
    Security.OnHouse(src, houseId, function() upgrade(src, houseId, index, seen) end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    for key, state in pairs(building) do
        if type(state) == 'table' then robberyStash[key] = state end
    end

    local open = {}
    for houseId in pairs(robberyStash) do open[#open + 1] = houseId end
    for _, houseId in ipairs(open) do
        Housing.CleanupRobberyStash(houseId, true)
    end
    for state, houseId in pairs(unsettled) do
        if not settle(houseId, state) then reportUnsettled(houseId, state) end
    end
end)
