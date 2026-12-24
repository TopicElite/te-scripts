-- Interaction points for the stations themselves. The counter belongs to the
-- tablet (client/ui/tablet.lua); everything that happens AT a station is here.

local MENU_ID = 'te_mechanic_lift'

local function employedAt(workshopId)
    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
    local job = playerData.job

    return job ~= nil and job.name == workshopId
end

local function nearestVehicle(station)
    local coords = vector3(station.coords.x, station.coords.y, station.coords.z)
    local vehicle = ClosestVehicle(coords)

    if not vehicle or vehicle == 0 then return nil end
    if #(coords - GetEntityCoords(vehicle)) > Config.VehicleDistance then return nil end

    return vehicle
end

local function report(ok, reason)
    if ok then return true end

    Notify.error(reason or 'general.internal_error')
    return false
end

local function place(workshopId, index, station)
    local vehicle = nearestVehicle(station)
    if not vehicle then return Notify.error('general.vehicle_not_found') end

    report(Lift.place(workshopId, index, vehicle))
end

local function showMenu(workshopId, index, station)
    local occupied = Lift.vehicleOn(workshopId, index) ~= nil
    local options = {}

    if not occupied then
        options[#options + 1] = {
            title = L('lift.place'),
            description = L('lift.place_hint'),
            icon = 'car-side',
            onSelect = function() place(workshopId, index, station) end,
        }
    else
        for _, preset in ipairs(Config.Lift.presets) do
            options[#options + 1] = {
                title = preset.label,
                icon = 'arrows-up-down',
                onSelect = function()
                    report(Lift.setHeight(workshopId, index, preset.height))
                end,
            }
        end

        options[#options + 1] = {
            title = L('lift.raise'),
            icon = 'arrow-up',
            onSelect = function() report(Lift.raise(workshopId, index)) end,
        }
        options[#options + 1] = {
            title = L('lift.lower'),
            icon = 'arrow-down',
            onSelect = function() report(Lift.lower(workshopId, index)) end,
        }
        options[#options + 1] = {
            title = L('lift.release'),
            description = L('lift.release_hint'),
            icon = 'right-from-bracket',
            onSelect = function() report(Lift.release(workshopId, index)) end,
        }
    end

    exports.te_bridge:showMenu({
        id = MENU_ID,
        title = ('%s · %d'):format(Config.Workshops[workshopId].label, index),
        options = options,
    })
end

local function liftOptions(name, workshopId, index, station)
    return {
        {
            name = 'te_mechanic_' .. name,
            label = L('lift.label'),
            icon = 'fa-solid fa-arrows-up-down',
            onSelect = function() showMenu(workshopId, index, station) end,
            canInteract = function() return employedAt(workshopId) end,
        },
    }
end

local function registerLift(workshopId, index, station)
    local name = ('lift_%s_%d'):format(workshopId, index)

    Target.addSphere(name,
        vector3(station.coords.x, station.coords.y, station.coords.z),
        Config.InteractionDistance, liftOptions(name, workshopId, index, station))

    -- Additional control points for large lifts. On a truck lift the centre
    -- between the runways lies under the truck - it could not be reached from
    -- the ramp, the columns or the control box. The points are defined per
    -- lift kind in shared/liftkinds.lua ('targets', in the lift's frame:
    -- x right, y driving direction, z above ground).
    local kind = LiftKinds.of(station)
    if not kind or not kind.targets then return end

    local h = math.rad(station.coords.w or 0.0)
    local cosH, sinH = math.cos(h), math.sin(h)

    for i, offset in ipairs(kind.targets) do
        local point = vector3(
            station.coords.x + offset.x * cosH - offset.y * sinH,
            station.coords.y + offset.x * sinH + offset.y * cosH,
            station.coords.z + offset.z)
        local extra = ('%s_p%d'):format(name, i)

        Target.addSphere(extra, point, offset.r or 1.2, liftOptions(extra, workshopId, index, station))
    end
end

-- Several areas often share one shelf - in some workshops all four sit on the
-- same spot. Grouping by position means one zone with several options instead
-- of four zones stacked inside each other, where only the top one is reachable.
local function storageGroups(workshop)
    local groups = {}

    for area in pairs(workshop.storage or {}) do
        for _, coords in ipairs(Const.StoragePoints(workshop, area)) do
            local key = ('%.2f_%.2f_%.2f'):format(coords.x, coords.y, coords.z)

            if not groups[key] then
                groups[key] = { coords = coords, areas = {} }
            end
            groups[key].areas[#groups[key].areas + 1] = area
        end
    end

    return groups
end

-- Every shelf opens THE SAME storage.
--
-- The storage is one (see Const.StashId) - the shelves are places to walk
-- to, not separate inventories. The
-- mechanic still walks to the tyre shelf to get a tyre and sees the same
-- stock there as at the paint shelf.
--
-- The shelf is still labelled by its areas: whoever stands in front of the
-- tyre shelf should read that it is the tyre shelf.
local function registerStorage(workshopId, workshop)
    for key, group in pairs(storageGroups(workshop)) do
        table.sort(group.areas)

        local names = {}
        for index, area in ipairs(group.areas) do
            names[index] = L('storage.area.' .. area)
        end

        Target.addSphere(('stash_%s_%s'):format(workshopId, key),
            vector3(group.coords.x, group.coords.y, group.coords.z),
            Config.InteractionDistance, {
                {
                    name = ('te_mechanic_stash_%s_%s'):format(workshopId, key),
                    label = L('storage.open', table.concat(names, ', ')),
                    icon = 'fa-solid fa-boxes-stacked',
                    onSelect = function() Inventory.openStash(workshopId) end,
                    canInteract = function() return employedAt(workshopId) end,
                },
            })
    end
end

-- Reading out a car happens wherever it stands, so this hangs on the vehicle
-- itself instead of on a point in the workshop.
--
-- The EMERGENCY REPAIR hangs here as well, not on using the repair kit
-- (server/modules/items.lua). It replaces an older one-click 'repair vehicle'
-- option that set everything to 1000 - same range, same place, just with
-- conditions.
--
-- 'canInteract' only hides here. The server decides, and twice: before and
-- after the progress bar.
local function registerVehicleOptions()
    Target.addVehicleOptions({
        {
            name = 'te_mechanic_diagnose',
            label = L('diagnosis.read_out'),
            icon = 'fa-solid fa-laptop-medical',
            distance = Config.InteractionDistance,
            onSelect = function() Diagnosis.run() end,
            -- Only in businesses that may take on legal work.
            --
            -- Checking only 'Config.Workshops[job.name] ~= nil' ("any
            -- workshop") gave illegal businesses the 'read out faults' option
            -- too, although they cannot use the result: a service without its
            -- own 'kind' counts as legal (server/catalog/availability.lua,
            -- 'kindMatches'), and an illegal business does not get it in its
            -- catalogue. The mechanic read out the faults, selected them - and
            -- got a rejected estimate. The option promised work this business
            -- may not sell.
            --
            -- Checked with THE SAME rule as on the server
            -- ('Const.KindMatches') so both sides cannot drift apart: 'legal'
            -- and 'all' get the option, 'illegal' does not.
            canInteract = function()
                local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
                local job = playerData.job
                if not job then return false end

                local workshop = Config.Workshops[job.name]
                if not workshop then return false end

                return Const.KindMatches(workshop.kind, Const.WorkshopKind.LEGAL)
            end,
        },
        {
            name = 'te_mechanic_selfrepair',
            label = ((Config.SelfRepair or {}).legacy or {}).enabled
                and L('selfrepair.legacy_option') or L('selfrepair.option'),
            icon = 'fa-solid fa-screwdriver-wrench',
            distance = Config.InteractionDistance,
            onSelect = function(data)
                SelfRepair.attempt(data and data.entity or nil)
            end,
            canInteract = function(entity)
                return SelfRepair.canOffer(entity)
            end,
        },

        -- The towing service. Offered here rather than as a chat command: the
        -- customer is standing at their car anyway, and a command is only
        -- known to those who read about it somewhere.
        --
        -- 'canInteract' only hides. Whether the caller is close enough and
        -- whether the plate already has an order is decided by the server
        -- (server/modules/towing.lua, Towing.request).
        {
            name = 'te_mechanic_tow_call',
            label = L('tow.option_call'),
            icon = 'fa-solid fa-truck-pickup',
            distance = Config.InteractionDistance,
            onSelect = function(data)
                Tow.call(data and data.entity or nil)
            end,
            canInteract = function(entity)
                return Tow.canCall(entity)
            end,
        },

        -- Cancel as long as nobody has accepted. Required since an unaccepted
        -- order no longer expires: it locks its plate, and without this button
        -- the customer could never get out of the lock.
        -- Redirect: the same selection once more. Needed when the last person
        -- in the chosen business logs out before anyone accepts - the order
        -- stays, but nobody sees it any more.
        {
            name = 'te_mechanic_tow_move',
            label = L('tow.option_move'),
            icon = 'fa-solid fa-right-left',
            distance = Config.InteractionDistance,
            onSelect = function(data)
                Tow.call(data and data.entity or nil, 'move')
            end,
            canInteract = function(entity)
                return Tow.canCancel(entity)
            end,
        },

        {
            name = 'te_mechanic_tow_cancel',
            label = L('tow.option_cancel'),
            icon = 'fa-solid fa-phone-slash',
            distance = Config.InteractionDistance,
            onSelect = function(data)
                Tow.cancel(data and data.entity or nil)
            end,
            canInteract = function(entity)
                return Tow.canCancel(entity)
            end,
        },
    })
end

local function registerStations()
    if not Target.isAvailable() then
        if Config.Debug then
            Log.warn('te_bridge is not running - stations have no interaction points')
        end
        return
    end

    for workshopId, workshop in pairs(Config.Workshops) do
        for index, station in ipairs(workshop.stations or {}) do
            if station.type == Const.Station.LIFT then
                registerLift(workshopId, index, station)
            end
        end

        registerStorage(workshopId, workshop)
    end

    registerVehicleOptions()
end

-- Finding the platform prop of an existing map: stand on the lift, run the
-- command, take the hash of the object that is the platform and put it into
-- workshops.lua as prop.model. A hash works there just as well as a name, which
-- matters because a map object rarely tells you its name.
local function listNearbyProps()
    local coords = GetEntityCoords(PlayerPedId())
    local found = {}

    for _, object in pairs(GetGamePool('CObject')) do
        local distance = #(coords - GetEntityCoords(object))
        if distance <= 6.0 then
            found[#found + 1] = { object = object, distance = distance }
        end
    end

    table.sort(found, function(a, b) return a.distance < b.distance end)

    -- Deliberately 'print' and not 'Log': this is a measuring command someone
    -- just issued, and its answer belongs in the console they typed it into.
    -- Thirteen lines of it in the server log file would be noise.
    print(('[te_mechanic] %d objects within 6 m:'):format(#found))

    for index = 1, math.min(#found, 12) do
        local entry = found[index]
        local position = GetEntityCoords(entry.object)

        print(('  %5.2f m  hash %d  at vector3(%.4f, %.4f, %.4f)'):format(
            entry.distance, GetEntityModel(entry.object),
            position.x, position.y, position.z))
    end
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    CreateThread(function()
        -- After `restart te_bridge` this client may start te_mechanic before te_bridge; Target.add*
        -- would then register nothing (Target.isAvailable). The same wait in every start handler with targets.
        TE.waitForBridge()
        registerStations()
    end)
    if Config.Debug then
        Command('mechanic_prop', listNearbyProps)
    end
end)
