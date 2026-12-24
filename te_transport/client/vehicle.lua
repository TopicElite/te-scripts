-- The target options on the van. A vehicle gets a NEW entity handle every time it streams in, and options belong to the
-- handle. So all of them are built in one place, on every stream-in and for every player: the state bag
-- te_transport_robust arrives with the vehicle, also for somebody who joins or comes near later. What an option offers
-- follows the state bag te_transport_tour and the job at that moment, not who was there when the tour began.

local bridge = exports.te_bridge
local BAG_WAIT_MS = 5000

---@type (fun(netId: number): table)[]
local builders = {}

--- Adds options to every van: `build(netId)` returns the list for one vehicle.
---@param build fun(netId: number): table
function AddVehicleOptions(build)
    builders[#builders + 1] = build
end

--- The published state of the tour of this van, nil when it is none (any more).
---@param entity number
---@return table?
function TourOf(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    return Entity(entity).state.te_transport_tour
end

--- Puts all options on the vehicle. te_bridge keeps one list per resource and entity and replaces it, so calling this
--- again never doubles an option.
---@param entity number
---@param netId number
function SetupVehicleTargets(entity, netId)
    local all = {}
    for _, build in ipairs(builders) do
        for _, option in ipairs(build(netId)) do all[#all + 1] = option end
    end
    bridge:addTargetEntity(entity, all)
end

AddStateBagChangeHandler('te_transport_robust', '', function(bagName, _, value)
    local netId = tonumber(bagName:match('^entity:(%d+)$'))
    if not value or not netId then return end
    CreateThread(function()
        -- the bag can arrive a moment before its vehicle exists here
        local deadline = GetGameTimer() + BAG_WAIT_MS
        local entity = GetEntityFromStateBagName(bagName)
        while entity == 0 or not DoesEntityExist(entity) do
            if GetGameTimer() > deadline then return end
            Wait(100)
            entity = GetEntityFromStateBagName(bagName)
        end
        ApplyVehicleRobustness(entity)
        SetupVehicleTargets(entity, netId)
    end)
end)
