Decor = {}

-- Furniture the script puts up itself: the tyre rack at the shelf, the tool
-- cart at its parking spot. Same rules as the lift platform - local objects,
-- created once the session is live, removed when the resource stops, and strays
-- from a hard restart cleared beforehand.

local BAG = Const.StateBag.CART

local objects = {}
local carts = {}
local cartSpot = {}
local holders = {}
local decorList = {}
local dragged = nil

-- Moving parts attached to a decor prop. Per key a table 'slot -> object'.
local parts = {}
local drawers = {}
local compressors = {}

-- The vehicle spot of the booth a compressor belongs to. The hose is only
-- attached while the spray gun is inside that booth.
local booths = {}
local worklights = {}

-- WHAT IS ATTACHED TO WHICH INA MODEL.
--
-- The devices from the INA pack consist of several models: the tool cart has
-- its own drawer, the floor jack an arm and a handle, the work light a glowing
-- head. The base model alone looks incomplete. Wherever one of them stands as
-- decor, the parts are added here automatically - the config only names the
-- base model.
--
-- The numbers are model geometry (from ina_mechanic_pack), not settings.
local ASSEMBLIES = {
    [Config.Models.mech_workbench] = {
        { slot = 'drawer', model = Config.Models.mech_workbench_drawer },
    },
    [Config.Models.mech_floorjack] = {
        { slot = 'arm', model = Config.Models.mech_floorjack_arm, pos = vector3(0.0, -0.18, 0.10) },
        { slot = 'handle', model = Config.Models.mech_floorjack_handle, pos = vector3(0.0, -0.38, 0.16),
          rot = vector3(-40.0, 0.0, 0.0) },
    },
    -- The gun hangs on the compressor while nobody is painting.
    [Config.Models.mech_compressor] = {
        { slot = 'gun', model = Config.Models.mech_spraygun, pos = vector3(0.14, -0.52, 0.83) },
    },
    -- The head only when the light is on (entry 'light = true').
    [Config.Models.mech_worklight] = {
        { slot = 'on', model = Config.Models.mech_worklight_on, lightOnly = true },
    },
}

-- How far the tool cart's drawer slides out (metres) and how long it takes
-- (seconds).
local DRAWER_TRAVEL = 0.36
local DRAWER_TIME = 0.4

-- Where the hose attaches to the compressor, in the compressor's own frame.
local HOSE_OUTLET = vector3(0.12, -0.36, 0.43)

local function cartState()
    return GlobalState[BAG] or {}
end

-- Archetypes from our own stream folder are not registered the instant the
-- resource starts - the same wait the lift props need (client/stations/lift.lua).
local function waitForModel(hash, timeoutMs)
    if IsModelValid(hash) then return true end

    local deadline = GetGameTimer() + (timeoutMs or 15000)

    while GetGameTimer() < deadline do
        Wait(250)
        if IsModelValid(hash) then return true end
    end

    return false
end

local function spawn(model, coords, heading, offsetZ)
    local hash = type(model) == 'number' and model or joaat(model)

    if not waitForModel(hash) then
        Log.warn('Decor prop %s never became a valid model - is it in stream/ '
            .. 'and is its .ytyp declared in the fxmanifest?', tostring(model))
        return nil
    end

    if not TE.requestModel(hash, 10000) then
        Log.debug('Decor prop %s could not be loaded in time', tostring(model))
        return nil
    end

    local object = CreateObjectNoOffset(hash,
        coords.x, coords.y, coords.z + (offsetZ or 0.0), false, false, false)

    SetEntityHeading(object, heading or 0.0)
    FreezeEntityPosition(object, true)
    SetEntityAsMissionEntity(object, true, true)
    SetModelAsNoLongerNeeded(hash)

    return object
end

local function isOwnProp(object)
    for _, existing in pairs(objects) do
        if existing == object then return true end
    end

    -- The attached parts too. Otherwise the next cart parked next to it
    -- deletes the first one's drawer as a stray.
    for _, list in pairs(parts) do
        for _, existing in pairs(list) do
            if existing == object then return true end
        end
    end

    return false
end

local function removeStrays(model, coords)
    local hash = type(model) == 'number' and model or joaat(model)

    for _, object in pairs(GetGamePool('CObject')) do
        if GetEntityModel(object) == hash and not isOwnProp(object)
            and #(coords - GetEntityCoords(object)) <= 2.0
        then
            SetEntityAsMissionEntity(object, true, true)
            DeleteObject(object)
        end
    end
end

-- The option sits in a zone around the cart, not on its model: a prop whose
-- collision the aim ray misses can never be clicked, and the zone moves with the
-- cart because it is rebuilt wherever it was parked.
local function cartZoneName(key)
    return ('toolcart_%s'):format(key)
end

--- Moving the cart is part of the job, not part of an order: whoever is on the
--- workshop's payroll may push it around at any time, order or not. The ACTIVE
--- job counts - somebody currently on police duty is not tidying up here.
--- The server asks the same question again before it hands the cart over.
function Decor.mayMoveCart(key)
    local spot = cartSpot[key]
    if not spot then return false end
    if holders[key] then return false end

    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
    return Permissions.isWorkingFor(playerData.job, spot.workshop)
end

local function refreshCartZone(key)
    local object = carts[key]
    if not object or not DoesEntityExist(object) then return end

    local name = cartZoneName(key)

    Target.remove(name)
    Target.addSphere(name, GetEntityCoords(object), Config.InteractionDistance, {
        {
            name = 'te_mechanic_cart_take_' .. key,
            label = L('tools.take_cart'),
            icon = 'fa-solid fa-toolbox',
            distance = Config.InteractionDistance,
            onSelect = function() Decor.dragCart(key) end,
            canInteract = function()
                return not Decor.isDragging() and Decor.mayMoveCart(key)
            end,
        },
    })
end

local function attachPart(child, parent, pos, rot)
    if not child or not parent then return end
    if not DoesEntityExist(child) or not DoesEntityExist(parent) then return end

    AttachEntityToEntity(child, parent, 0, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z,
        false, false, false, false, 2, true)
end

local NO_TURN = vector3(0.0, 0.0, 0.0)

local function deleteObject(object)
    if object and DoesEntityExist(object) then
        SetEntityAsMissionEntity(object, true, true)
        DeleteObject(object)
    end
end

local function removeParts(key)
    for _, object in pairs(parts[key] or {}) do deleteObject(object) end

    parts[key] = nil
    drawers[key] = nil
    compressors[key] = nil
    worklights[key] = nil
end

--- Attach the parts of an INA device to its base model (ASSEMBLIES above).
local function attachAssembly(entry, base)
    local assembly = ASSEMBLIES[entry.model]

    removeParts(entry.key)
    if entry.isCompressor then
        compressors[entry.key] = base
        booths[entry.key] = entry.booth
    end
    if not assembly then return end

    local list = {}

    for _, part in ipairs(assembly) do
        if not part.lightOnly or entry.light then
            removeStrays(part.model, GetEntityCoords(base))

            local object = spawn(part.model, GetEntityCoords(base), GetEntityHeading(base), 0.0)

            if object then
                FreezeEntityPosition(object, false)
                SetEntityCollision(object, false, false)
                attachPart(object, base, part.pos or NO_TURN, part.rot or NO_TURN)
                list[part.slot] = object
            end
        end
    end

    parts[entry.key] = list

    if list.drawer then drawers[entry.key] = { open = 0.0, target = 0.0 } end
    if entry.light and list.on then worklights[entry.key] = base end
end

local function poseDrawer(key)
    local drawer = drawers[key]
    local object = parts[key] and parts[key].drawer
    if not drawer or not object then return end

    attachPart(object, objects[key], vector3(0.0, -DRAWER_TRAVEL * drawer.open, 0.0), NO_TURN)
end

--- Slide the drawer open or shut. Purely local - who opens it when is told
--- by the cart's state bag (Decor.applyCartState).
local function animateDrawer(key, open)
    local drawer = drawers[key]
    if not drawer then return end

    drawer.target = open and 1.0 or 0.0
    if drawer.moving then return end

    drawer.moving = true

    CreateThread(function()
        local step = 0.05 / DRAWER_TIME

        while drawers[key] == drawer and math.abs(drawer.open - drawer.target) > 0.001 do
            local delta = drawer.target - drawer.open
            drawer.open = math.abs(delta) <= step and drawer.target
                or drawer.open + (delta > 0 and step or -step)

            poseDrawer(key)
            Wait(50)
        end

        drawer.moving = false
    end)
end

local function place(entry)
    local existing = objects[entry.key]
    if existing and DoesEntityExist(existing) then return end

    removeStrays(entry.model, entry.coords)
    objects[entry.key] = spawn(entry.model, entry.coords, entry.heading, entry.offsetZ)

    if not objects[entry.key] then return end

    -- Let the game find the floor instead of guessing a Z. A station coordinate
    -- is the height the VEHICLE sits at, which for a paint booth standing around
    -- it is roughly a metre too low - and where a model's origin sits inside its
    -- own bounding box is the mapper's business, not a number for this config.
    --
    -- Safe here because decor waits for somebody to be nearby: the collision the
    -- native needs is loaded by then.
    if entry.onGround then
        FreezeEntityPosition(objects[entry.key], false)
        PlaceObjectOnGroundProperly(objects[entry.key])
        FreezeEntityPosition(objects[entry.key], true)
    end

    -- Only AFTER settling: the parts hang on the base model and must attach
    -- where it finally stands.
    attachAssembly(entry, objects[entry.key])

    if entry.isToolCart then
        carts[entry.key] = objects[entry.key]
        cartSpot[entry.key] = { workshop = entry.workshop, index = entry.index }
        Decor.applyCartState(entry.key)
    end

    Log.debug('Decor %s placed at %.2f %.2f %.2f',
        entry.key, entry.coords.x, entry.coords.y, entry.coords.z)
end

-- A station's coordinate is where the VEHICLE stands, not where there is room
-- for furniture. So a decor offset is read the way the station faces: X to its
-- right, Y ahead of it - which keeps the numbers the same for every workshop,
-- however the bay happens to be turned.
local function placedAt(coords, heading, offset)
    if not offset then return vector3(coords.x, coords.y, coords.z) end

    local angle = math.rad(heading or 0.0)
    local sin, cos = math.sin(angle), math.cos(angle)

    return vector3(
        coords.x + offset.x * cos - offset.y * sin,
        coords.y + offset.x * sin + offset.y * cos,
        coords.z + (offset.z or 0.0))
end

local function collect(workshopId)
    local list = {}
    local workshop = Config.Workshops[workshopId]

    if workshop then
        for area, entry in pairs(Config.Decor.storage or {}) do
            -- Every shelf of an area gets its prop. The first keeps the old
            -- key so nothing changes for a single point.
            for index, coords in ipairs(Const.StoragePoints(workshop, area)) do
                if entry.model then
                    local key = ('%s_storage_%s'):format(workshopId, area)
                    if index > 1 then key = ('%s_%d'):format(key, index) end

                    list[#list + 1] = {
                        key = key,
                        model = entry.model,
                        coords = placedAt(coords, entry.heading, entry.offset),
                        heading = entry.heading,
                        offsetZ = entry.offsetZ,
                        onGround = entry.onGround,
                    }
                end
            end
        end

        for index, station in ipairs(workshop.stations or {}) do
            local entry = Config.Decor.station and Config.Decor.station[station.type]

            -- 'decor = false' on the station: the map already has something
            -- there, a second prop would stand right inside it.
            if entry and entry.model and station.decor ~= false then
                local facing = station.coords.w or 0.0

                list[#list + 1] = {
                    key = ('%s_station_%d'):format(workshopId, index),
                    model = entry.model,
                    coords = placedAt(station.coords, facing, entry.offset),
                    heading = facing + (entry.heading or 0.0),
                    offsetZ = entry.offsetZ,
                    onGround = entry.onGround,
                }
            end

            -- The compressor next to the paint booth. Independent of
            -- 'decor = false': that switches off the BOOTH because the map
            -- already has one - which does not mean it has a compressor.
            -- 'compressor = false' on the station leaves it out, a vector4
            -- puts it exactly there.
            local compressor = Config.Decor.compressor

            if compressor and compressor.model and station.type == Const.Station.PAINTBOOTH
                and station.compressor ~= false
            then
                local facing = station.coords.w or 0.0
                local spot = station.compressor

                list[#list + 1] = {
                    key = ('%s_compressor_%d'):format(workshopId, index),
                    model = compressor.model,
                    coords = spot and vector3(spot.x, spot.y, spot.z)
                        or placedAt(station.coords, facing, compressor.offset),
                    heading = spot and (spot.w or 0.0) or facing + (compressor.heading or 0.0),
                    onGround = true,
                    isCompressor = true,
                    booth = vector3(station.coords.x, station.coords.y, station.coords.z),
                }
            end
        end

        -- Freely placed props of the workshop ('props' in
        -- Config.Workshops): engine on a stand, creeper, work light.
        -- Purely visual - no work step uses them.
        for index, prop in ipairs(workshop.props or {}) do
            if prop.model and prop.coords then
                list[#list + 1] = {
                    key = ('%s_prop_%d'):format(workshopId, index),
                    model = prop.model,
                    coords = vector3(prop.coords.x, prop.coords.y, prop.coords.z),
                    heading = prop.coords.w or 0.0,
                    onGround = prop.onGround ~= false,
                    light = prop.light == true,
                }
            end
        end

        local cart = Config.Decor.toolCart

        if cart and cart.model then
            for index, coords in ipairs(workshop.toolCarts or {}) do
                list[#list + 1] = {
                    key = Const.CartKey(workshopId, index),
                    workshop = workshopId,
                    index = index,
                    model = cart.model,
                    coords = vector3(coords.x, coords.y, coords.z),
                    heading = coords.w or 0.0,
                    isToolCart = true,

                    -- Put it on the ground instead of trusting the config
                    -- height. The spots were measured for the old cart, whose
                    -- origin sat in the MIDDLE (a good 0.4 m above the
                    -- ground) - the INA tool cart has it at the bottom and
                    -- would float there.
                    onGround = true,
                }
            end
        end
    end

    return list
end

-- A prop created while its corner of the map is not streamed in does not
-- reliably survive - it never gets a room in an interior and can be dropped
-- again. So every workshop waits until somebody is actually there, which for the
-- workshop he starts next to is the very first check.
function Decor.create()
    if not Config.Decor.enabled then return end

    decorList = {}
    local collected = {}

    CreateThread(function()
        local distance = Config.Decor.spawnDistance or 150.0

        while true do
            local coords = GetEntityCoords(PlayerPedId())

            -- A workshop's decor is laid out only once its floor is measured (client/stations/ground.lua).
            for workshopId in pairs(Config.Workshops) do
                if not collected[workshopId] and StationGround.ready(workshopId) then
                    collected[workshopId] = true
                    for _, entry in ipairs(collect(workshopId)) do decorList[#decorList + 1] = entry end
                end
            end

            for _, entry in ipairs(decorList) do
                local object = objects[entry.key]

                if (not object or not DoesEntityExist(object))
                    and #(coords - entry.coords) <= distance
                then
                    place(entry)
                end
            end

            Wait(2000)
        end
    end)
end

-- The tool cart is furniture you can take with you: it stands at its parking
-- spot until somebody drags it to the car he is working on, and stays wherever
-- it was let go.
--- The nearest cart that is actually standing there. One being pushed does not
--- count, whoever is pushing it: it is on its way somewhere, and work does not
--- start out of a cart still in somebody's hands.
function Decor.nearestCart(coords)
    local best, bestDistance = nil, math.huge

    for key, object in pairs(carts) do
        if not holders[key] and DoesEntityExist(object) then
            local distance = #(coords - GetEntityCoords(object))
            if distance < bestDistance then
                best, bestDistance = object, distance
            end
        end
    end

    return best, bestDistance
end

--- Is a cart close enough to take tools from? Without one, no work happens -
--- except at a station that keeps its own tools, the paint booth above all.
function Decor.cartInReach(coords, station)
    local config = Config.Decor.toolCart

    if not config or not config.required then return true end
    if not Config.Decor.enabled then return true end
    if station and config.skipStations and config.skipStations[station] then return true end

    local _, distance = Decor.nearestCart(coords)
    return distance <= config.reach
end

function Decor.cartCoords(coords)
    local cart = Decor.nearestCart(coords)
    return cart and GetEntityCoords(cart) or nil
end

--- Open the drawer of the nearest tool cart while the mechanic takes his
--- tool out. Returns the cart so the same drawer closes again.
---
--- Here immediately, for everybody else through the state bag. The answer is
--- not awaited: taking a tool must not take a moment longer just because a
--- drawer opens.
function Decor.openDrawer(coords)
    local config = Config.Decor.toolCart
    local best, bestDistance = nil, (config and config.reach) or 8.0

    for key, object in pairs(carts) do
        if drawers[key] and not holders[key] and DoesEntityExist(object) then
            local distance = #(coords - GetEntityCoords(object))
            if distance < bestDistance then best, bestDistance = key, distance end
        end
    end

    local spot = best and cartSpot[best]
    if not spot then return nil end

    animateDrawer(best, true)
    TE.callback.trigger('te_mechanic:cartDrawer', function() end,
        spot.workshop, spot.index, true)

    return best
end

function Decor.closeDrawer(key)
    local spot = key and cartSpot[key]
    if not spot then return end

    animateDrawer(key, false)
    TE.callback.trigger('te_mechanic:cartDrawer', function() end,
        spot.workshop, spot.index, false)
end

-- ─────────────────────────────────────────────────────────────────────
-- THE HOSE ON THE COMPRESSOR
--
-- When somebody holds the spray gun near a compressor, a hose hangs between
-- the two. The gun in hand is a NETWORKED object (Carry.holdTool), so every
-- machine already sees it - each machine adds the hose itself, nothing is
-- sent.
--
-- Each gun goes to the NEAREST compressor so two booths side by side do not
-- both pull on the same gun. While the hose is attached, the gun that
-- otherwise hangs on the compressor is hidden.
-- ─────────────────────────────────────────────────────────────────────

local running = false
local hoses = {}

local function dropHose(key)
    local hose = hoses[key]
    if not hose then return end

    if DoesRopeExist(hose.rope) then DeleteRope(hose.rope) end
    if hose.anchor and DoesEntityExist(hose.anchor) then DeleteEntity(hose.anchor) end
    hoses[key] = nil

    local hanging = parts[key] and parts[key].gun
    if hanging and DoesEntityExist(hanging) then SetEntityVisible(hanging, true, false) end
end

-- What the hose end at the gun is attached to: a small, invisible base-game
-- object sitting on the gun.
--
-- No rope holds on the gun itself - it is a pure display model without a
-- physical shape; the end hung 4 to 5 m off. Attached to the mechanic it held,
-- but about 24 cm away from the gun, because the hand moves and the body point
-- does not. The golf ball has a shape and moves along.
local HOSE_ANCHOR = Config.Models.prop_golf_ball

-- Where the hose attaches to the gun, in the gun's own frame.
local HOSE_PORT = vector3(0.0, 0.0, 0.0)

local function anchorAt(gun)
    local model = joaat(HOSE_ANCHOR)
    if not TE.requestModel(model, 3000) then return nil end

    local anchor = CreateObject(model, GetEntityCoords(gun), false, false, false)
    SetModelAsNoLongerNeeded(model)
    if not anchor or anchor == 0 then return nil end

    SetEntityVisible(anchor, false, false)
    AttachEntityToEntity(anchor, gun, 0, HOSE_PORT.x, HOSE_PORT.y, HOSE_PORT.z,
        0.0, 0.0, 0.0, false, false, false, false, 2, true)

    return anchor
end

-- The hose has its FULL length from the start. Cut to the distance it pulled
-- the mechanic back before it was lengthened - he did not get far. The rest
-- lies on the floor, that is what its collision is for.
local function layHose(key, base, gun, length)
    local from = GetOffsetFromEntityInWorldCoords(base, HOSE_OUTLET.x, HOSE_OUTLET.y, HOSE_OUTLET.z)

    -- Built like the fuel hoses of well-known FiveM scripts: rope type 1, the
    -- seventh argument is the length, the NINTH the max length, then physics
    -- on and a short wait, bone names nil. With rope type 4 and swapped
    -- lengths the rope existed but was never visible.
    local rope = AddRope(from.x, from.y, from.z, 0.0, 0.0, 0.0, length, 1, length,
        0.5, 1.0, false, true, false, 1.0, true)
    if not rope then return end

    ActivatePhysics(rope)

    local anchor = anchorAt(gun)

    Wait(100)

    if not DoesRopeExist(rope) or not DoesEntityExist(gun) or not DoesEntityExist(base) then
        if DoesRopeExist(rope) then DeleteRope(rope) end
        if anchor and DoesEntityExist(anchor) then DeleteEntity(anchor) end
        return
    end

    local holder = anchor or gun
    from = GetOffsetFromEntityInWorldCoords(base, HOSE_OUTLET.x, HOSE_OUTLET.y, HOSE_OUTLET.z)
    local to = GetEntityCoords(holder)

    AttachEntitiesToRope(rope, base, holder, from.x, from.y, from.z, to.x, to.y, to.z,
        length, false, false, nil, nil)

    hoses[key] = { rope = rope, gun = gun, anchor = anchor }

    local hanging = parts[key] and parts[key].gun
    if hanging and DoesEntityExist(hanging) then SetEntityVisible(hanging, false, false) end
end

-- Is the gun inside this compressor's booth? Measured horizontally from the
-- booth's vehicle spot.
--
-- Outside the booth the hose ran taut through its wall - ropes do not avoid
-- props. So there it detaches and hangs back on the compressor; inside it
-- looks right.
local function inBooth(key, position)
    local booth = booths[key]
    if not booth then return true end

    local radius = Config.Decor.compressor and Config.Decor.compressor.boothRadius or 4.5
    local dx, dy = position.x - booth.x, position.y - booth.y

    return dx * dx + dy * dy <= radius * radius
end

local function hoseLoop()
    local config = Config.Decor.compressor
    local spray = Config.Carry.presets.spray
    if not config or not spray then return end

    local gunModel = joaat(spray.model)

    -- 'hose = false' switches the hose off. The gun on the compressor is still
    -- hidden while somebody paints in the booth - otherwise there would be two.
    local enabled = type(config.hose) == 'number'
    local length = enabled and config.hose or 12.0
    local hidden = {}

    if enabled then RopeLoadTextures() end

    while running do
        local origin = GetEntityCoords(PlayerPedId())
        local near = false

        for _, base in pairs(compressors) do
            if DoesEntityExist(base) and #(origin - GetEntityCoords(base)) < 40.0 then
                near = true
                break
            end
        end

        if near or next(hoses) then
            -- Which gun belongs to which compressor.
            local wanted = {}

            for _, object in ipairs(GetGamePool('CObject')) do
                if GetEntityModel(object) == gunModel and IsEntityAttachedToAnyPed(object) then
                    local position = GetEntityCoords(object)
                    local bestKey, bestDistance = nil, length

                    for key, base in pairs(compressors) do
                        if DoesEntityExist(base) and inBooth(key, position) then
                            local distance = #(position - GetEntityCoords(base))
                            if distance < bestDistance then bestKey, bestDistance = key, distance end
                        end
                    end

                    if bestKey then wanted[bestKey] = object end
                end
            end

            for key, hose in pairs(hoses) do
                if wanted[key] ~= hose.gun or not DoesEntityExist(hose.gun) then
                    dropHose(key)
                end
            end

            -- Request the rope textures AGAIN when needed. Requesting only once
            -- at resource start meant no hose ever if they did not arrive then.
            if enabled then
                local loaded = RopeAreTexturesLoaded()
                if not loaded and next(wanted) then RopeLoadTextures() end

                if loaded then
                    for key, gun in pairs(wanted) do
                        if not hoses[key] then layHose(key, compressors[key], gun, length) end
                    end
                end
            else
                for key in pairs(compressors) do
                    local hanging = parts[key] and parts[key].gun
                    local hide = wanted[key] ~= nil

                    if hanging and DoesEntityExist(hanging) and hidden[key] ~= hide then
                        hidden[key] = hide
                        SetEntityVisible(hanging, not hide, false)
                    end
                end
            end
        end

        Wait(near and 250 or 1000)
    end

    for key in pairs(hoses) do dropHose(key) end
end

-- The work light. Its head is a separate model (ASSEMBLIES), the light itself
-- must be drawn every frame - so only within sight.
local function lightLoop()
    while running do
        local origin = GetEntityCoords(PlayerPedId())
        local drawn = false

        for _, base in pairs(worklights) do
            if DoesEntityExist(base) and #(origin - GetEntityCoords(base)) < 40.0 then
                for _, side in ipairs({ -0.19, 0.19 }) do
                    local from = GetOffsetFromEntityInWorldCoords(base, side, -0.08, 1.79)
                    local toward = GetOffsetFromEntityInWorldCoords(base, side, -1.0, 1.55) - from

                    DrawSpotLightWithShadow(from.x, from.y, from.z, toward.x, toward.y, toward.z,
                        255, 248, 230, 18.0, 6.0, 0.0, 55.0, 2.0, 0)
                end

                drawn = true
            end
        end

        Wait(drawn and 0 or 1000)
    end
end

function Decor.isDragging()
    return dragged ~= nil
end

-- Once it is being dragged the cart hangs behind the player's own ped, where no
-- amount of aiming reaches it. So parking is a key press, announced while the
-- cart is in tow.
local function parkPrompt()
    local control = Config.Decor.toolCart.parkControl or 73

    CreateThread(function()
        Hud.key(L('tools.park_key'), L('tools.park_cart'))

        while dragged do
            local ped = PlayerPedId()

            if IsControlJustReleased(0, control)
                or IsEntityDead(ped)
                or IsPedInAnyVehicle(ped, false)
            then
                Decor.releaseCart()
                break
            end

            Wait(0)
        end

        Hud.clearKey()
    end)
end

-- Two halves, and both are needed. The clipset changes the WALK, so the legs
-- move like somebody leaning into a heavy cart. The animation puts the ARMS out
-- in front and is played on the upper body only, which is what actually gets the
-- hands onto the handle - a clipset alone leaves them swinging at his sides.
--- Waits for an asset without blocking the caller's answer, and without ever
--- raising: both are streamed on demand and may simply not be there.
local function loadAsset(request, loaded, name)
    if loaded(name) then return true end

    request(name)

    local deadline = GetGameTimer() + 5000

    while not loaded(name) do
        if GetGameTimer() > deadline then return false end
        Wait(50)
    end

    return true
end

-- Two threads, not one. Both assets are streamed on demand and either can be
-- missing, and a clipset that never turns up must not hold the arms hostage for
-- the length of its timeout - the hands belong on the handle immediately.
--
-- Every step re-checks that the cart is still in hand: a mechanic who lets go
-- while something is still streaming must not start pushing thin air.
local function startPushing(key)
    local config = Config.Decor.toolCart
    local anim = config.dragAnim
    local clipset = config.dragClipset

    if anim then
        CreateThread(function()
            if not loadAsset(RequestAnimDict, HasAnimDictLoaded, anim.dict) then
                Log.warn('Animation dictionary %s could not be loaded', anim.dict)
                return
            end

            -- Kept alive rather than played once: walking, turning and bumping
            -- into things all cancel a task animation, and the arms would drop
            -- back down halfway across the workshop.
            while dragged == key do
                local ped = PlayerPedId()

                if not IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then
                    TaskPlayAnim(ped, anim.dict, anim.clip, 4.0, -4.0, -1,
                        anim.flag or 49, 0, false, false, false)
                end

                Wait(250)
            end
        end)
    end

    if not clipset then return end

    CreateThread(function()
        if not loadAsset(RequestAnimSet, HasAnimSetLoaded, clipset) then
            Log.warn('Clipset %s could not be loaded - is it really a '
                .. 'movement clipset?', clipset)
            return
        end

        if dragged ~= key then return end
        SetPedMovementClipset(PlayerPedId(), clipset, 1.0)
    end)
end

local function stopPushing(ped)
    local config = Config.Decor.toolCart

    if config.dragClipset then ResetPedMovementClipset(ped, 0.0) end
    if config.dragAnim then
        StopAnimTask(ped, config.dragAnim.dict, config.dragAnim.clip, 4.0)
    end
end

--- How high the cart's own origin sits above the ground while it is parked.
--- Measured instead of configured: where a mapper put the origin inside his
--- model is his business, and the parked cart already stands correctly.
local function heightOverGround(object)
    local coords = GetEntityCoords(object)
    local found, ground = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 1.0, false)

    if not found then return nil end
    return coords.z - ground
end

local function pedOfHolder(serverId)
    if serverId == GetPlayerServerId(PlayerId()) then return PlayerPedId() end

    local player = GetPlayerFromServerId(serverId)
    if player == -1 then return nil end

    local ped = GetPlayerPed(player)
    return ped ~= 0 and ped or nil
end

-- Attaching to the ped means attaching to a bone, and every bone swings while
-- walking - the cart bobbed up and down with the hips. It is carried along by
-- hand instead: the pusher's heading decides where it goes, the ground decides
-- how high it sits, and neither of those bounces.
--
-- The same thread runs on every machine, only the ped differs. That is the whole
-- synchronisation: nobody sends a position while the cart is moving, because
-- everybody can already see the man pushing it.
local function carryThread(key)
    CreateThread(function()
        local lift = heightOverGround(carts[key]) or 0.0
        local offset = Config.Decor.toolCart.carryOffset
        local turn = Config.Decor.toolCart.carryHeading or 0.0

        -- The animation travels with the ped, the walk does not:
        -- SetPedMovementClipset is a local decision, so every machine has to
        -- give the other man his pushing gait itself.
        local mine = holders[key] == GetPlayerServerId(PlayerId())
        local styled = nil

        -- Remembered ground height so it is not measured again every frame.
        local lastGround, lastAhead = nil, nil

        while holders[key] do
            local object = carts[key]
            if not object or not DoesEntityExist(object) then break end

            local ped = pedOfHolder(holders[key])

            if not ped then
                -- Pusher out of streaming range: leave the cart where it is
                -- rather than guess, and stop burning a frame on it.
                Wait(500)
            else
                if not mine and styled ~= ped then
                    local clipset = Config.Decor.toolCart.dragClipset

                    if clipset then
                        if HasAnimSetLoaded(clipset) then
                            SetPedMovementClipset(ped, clipset, 1.0)
                            styled = ped
                        else
                            -- Asked for here too: the watching machine has no
                            -- reason to have this clipset in memory yet.
                            RequestAnimSet(clipset)
                        end
                    end
                end

                local ahead = GetOffsetFromEntityInWorldCoords(ped, offset.x, offset.y, 0.0)

                -- The ground is only measured again when the cart really
                -- moved. 'GetGroundZFor_3dCoord' is the most expensive native
                -- in this loop, and a cart standing still stands on the same
                -- ground as one frame before.
                if not lastGround or #(ahead - lastAhead) > 0.15 then
                    local found, ground = GetGroundZFor_3dCoord(ahead.x, ahead.y, ahead.z + 1.0, false)
                    lastGround = found and ground or (ahead.z - lift)
                    lastAhead = ahead
                end

                SetEntityCoordsNoOffset(object,
                    ahead.x, ahead.y, lastGround + lift + offset.z, false, false, false)
                SetEntityHeading(object, GetEntityHeading(ped) + turn)

                -- The pusher needs every frame. A watcher does not: at a
                -- distance the difference is invisible, the load is not - and
                -- this thread runs on EVERY machine for EVERY cart anybody
                -- pushes.
                if mine then
                    Wait(0)
                else
                    local distance = #(GetEntityCoords(PlayerPedId()) - ahead)

                    if distance < 25.0 then
                        Wait(0)
                    elseif distance < 80.0 then
                        Wait(100)
                    else
                        Wait(500)
                    end
                end
            end
        end

        if styled and DoesEntityExist(styled) then
            ResetPedMovementClipset(styled, 0.0)
        end
    end)
end

--- Brings the local copy in line with what the server says about this cart:
--- somebody is pushing it, or it stands somewhere.
---
--- The state is passed in, never read back out of the bag: inside a change
--- handler GlobalState still holds the PREVIOUS value, and acting on that put
--- every cart one step behind - it stopped following the moment it was picked
--- up and started following the moment it was put down.
function Decor.applyCartState(key, state)
    local object = carts[key]
    if not object or not DoesEntityExist(object) then return end

    local entry = (state or cartState())[key] or {}
    local carrying = holders[key] ~= nil

    holders[key] = entry.holder

    -- The drawer follows the state bag, whether the cart stands or moves.
    animateDrawer(key, entry.drawer == true)

    -- The server is the authority on who holds what. If it says nobody, a local
    -- belief that we are still pushing is wrong and has to be dropped, or the
    -- park prompt stays on screen for a cart that is long gone.
    if dragged == key and not entry.holder then
        dragged = nil
        stopPushing(PlayerPedId())
    end

    if entry.holder then
        Target.remove(cartZoneName(key))
        SetEntityCollision(object, false, false)

        if not carrying then carryThread(key) end
        return
    end

    if entry.coords then
        SetEntityCoordsNoOffset(object,
            entry.coords.x, entry.coords.y, entry.coords.z, false, false, false)
        SetEntityHeading(object, entry.heading or 0.0)
    end

    SetEntityCollision(object, true, true)
    FreezeEntityPosition(object, true)
    refreshCartZone(key)
end

function Decor.dragCart(key)
    if dragged then return Decor.releaseCart() end
    if not Decor.mayMoveCart(key) then return end

    local spot = cartSpot[key]
    local object = carts[key]
    if not spot or not object or not DoesEntityExist(object) then return end

    local response = TE.callback.await('te_mechanic:cartTake', spot.workshop, spot.index)
    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    -- Set here as well as from the state bag: the answer is already a yes, and
    -- waiting for the broadcast to come back would show a noticeable lag between
    -- the click and the cart moving.
    dragged = key
    holders[key] = GetPlayerServerId(PlayerId())

    Target.remove(cartZoneName(key))
    SetEntityCollision(object, false, false)
    carryThread(key)

    Notify.info('tools.cart_taken')
    parkPrompt()
    startPushing(key)
end

function Decor.releaseCart()
    if not dragged then return end

    local key = dragged
    local spot = cartSpot[key]
    local object = carts[key]
    local ped = PlayerPedId()
    local coords, heading

    -- Cleared first: the carrying thread has to be gone before the cart is put
    -- down, or it moves it right back the next frame.
    dragged = nil
    holders[key] = nil
    stopPushing(ped)

    if object and DoesEntityExist(object) then
        local turn = Config.Decor.toolCart.carryHeading or 0.0

        SetEntityCollision(object, true, true)
        FreezeEntityPosition(object, false)
        SetEntityHeading(object, GetEntityHeading(ped) + turn)
        PlaceObjectOnGroundProperly(object)
        FreezeEntityPosition(object, true)

        coords = GetEntityCoords(object)
        heading = GetEntityHeading(object)
    end

    refreshCartZone(key)
    Notify.info('tools.cart_parked')

    if not spot or not coords then return end

    -- The spot is settled on the ground first and reported afterwards, so what
    -- everybody else gets is the place the cart actually came to rest.
    TE.callback.await('te_mechanic:cartPark', spot.workshop, spot.index,
        { x = coords.x, y = coords.y, z = coords.z }, heading)
end

function Decor.remove()
    -- No parking here, only letting go: the resource is going down, and telling
    -- the server where the cart stands would be a call nobody is left to answer.
    -- The server hears about it through cartDrop and clears the holder.
    if dragged then
        holders[dragged] = nil
        dragged = nil
        stopPushing(PlayerPedId())
        TriggerServerEvent('te_mechanic:cartDrop')
    end

    decorList = {}

    running = false
    for key in pairs(hoses) do dropHose(key) end
    for key in pairs(parts) do removeParts(key) end

    for key, object in pairs(objects) do
        if DoesEntityExist(object) then
            SetEntityAsMissionEntity(object, true, true)
            DeleteObject(object)
        end
        if carts[key] then Target.remove(cartZoneName(key)) end

        objects[key] = nil
        carts[key] = nil
        cartSpot[key] = nil
        holders[key] = nil
    end
end

-- The oil tub is not furniture: it stands under the car for as long as the oil
-- is draining and goes away with the step.
local oilTub = nil

function Decor.showOilTub(vehicle, serviceId)
    local config = Config.Decor.oilTub
    if not config or not config.services[serviceId] then return end
    if not vehicle or vehicle == 0 then return end

    Decor.hideOilTub()

    local offset = config.offset
    local coords = GetOffsetFromEntityInWorldCoords(vehicle, offset.x, offset.y, offset.z)

    oilTub = spawn(config.model, coords, GetEntityHeading(vehicle), 0.0)
end

function Decor.hideOilTub()
    if not oilTub then return end

    if DoesEntityExist(oilTub) then
        SetEntityAsMissionEntity(oilTub, true, true)
        DeleteObject(oilTub)
    end
    oilTub = nil
end

-- Every cart the server knows about, applied to the local copies. A player who
-- joins while somebody is already pushing one has to see it in his hands, not
-- back at its parking spot.
AddStateBagChangeHandler(BAG, 'global', function(_, _, value)
    if type(value) ~= 'table' then return end

    for key in pairs(carts) do
        Decor.applyCartState(key, value)
    end
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    CreateThread(function()
        while not NetworkIsSessionStarted() or not DoesEntityExist(PlayerPedId()) do
            Wait(500)
        end

        TE.waitForBridge() -- the tool carts get targets, see client/stations/targets.lua
        Decor.create()

        if Config.Decor.enabled then
            running = true
            CreateThread(hoseLoop)
            CreateThread(lightLoop)
        end
    end)
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    Decor.remove()
    Decor.hideOilTub()
end)
