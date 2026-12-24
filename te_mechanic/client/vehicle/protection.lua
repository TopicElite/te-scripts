ProtectionFx = {}

-- What wax and sealant actually do while someone is driving.
--
-- Taken over from te_carwax, including the two quirks learned the hard
-- way there:
--
--   * The loop belongs to the vehicle, not the order. It only runs while the
--     player sits in the car - afterwards nobody touches the dirt, so there is
--     nothing to hold.
--   * After taking a car out, the garage restores the stored dirt level over
--     several frames. So the protection keeps re-applying for a while there
--     instead of setting it once.

local running = nil

-- 'os' does not exist on the client. The offset comes from the server and is
-- updated with every query.
local timeDelta = 0

local function now()
    return math.floor(GetGameTimer() / 1000 + timeDelta)
end

local function syncTime(serverTime)
    if serverTime and serverTime > 0 then
        timeDelta = serverTime - GetGameTimer() / 1000
    end
end

local function config()
    return Config.Protection or {}
end

--- The sealant of a tier. It is defined on the service that sold it - so the
--- search goes over all services, not a second table that can be forgotten
--- when changing things.
local function sealantFor(tier)
    for _, services in pairs(Config.Services) do
        for _, service in pairs(services) do
            local protection = service.protection

            if protection and protection.type == 'sealant' and protection.tier == tier then
                return protection
            end
        end
    end
    return nil
end

--- Re-apply once. Returns whether any protection is still active.
local function enforce(vehicle, waxOverride)
    local state = Entity(vehicle).state
    local moment = now()
    local wax = waxOverride or state.te_wax

    if wax and wax > moment then
        SetVehicleDirtLevel(vehicle, config().dirtLevel or 0.0)
        WashDecalsFromVehicle(vehicle, 1.0)
        return true
    end

    local tier, expires = state.te_seal_tier, state.te_seal_exp
    if not tier or not expires or expires <= moment then return false end

    local sealant = sealantFor(tier)
    if not sealant then return false end

    if GetVehicleDirtLevel(vehicle) > sealant.dirtCap then
        SetVehicleDirtLevel(vehicle, sealant.dirtCap)
    end

    WashDecalsFromVehicle(vehicle, sealant.washStrength)
    return true
end

local function startLoop(vehicle, waxOverride)
    if running == vehicle then return end
    running = vehicle

    CreateThread(function()
        local first = waxOverride

        while TE.cache.vehicle == vehicle do
            if not enforce(vehicle, first) then break end
            first = nil

            -- Dirt changes orders of magnitude slower than three times per
            -- second. The value is in the config, see there.
            Wait(config().dirtCheckInterval or 2500)
        end

        if running == vehicle then running = nil end
    end)
end

--- Fetch the server time once per session.
---
--- Fetching it only in the "state bag says nothing" branch is not enough. The
--- server sets the bags to 'false', never to nil - if the first vehicle of a
--- session had bags set, 'timeDelta' stayed 0. 'now()' then returned seconds
--- since game start (a few hundred), and every comparison against a Unix
--- timestamp (~1.7 billion) was true: expired wax held forever.
local timeSynced = false

local function ensureTime()
    if timeSynced then return end

    local status = TE.callback.await('te_mechanic:protection', '')
    if status and status.serverTime then
        syncTime(status.serverTime)
        timeSynced = true
    end
end

local function onEnter(vehicle)
    local state = Entity(vehicle).state

    -- If the state bag says nothing, nobody has touched the car this session -
    -- then someone asks the server once.
    if state.te_wax == nil and state.te_seal_tier == nil then
        local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))

        CreateThread(function()
            local status = TE.callback.await('te_mechanic:protection', plate)
            if not status then return end

            syncTime(status.serverTime)
            timeSynced = true

            if TE.cache.vehicle ~= vehicle then return end

            if status.wax or status.sealTier then
                startLoop(vehicle, status.wax)
            end
        end)
        return
    end

    CreateThread(function()
        ensureTime()
        if TE.cache.vehicle ~= vehicle then return end

        local moment = now()
        local waxOk = state.te_wax and state.te_wax > moment
        local sealOk = state.te_seal_tier and state.te_seal_exp and state.te_seal_exp > moment

        if waxOk or sealOk then startLoop(vehicle) end
    end)
end

TE.onCache('vehicle', function(vehicle)
    if vehicle then onEnter(vehicle) end
end)

-- If the wax is applied while the driver is already seated, lib.onCache does
-- not fire again. The state bag does.
local function vehicleFromBag(bagName)
    return GetEntityFromStateBagName(bagName)
end

local function onBagChange(bagName, value)
    local vehicle = vehicleFromBag(bagName)

    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    if TE.cache.vehicle ~= vehicle or running == vehicle then return end
    if not value or value == false then return end

    startLoop(vehicle)
end

AddStateBagChangeHandler('te_wax', nil, function(bagName, _, value)
    onBagChange(bagName, type(value) == 'number' and value > now() and value or nil)
end)

AddStateBagChangeHandler('te_seal_tier', nil, function(bagName, _, value)
    onBagChange(bagName, value)
end)

--- After taking a car out. Same event name as te_carwax, so a garage that
--- fires it keeps working unchanged.
local function holdAfterSpawn(vehicle)
    if not DoesEntityExist(vehicle) then return end

    local takeOut = config().takeOut or {}

    CreateThread(function()
        for _ = 1, takeOut.attempts or 12 do
            Wait(takeOut.interval or 500)

            if not DoesEntityExist(vehicle) then return end
            enforce(vehicle)
        end
    end)
end

-- RegisterNetEvent(name, fn) ALREADY is an AddEventHandler - writing both ran
-- two identical threads.
RegisterNetEvent('te_carwax:client:onTakeOut', holdAfterSpawn)

-- And the actual trigger: te_carwax:client:onTakeOut is fired only by the
-- old garage. te_garage reports taking a car out through its own event.
AddEventHandler('te_garage:vehicleSpawned', function(data)
    if type(data) ~= 'table' then return end
    holdAfterSpawn(data.vehicle)
end)

--- Take effect immediately, without waiting for the next loop pass. The step
--- calls this when it is done: the car should shine as soon as the mechanic
--- puts the cloth down.
function ProtectionFx.refresh(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end

    enforce(vehicle)
    if TE.cache.vehicle == vehicle then startLoop(vehicle) end
end
