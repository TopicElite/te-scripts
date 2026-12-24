-- The picture of the surveillance cameras. The cameras themselves are pieces of furniture
-- (camera = true in the catalog, server/furniture/props.lua); this file only covers watching.
--
-- Whoever stands in the house is in its own world (routing bucket) and would see nobody in
-- front of the door. For as long as they watch, the viewer therefore moves to the normal
-- world. Their body stays where it is; the client makes it invisible and invulnerable
-- meanwhile. Afterwards they go back into the world of the house.

Camera = {}

-- src -> houseId: who is looking through a camera right now
local viewers = {}

function Camera.Viewing(src)
    return viewers[src] ~= nil
end

--- Forgets a viewer without touching their world. Runs when another path sets it
--- anyway: when entering and leaving a house.
function Camera.Forget(src)
    viewers[src] = nil
end

--- May this player watch the cameras of this house? Owner and key holders, and
--- only from inside.
local function mayWatch(src, houseId)
    local identifier = FW.GetIdentifier(src)
    if not identifier or PlayerInHouse[identifier] ~= houseId then return false end

    return Housing.HasAccess(houseId, identifier)
end

-- Whether the exit offers the picture at all (client/furniture/camera.lua asks while somebody stands there).
TE.callback.register('camera:has', function(src, houseId)
    if type(houseId) ~= 'string' or not Houses[houseId] or not mayWatch(src, houseId) then return false end
    return #Props.Cameras(houseId) > 0
end)

-- Turns the picture on. Returns the cameras as { id, x, y, z, rx, ry, rz }, or
-- false; the server reports the reason itself.
TE.callback.register('camera:start', function(src, houseId)
    if type(houseId) ~= 'string' or not Houses[houseId] then return false end
    if not Security.Cooldown('te_housing:camera', 1000, src) then return false end

    if not mayWatch(src, houseId) then
        Notify({ target = src, description = Lang.common.no_access, type = 'error' })
        return false
    end

    -- Watching moves the viewer to the normal world and back, so it only starts from the house itself: another script
    -- may hold a registered resident elsewhere.
    if viewers[src] ~= houseId and GetPlayerRoutingBucket(src) ~= Housing.Bucket(houseId) then
        Notify({ target = src, description = Lang.spots.go_inside, type = 'error' })
        return false
    end

    local cameras = Props.Cameras(houseId)

    if #cameras == 0 then
        Notify({ target = src, description = Lang.camera.none, type = 'info' })
        return false
    end

    if not Upkeep.HasPower(houseId) then
        Notify({ target = src, description = Lang.camera.no_power, type = 'error' })
        return false
    end

    local list = {}

    for i, item in ipairs(cameras) do
        list[i] = { item.id, item.x, item.y, item.z, item.rx, item.ry, item.rz }
    end

    viewers[src] = houseId
    SetPlayerRoutingBucket(src, 0)

    return list
end)

RegisterNetEvent('te_housing:camera:stop', function()
    local src = source
    local houseId = viewers[src]
    if not houseId then return end

    viewers[src] = nil

    -- Only back into the house if they are still listed there.
    if PlayerInHouse[FW.GetIdentifier(src)] == houseId then
        SetPlayerRoutingBucket(src, Housing.Bucket(houseId))
    end
end)

AddEventHandler('playerDropped', function()
    viewers[source] = nil
end)
