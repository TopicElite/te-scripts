Carts = {}

-- Where the tool carts are. The props themselves are client-local - every
-- machine builds its own copy - so what travels is not the prop but the answer
-- to two questions: who is pushing it, and where was it put down. Same reason
-- the lift shares a height instead of a position.
--
-- While somebody pushes, nothing is sent at all: every client already sees that
-- player's ped and can carry the cart along in front of him for itself.

local BAG = Const.StateBag.CART

local function cartState()
    return GlobalState[BAG] or {}
end

local function write(key, entry)
    local state = cartState()
    state[key] = entry
    GlobalState[BAG] = state
end

local function spotOf(workshopId, index)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return nil end

    return workshop.toolCarts and workshop.toolCarts[index] or nil
end

--- Pushing the cart is part of the job, not of an order: the active job has to
--- be the workshop's, nothing else is asked.
local function employee(source, workshopId, index)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    if not Permissions.isWorkingFor(xPlayer.job, workshopId) then
        return nil, 'general.no_permission'
    end

    local spot = spotOf(workshopId, index)
    if not spot then return nil, 'general.internal_error' end

    return spot
end

function Carts.take(source, workshopId, index)
    local spot, reason = employee(source, workshopId, index)
    if not spot then return false, reason end

    local key = Const.CartKey(workshopId, index)
    local entry = cartState()[key] or {}

    if entry.holder and entry.holder ~= source then
        return false, 'tools.cart_busy'
    end

    entry.holder = source
    write(key, entry)

    return true
end

function Carts.park(source, workshopId, index, coords, heading)
    local spot, reason = employee(source, workshopId, index)
    if not spot then return false, reason end

    if type(coords) ~= 'table' or type(coords.x) ~= 'number'
        or type(coords.y) ~= 'number' or type(coords.z) ~= 'number'
    then
        return false, 'general.internal_error'
    end

    -- Parking happens in the workshop, not anywhere on the map. Checking only the
    -- type would let the cart be "parked" at any point in the world.
    if not Permissions.isNear(source, coords, Config.Decor.toolCart.parkRange or 30.0) then
        return false, 'general.too_far_away'
    end

    local key = Const.CartKey(workshopId, index)
    local entry = cartState()[key]

    if not entry or entry.holder ~= source then return false, 'general.no_permission' end

    write(key, {
        holder  = nil,
        coords  = { x = coords.x, y = coords.y, z = coords.z },
        heading = type(heading) == 'number' and heading or 0.0,
    })

    return true
end

--- The drawer of the workshop tool cart: open while someone takes tools out.
--- Only a flag in the state bag so everyone else sees it open too - position
--- and holder do not change.
function Carts.drawer(source, workshopId, index, open)
    local spot, reason = employee(source, workshopId, index)
    if not spot then return false, reason end

    local key = Const.CartKey(workshopId, index)
    local entry = cartState()[key] or {}

    entry.drawer = open == true or nil
    write(key, entry)

    return true
end

--- A player who leaves while pushing must not take the cart with him. It stays
--- where it was last put down, which is the only position anybody agreed on.
function Carts.dropAllOf(source)
    local state = cartState()
    local changed = false

    for key, entry in pairs(state) do
        if entry.holder == source then
            entry.holder = nil
            state[key] = entry
            changed = true
        end
    end

    if changed then GlobalState[BAG] = state end
end

function Carts.clear()
    GlobalState[BAG] = {}
end

TE.callback.registerCb('te_mechanic:cartTake', function(source, cb, workshopId, index)
    if type(workshopId) ~= 'string' or type(index) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Carts.take(source, workshopId, index)
    cb({ ok = ok, reason = reason })
end)

TE.callback.registerCb('te_mechanic:cartPark', function(source, cb, workshopId, index, coords, heading)
    if type(workshopId) ~= 'string' or type(index) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Carts.park(source, workshopId, index, coords, heading)
    cb({ ok = ok, reason = reason })
end)

TE.callback.registerCb('te_mechanic:cartDrawer', function(source, cb, workshopId, index, open)
    if type(workshopId) ~= 'string' or type(index) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Carts.drawer(source, workshopId, index, open)
    cb({ ok = ok, reason = reason })
end)

AddEventHandler('playerDropped', function()
    Carts.dropAllOf(source)
end)

-- Sent when a client's resource stops while it still holds a cart. Without it
-- the cart would keep following a player who no longer knows he has it.
RegisterNetEvent('te_mechanic:cartDrop', function()
    Carts.dropAllOf(source)
end)
