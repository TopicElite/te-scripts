-- NPCs at the garages, opened through ox_target (Alt).
--
-- The choice WHICH garages qualify is made by client/main.lua: the nearby
-- list there is already filtered by distance and permission. Here only
-- what is closer than spawnDistance is taken from it.
--
-- The NPCs are local and not networked: every player sees his own, and the
-- server does not need to know about them. It still checks opening itself
-- (Garage.CanAccess), the NPC is only the way there.

local cfg = Config.GaragePeds
if not cfg or not cfg.enabled then return end

local SPAWN_DIST2 = (cfg.spawnDistance or 60.0) ^ 2

-- garage_id -> ped handle
local peds = {}

local function pedStyle(id, g)
    local o    = cfg.overrides and cfg.overrides[id] or {}
    local base = cfg.models[g.kind == 'impound' and 'impound' or g.type] or cfg.models.car

    local scenario = base.scenario
    if o.scenario ~= nil then scenario = o.scenario or nil end

    return o.model or base.model, scenario, o.coords
end

--- Standing position, in this order:
---   1. `coords` from GaragePeds.overrides in the settings (config/config.default.lua, config/config.lua)
---   2. `ped = vector4(...)` on the garage (garages.lua, from the panel)
---   3. `coords` of the garage, facing `pedHeading` (panel) or, without
---      one, the first spawn point
local function pedSpot(g, custom)
    custom = custom or g.ped
    if custom then
        return custom.x, custom.y, custom.z, custom.w or 0.0
    end

    local c = g.coords
    local heading = tonumber(g.pedHeading)
    if not heading then
        heading = 0.0
        local s = g.spawn and g.spawn[1]
        if s and (s.x - c.x) ^ 2 + (s.y - c.y) ^ 2 > 1.0 then
            heading = GetHeadingFromVector_2d(s.x - c.x, s.y - c.y)
        end
    end
    return c.x, c.y, c.z, heading + 0.0
end

local function removePed(id)
    local ped = peds[id]
    if not ped then return end
    peds[id] = nil
    TE.ground.release(ped)
    -- Remove even without an entity: GTA reuses handles, and a leftover
    -- option would otherwise stick to the next ped with the same one.
    exports.te_bridge:removeTargetEntity(ped)
    if DoesEntityExist(ped) then DeleteEntity(ped) end
end

local function spawnPed(id, g)
    local model, scenario, custom = pedStyle(id, g)
    local hash = joaat(model)

    if not IsModelInCdimage(hash) then
        print(('[te_garage] NPC model "%s" for garage "%s" does not exist.'):format(model, id))
        return false
    end

    RequestModel(hash)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return false end
        Wait(50)
    end

    -- z may be the floor or a player's standing height, and the collision is often not loaded yet at spawnDistance:
    -- CreatePed takes the foot height, so the configured z made the NPC float a metre. TE.ground finds the floor
    -- now if it can and keeps correcting the height until it was measured with the player next to it.
    local x, y, z, heading = pedSpot(g, custom)
    local foot = TE.ground.find(x, y, z)

    local ped = CreatePed(4, hash, x, y, foot, heading, false, false)
    SetModelAsNoLongerNeeded(hash)
    if ped == 0 then return false end

    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanBeTargetted(ped, false)
    SetPedDiesWhenInjured(ped, false)
    FreezeEntityPosition(ped, true)

    local function idle()
        if scenario then TaskStartScenarioInPlace(ped, scenario, 0, true) end
    end
    idle()
    TE.ground.stand(ped, { x = x, y = y, z = z, h = heading, foot = foot, onMoved = idle })

    local options = {
        {
            name     = 'te_garage:open',
            label    = g.kind == 'impound' and L('target_open_impound') or L('target_open_garage'),
            icon     = g.kind == 'impound' and 'fa-solid fa-truck-pickup' or 'fa-solid fa-warehouse',
            distance = cfg.targetDistance or 2.5,
            canInteract = function()
                return not IsPedInAnyVehicle(PlayerPedId(), false)
            end,
            onSelect = function()
                GarageOpenFromPoint(id, g)
            end,
        },
        {
            name     = 'te_garage:hall:enter',
            label    = L('target_enter_hall'),
            icon     = 'fa-solid fa-door-open',
            distance = cfg.targetDistance or 2.5,
            canInteract = function()
                return HallOf(id, g) ~= nil and not HallInside() and not IsPedInAnyVehicle(PlayerPedId(), false)
            end,
            onSelect = function()
                HallEnter(id)
            end,
        },
    }

    options[#options + 1] = {
        name     = 'te_garage:hall:visit',
        label    = L('target_visit_hall'),
        icon     = 'fa-solid fa-user-group',
        distance = cfg.targetDistance or 2.5,
        canInteract = function()
            return HallInviteFor(id) ~= nil and not HallInside() and not IsPedInAnyVehicle(PlayerPedId(), false)
        end,
        onSelect = function()
            HallVisit(id)
        end,
    }

    options[#options + 1] = {
        name     = 'te_garage:hall:tool',
        label    = L('target_hall_tool'),
        icon     = 'fa-solid fa-ruler-combined',
        distance = cfg.targetDistance or 2.5,
        canInteract = function()
            return HallCanTool() and not HallInside() and not IsPedInAnyVehicle(PlayerPedId(), false)
        end,
        onSelect = function()
            HallToolOpenPicker()
        end,
    }

    exports.te_bridge:addTargetEntity(ped, options)

    peds[id] = ped
    return true
end

CreateThread(function()
    TE.waitForBridge() -- spawnPed adds a te_bridge target
    while not TE.isLoaded() do Wait(250) end

    while true do
        local pc     = GetEntityCoords(PlayerPedId())
        local wanted = {}

        for _, e in ipairs(GarageNearbyList()) do
            if GarageHasPed(e) then
                local c = e.garage.coords
                if (pc.x - c.x) ^ 2 + (pc.y - c.y) ^ 2 < SPAWN_DIST2 then
                    wanted[e.id] = e.garage
                end
            end
        end

        -- First remove what is no longer needed (driven away, job changed)
        -- – then add the missing ones.
        for id in pairs(peds) do
            if not wanted[id] or not DoesEntityExist(peds[id]) then removePed(id) end
        end
        for id, g in pairs(wanted) do
            if not peds[id] then spawnPed(id, g) end
        end

        Wait(1000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(peds) do removePed(id) end
end)
