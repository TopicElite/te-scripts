-- The build mode: buy pieces from the catalogue and place them, move placed pieces, store or
-- sell them - outside on the plot or inside the house.
--
-- Building uses a free camera. The UI (html/public/js/builder.js) shows the stock and draws the
-- handles for moving and rotating on top of the game; for that it gets the camera's position in
-- every frame in which something has moved. The mouse belongs to the UI, the keyboard to both:
-- WASD, Q and E fly, the right mouse button turns the view.
--
-- What is here is controls. Whether a piece may stand at a spot is decided by
-- server/furniture/props.lua when placing it; the check here only colours the display.

Builder = {}

local OUTSIDE, INSIDE = 0, 1

local cfg = Config.Props

-- { houseId, area, cam, pos, pitch, yaw, target, sent }
-- target = { id, model, entity, isNew, origin = pose, pose = { x, y, z, rx, ry, rz } }
local session = nil

-- model name -> catalogue row
local entries

local function entryOf(model)
    if not entries then
        entries = {}

        for _, category in ipairs(Config.Catalog or {}) do
            for _, item in ipairs(category.items or {}) do entries[item.model] = item end
        end
    end

    return entries[model]
end

-- The catalogue for the UI: without rewards (reward = true), which cannot be bought. Stored
-- rewards still show up in the stock.
local shopList
local shopStamp

local function priceOf(model)
    return Economy.Price(Economy.FurnitureKey(model))
end

local function shopCatalog()
    if shopList and shopStamp == Economy.Stamp() then return shopList end

    shopList = {}
    shopStamp = Economy.Stamp()

    for _, category in ipairs(Config.Catalog or {}) do
        local items = {}

        for _, item in ipairs(category.items or {}) do
            local price = not item.reward and priceOf(item.model)
            if price then
                local copy = {}
                for key, value in pairs(item) do copy[key] = value end
                copy.price = price
                items[#items + 1] = copy
            end
        end

        if #items > 0 then
            local copy = {}
            for key, value in pairs(category) do copy[key] = value end
            copy.items = items
            shopList[#shopList + 1] = copy
        end
    end

    return shopList
end

local function labelOf(model)
    local entry = entryOf(model)

    return entry and entry.label or model
end

--- What selling a piece brings in.
local function worth(model)
    local entry = entryOf(model)

    local price = entry and not entry.reward and priceOf(entry.model)
    return price and math.floor(price * cfg.sellBack) or 0
end

--- Owner, or a key with the right to furnish. The same rule as Housing.Perm(..., 'build') on
--- the server, which decides in the end.
function MayBuildAsResident(houseId)
    local info = GetHouseOwner(houseId)
    local identifier = MyIdentifier()
    if not info or not identifier then return false end

    if info.owner == identifier then return true end

    for _, key in ipairs(info.keys or {}) do
        if type(key) == 'table' and key.identifier == identifier then
            if type(key.perms) == 'table' then return key.perms.build == true end

            -- A key from the time of key stages: what its stage was allowed to do.
            local legacy = Config.KeyLegacy[key.access or 'key']

            return legacy ~= nil and legacy.build == true
        end
    end

    return false
end

--- A resident with the right 'build', or an employee of the real estate office (IsPropStaff), who
--- edits what stands in every assigned house.
function MayBuildHouse(houseId)
    if MayBuildAsResident(houseId) then return true end

    return GetHouseOwner(houseId) ~= nil and IsPropStaff()
end

-- --------------------------------------------------------------------- Maths

local function basis(pitch, yaw)
    local p, y = math.rad(pitch), math.rad(yaw)
    local forward = vec3(-math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p))
    local right = vec3(math.cos(y), math.sin(y), 0.0)
    local up = vec3(
        right.y * forward.z - right.z * forward.y,
        right.z * forward.x - right.x * forward.z,
        right.x * forward.y - right.y * forward.x)

    return forward, right, up
end

--- Is the spot within the radius of the front door? extra widens it by that many metres.
local function nearDoor(x, y, z, extra)
    local enter = session.enter
    if not enter then return false end

    local reach = Config.Camera.radius + (extra or 0.0)
    local dx, dy, dz = x - enter.x, y - enter.y, z - enter.z

    return dx * dx + dy * dy + dz * dz <= reach * reach
end

--- May this model stand at this spot? Only for the display; the rules are those of
--- server/furniture/props.lua.
local function valid(model, x, y, z)
    local entry = entryOf(model)

    if entry and entry.camera then
        return session.area == OUTSIDE and nearDoor(x, y, z)
    end

    if session.area == OUTSIDE then return InHousePlot(session.houseId, x, y, z) end

    local door = session.door
    local dx, dy, dz = x - door.x, y - door.y, z - door.z

    return dx * dx + dy * dy + dz * dz <= cfg.insideReach * cfg.insideReach
end

--- May the build camera be here? Outside on the plot including its margin or within the radius
--- of the front door, inside within reach of the exit.
local function camAllowed(x, y, z)
    if session.area == OUTSIDE then
        local plot = session.plot

        if plot and z >= plot.minZ and z <= plot.maxZ + cfg.camAbove
            and Geometry.Distance(plot.points, x, y) <= Config.Plot.margin then
            return true
        end

        return nearDoor(x, y, z, Config.Plot.margin)
    end

    local door = session.door
    local dx, dy, dz = x - door.x, y - door.y, z - door.z

    return dx * dx + dy * dy + dz * dz <= cfg.insideReach * cfg.insideReach
end

--- A ray from the camera. Returns: hit, spot, object.
local function probe(from, dir, length, ignore)
    local to = from + dir * length
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z,
        1 + 16, ignore or 0, 4)
    local _, hit, coords, _, entity = GetShapeTestResult(handle)

    return hit == 1, coords, entity
end

--- The spot the camera looks at: where the view hits something, otherwise a bit ahead.
local function lookPoint(ignore)
    local forward = basis(session.pitch, session.yaw)
    local hit, coords = probe(session.pos, forward, cfg.placeReach, ignore)

    if hit then return coords end

    return session.pos + forward * 4.0
end

-- ------------------------------------------------------------------- Display

local send = SendToNui

local function targetData()
    local target = session and session.target
    if not target then return nil end

    local p = target.pose

    return {
        id = target.id, label = labelOf(target.model), isNew = target.isNew,
        -- A piece from the catalogue costs money when placed, a placed one brings something back
        -- when sold.
        price = target.buy and priceOf(target.model) or nil,
        worth = not target.isNew and worth(target.model) or nil,
        pose = { p.x, p.y, p.z, p.rx, p.ry, p.rz },
        valid = valid(target.model, p.x, p.y, p.z),
    }
end

local function stockData(stock)
    local placed = {}

    for id, item in pairs(Props.Items(session.houseId, session.area) or {}) do
        placed[#placed + 1] = { id = id, model = item.model, label = labelOf(item.model), worth = worth(item.model) }
    end

    table.sort(placed, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.id < b.id
    end)

    local limit = session.area == OUTSIDE and stock.outside or stock.inside
    local stored = {}

    for _, row in ipairs(stock.stored) do
        stored[#stored + 1] = { model = row.model, label = row.label, count = #row.ids, worth = worth(row.model) }
    end

    session.stored = stock.stored

    return { stored = stored, placed = placed, max = limit.max, bank = stock.bank }
end

local function refresh()
    local run = session
    local stock = TE.callback.await('props:stock', run.houseId)

    if session ~= run or not stock then return end

    send('builder:stock', stockData(stock))
end

-- -------------------------------------------------------------------- Target

local function apply(target)
    local p = target.pose

    SetEntityCoordsNoOffset(target.entity, p.x, p.y, p.z, false, false, false)
    SetEntityRotation(target.entity, p.rx, p.ry, p.rz, 2, true)
end

--- Puts the target down: a new piece disappears, a moved one goes back to its spot as long as
--- nothing was saved.
local function dropTarget(keep)
    local target = session and session.target
    if not target then return end

    session.target = nil

    if target.isNew then
        if DoesEntityExist(target.entity) then DeleteEntity(target.entity) end
    elseif DoesEntityExist(target.entity) then
        if not keep then
            target.pose = target.origin
            apply(target)
        end

        SetEntityAlpha(target.entity, 255, false)
        SetEntityCollision(target.entity, true, true)
    end

    send('builder:target', nil)
end

local function setTarget(target)
    dropTarget()

    SetEntityAlpha(target.entity, 210, false)
    -- Without collision: the view ray should pass through the piece and hit the ground.
    SetEntityCollision(target.entity, false, false)

    session.target = target
    send('builder:target', targetData())
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end

    RequestModel(hash)

    local deadline = GetGameTimer() + cfg.modelWaitMs

    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return false end
        Wait(20)
    end

    return true
end

--- Holds a piece of this model in front of the camera: one from the stock, or - with buy - one
--- from the catalogue that is only bought when placed.
local function take(model, buy)
    local run = session
    local id

    if buy then
        if not entryOf(model) then return end
    else
        for _, row in ipairs(run.stored or {}) do
            if row.model == model then id = row.ids[1] end
        end

        if not id then return end
    end

    local hash = joaat(model)

    if not loadModel(hash) then
        return Notify({ description = Lang.builder.no_model, type = 'error' })
    end

    if session ~= run then return SetModelAsNoLongerNeeded(hash) end

    local at = lookPoint()
    local entity = CreateObjectNoOffset(hash, at.x, at.y, at.z, false, false, false)

    SetModelAsNoLongerNeeded(hash)
    if entity == 0 then return end

    FreezeEntityPosition(entity, true)

    local pose = { x = at.x, y = at.y, z = at.z, rx = 0.0, ry = 0.0, rz = (session.yaw + 180.0) % 360.0 }

    setTarget({ id = id, model = model, entity = entity, isNew = true, buy = buy, pose = pose })
    apply(session.target)
end

--- Selects a placed piece for moving.
local function select(id)
    local items = Props.Items(session.houseId, session.area)
    local item = items and items[id]

    if not item or not item.entity or not DoesEntityExist(item.entity) then return end
    if session.target and session.target.id == id then return end

    local pose = { x = item.x, y = item.y, z = item.z, rx = item.rx, ry = item.ry, rz = item.rz }

    setTarget({ id = id, model = item.model, entity = item.entity, isNew = false,
        origin = pose, pose = { x = pose.x, y = pose.y, z = pose.z, rx = pose.rx, ry = pose.ry, rz = pose.rz } })
end

local function moved()
    apply(session.target)
    send('builder:target', targetData())
end

-- -------------------------------------------------------------------- Camera

local function clamp(value, low, high)
    return value < low and low or (value > high and high or value)
end

local function fly()
    local frame = GetFrameTime()

    -- View: only while the right mouse button is held, otherwise the mouse belongs to the handles.
    if IsDisabledControlPressed(0, 25) then
        session.yaw = (session.yaw - GetDisabledControlNormal(0, 1) * cfg.camLook) % 360.0
        session.pitch = clamp(session.pitch - GetDisabledControlNormal(0, 2) * cfg.camLook, -89.0, 89.0)
    end

    local forward, right = basis(session.pitch, session.yaw)
    local speed = cfg.camSpeed * frame

    if IsDisabledControlPressed(0, 21) then speed = speed * 3.0 end   -- Shift
    if IsDisabledControlPressed(0, 19) then speed = speed * 0.25 end  -- Alt

    local ahead = GetDisabledControlNormal(0, 32) - GetDisabledControlNormal(0, 33)
    local side = GetDisabledControlNormal(0, 35) - GetDisabledControlNormal(0, 34)
    local rise = (IsDisabledControlPressed(0, 38) and 1.0 or 0.0) - (IsDisabledControlPressed(0, 44) and 1.0 or 0.0)

    -- Whoever types in the search field does not fly.
    if session.typing then ahead, side, rise = 0.0, 0.0, 0.0 end

    local step = forward * (ahead * speed) + right * (side * speed) + vec3(0.0, 0.0, rise * speed)
    local pos = session.pos

    -- Axis by axis: at the border the camera slides along instead of getting stuck.
    if step.x ~= 0.0 and camAllowed(pos.x + step.x, pos.y, pos.z) then pos = vec3(pos.x + step.x, pos.y, pos.z) end
    if step.y ~= 0.0 and camAllowed(pos.x, pos.y + step.y, pos.z) then pos = vec3(pos.x, pos.y + step.y, pos.z) end
    if step.z ~= 0.0 and camAllowed(pos.x, pos.y, pos.z + step.z) then pos = vec3(pos.x, pos.y, pos.z + step.z) end

    session.pos = pos

    SetCamCoord(session.cam, pos.x, pos.y, pos.z)
    SetCamRot(session.cam, session.pitch, 0.0, session.yaw, 2)
    SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)

    -- The UI only redraws when the camera has moved.
    local sent = session.sent

    if not sent or sent.x ~= pos.x or sent.y ~= pos.y or sent.z ~= pos.z
        or sent.pitch ~= session.pitch or sent.yaw ~= session.yaw then
        session.sent = { x = pos.x, y = pos.y, z = pos.z, pitch = session.pitch, yaw = session.yaw }

        send('builder:cam', {
            p = { pos.x, pos.y, pos.z },
            f = { forward.x, forward.y, forward.z },
            fov = cfg.camFov,
        })
    end
end

-- --------------------------------------------------------- Open and close

local function shut()
    local run = session
    if not run then return end

    dropTarget()
    session = nil
    World.PauseTargets(false)

    RenderScriptCams(false, true, 300, true, false)
    DestroyCam(run.cam, false)
    ClearFocus()

    FreezeEntityPosition(PlayerPedId(), false)

    SetNuiFocusKeepInput(false)
    DropNuiFocus()
    send('builder:close')

    IsMenuOpen = false
end

OnNuiTimeout(shut)

-- The house garage the player is standing in right now (te_garage reports entering and leaving).
-- There is a point for furnishing at the hall entrance.
garageHall = nil
local garageMarkers = {}

AddEventHandler('te_garage:hall:entered', function(info)
    ClearMarkers(garageMarkers)
    if type(info) ~= 'table' or not info.houseId or not info.deco then
        garageHall = nil
        return
    end

    garageHall = {
        houseId = tostring(info.houseId), deco = tonumber(info.deco), mine = info.mine == true,
        entry = info.entry,
    }

    local area = Config.Garage.decoBase + garageHall.deco
    Props.EnterGarage(garageHall.houseId, area)

    if ((garageHall.mine and MayBuildAsResident(garageHall.houseId)) or IsPropStaff()) and info.entry then
        AddMarker(garageMarkers, vec3(info.entry.x, info.entry.y, info.entry.z), Lang.garage.build, function()
            CreateThread(function() Builder.Open(garageHall.houseId, area) end)
        end, 'fa-solid fa-couch')
    end
end)

AddEventHandler('te_garage:hall:left', function()
    ClearMarkers(garageMarkers)
    if session and session.area >= Config.Garage.decoBase then Builder.Close() end
    Props.LeaveGarage()
    garageHall = nil
end)

function Builder.Close()
    shut()
end

function Builder.IsOpen()
    return session ~= nil
end

--- Opens the build mode for a house. area: 0 outside, 1 inside.
function Builder.Open(houseId, area)
    if session or not CanInteract() then return end

    local house = AllHouses[houseId]
    if not house then return end

    local inGarage = area >= Config.Garage.decoBase
    if not inGarage and not MayBuildHouse(houseId) then
        return Notify({ description = Lang.keys.no_build, type = 'error' })
    end
    if inGarage and not (garageHall and ((garageHall.mine and MayBuildAsResident(houseId)) or IsPropStaff())) then
        return Notify({ description = Lang.keys.no_build, type = 'error' })
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)

    if area == OUTSIDE then
        -- Without a plot, outside there is still the radius of the front door: cameras hang there.
        local enter = house.enter
        local atDoor = enter and #(coords - vec3(enter.x, enter.y, enter.z)) <= Config.Camera.radius

        if not atDoor and not InHousePlot(houseId, coords.x, coords.y, coords.z) then
            return Notify({ description = house.plot and Lang.builder.enter_plot or Lang.builder.at_door, type = 'error' })
        end
    elseif area >= Config.Garage.decoBase then
        if not garageHall or garageHall.houseId ~= houseId or Config.Garage.decoBase + garageHall.deco ~= area then
            return
        end
    elseif not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then
        return
    end

    local stock = TE.callback.await('props:stock', houseId, area)
    if session then return end

    if not stock then
        return Notify({ description = Lang.keys.no_build, type = 'error' })
    end

    local interior = area == INSIDE and GetInterior(houseId) or nil
    local door = interior and interior.door or (inGarage and garageHall and garageHall.entry) or nil
    local start = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)

    session = {
        houseId = houseId, area = area,
        plot = house.plot, door = door, enter = house.enter,
        pos = vec3(start.x, start.y, start.z), pitch = rot.x, yaw = rot.z,
    }

    -- Otherwise the view ray would hit the target objects at the arrows while placing.
    World.PauseTargets(true)

    -- The game camera can be outside, say behind a wall or beyond the border. Then the build
    -- camera starts above the player.
    if not camAllowed(session.pos.x, session.pos.y, session.pos.z) then
        session.pos = vec3(coords.x, coords.y, coords.z + 1.0)
    end

    session.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', session.pos.x, session.pos.y, session.pos.z,
        session.pitch, 0.0, session.yaw, cfg.camFov, false, 2)

    SetCamActive(session.cam, true)
    RenderScriptCams(true, true, 300, true, false)
    FreezeEntityPosition(ped, true)

    IsMenuOpen = true

    local data = stockData(stock)
    data.title = Lang.builder.title:format(houseId)
    data.sub = area == OUTSIDE and Lang.builder.sub_outside or (inGarage and Lang.garage.builder_sub or Lang.builder.sub_inside)
    data.outside = area == OUTSIDE
    -- Without a plot, outside only what belongs at the door can be hung up.
    data.doorOnly = area == OUTSIDE and house.plot == nil
    -- An employee buys nothing: the UI hides the catalogue and deletes instead of selling. The
    -- server refuses the purchase anyway.
    data.staff = stock.staff == true
    data.catalog = shopCatalog()
    data.music = cfg.music

    send('builder:open', data)
    TakeNuiFocus(true)

    local run = session

    CreateThread(function()
        while session == run do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)   -- radio and voice stay

            if IsEntityDead(PlayerPedId()) or (area == INSIDE and not InsideHouse) or (inGarage and not garageHall) then
                shut()
                break
            end

            fly()
            Wait(0)
        end
    end)
end

-- ---------------------------------------------------------------------- UI

local function on(name, handler)
    RegisterNUICallback('builder/' .. name, function(data, cb)
        cb({})
        if session then handler(data or {}) end
    end)
end

on('close', shut)
on('cancel', function() dropTarget() end)
on('take', function(data) if type(data.model) == 'string' then take(data.model, data.buy == true) end end)
on('typing', function(data) session.typing = data.on == true end)
on('select', function(data) select(math.tointeger(data.id) or -1) end)

-- The handles were moved.
on('pose', function(data)
    local target = session.target
    if not target then return end

    for _, key in ipairs({ 'x', 'y', 'z', 'rx', 'ry', 'rz' }) do
        local value = tonumber(data[key])
        if not value or value ~= value then return end
        target.pose[key] = value + 0.0
    end

    apply(target)

    local ok = valid(target.model, target.pose.x, target.pose.y, target.pose.z)

    if ok ~= target.shownValid then
        target.shownValid = ok
        send('builder:valid', ok)
    end
end)

-- Click into the world: if a piece of this house stands there, it gets selected. x and y run
-- from -1 to 1 across the picture, y upwards.
on('pick', function(data)
    local x, y = tonumber(data.x), tonumber(data.y)
    if not x or not y then return end

    local forward, right, up = basis(session.pitch, session.yaw)
    local half = math.tan(math.rad(cfg.camFov) / 2)
    local dir = forward + right * (x * half * GetAspectRatio(false)) + up * (y * half)
    local length = #dir

    local hit, _, entity = probe(session.pos, dir / length, 80.0)
    if not hit or entity == 0 then return end

    for id, item in pairs(Props.Items(session.houseId, session.area) or {}) do
        if item.entity == entity then return select(id) end
    end
end)

-- Fetch the target to where the camera looks.
on('fetch', function()
    local target = session.target
    if not target then return end

    local at = lookPoint(target.entity)

    target.pose.x, target.pose.y, target.pose.z = at.x, at.y, at.z
    moved()
end)

-- Put the target on the ground and straighten it.
on('ground', function()
    local target = session.target
    if not target then return end

    target.pose.rx, target.pose.ry = 0.0, 0.0
    apply(target)
    PlaceObjectOnGroundProperly(target.entity)

    local coords = GetEntityCoords(target.entity)

    target.pose.x, target.pose.y, target.pose.z = coords.x, coords.y, coords.z
    moved()
end)

on('confirm', function()
    local run, target = session, session.target
    if not target or target.busy then return end

    target.busy = true

    local ok

    if target.buy then
        ok = TE.callback.await('props:buy', run.houseId, target.model, run.area, target.pose,
            math.floor(tonumber(priceOf(target.model)) or -1))
    else
        ok = TE.callback.await('props:put', run.houseId, target.id, run.area, target.pose)
    end

    target.busy = nil
    if session ~= run or run.target ~= target then return end

    -- Refused: the server has reported the reason, the piece stays in hand.
    if not ok then return end

    -- client/furniture/props.lua spawns the placed piece from the server's message.
    dropTarget(true)
    refresh()
end)

on('store', function()
    local run, target = session, session.target
    if not target or target.busy then return end

    if target.isNew then return dropTarget() end

    target.busy = true

    local ok = TE.callback.await('props:store', run.houseId, target.id)

    target.busy = nil
    if session ~= run or run.target ~= target then return end
    if not ok then return end

    -- client/furniture/props.lua has removed the object itself with the server's message.
    session.target = nil
    send('builder:target', nil)
    refresh()
end)

-- Sell: the placed piece in hand, or - with model - one from the stock.
on('sell', function(data)
    local run, target = session, session.target
    local id

    if type(data.model) == 'string' then
        for _, row in ipairs(run.stored or {}) do
            if row.model == data.model then id = row.ids[1] end
        end

        -- If exactly this piece is in hand right now, it goes back first.
        if target and target.id == id then dropTarget() end
    elseif target and not target.isNew and not target.busy then
        id = target.id
        target.busy = true
    end

    if not id then return end

    local ok = TE.callback.await('props:sell', run.houseId, id)

    if session ~= run then return end

    if run.target and run.target.id == id then
        run.target.busy = nil

        if ok then
            -- client/furniture/props.lua has removed the object itself with the server's message.
            session.target = nil
            send('builder:target', nil)
        end
    end

    if ok then refresh() end
end)

-- ------------------------------------------------------------------- Entry

--- Opens the build mode where the player stands: in the house or on the plot of a house they
--- may furnish.
function Builder.OpenHere()
    if garageHall then
        return Builder.Open(garageHall.houseId, Config.Garage.decoBase + garageHall.deco)
    end

    if InsideHouse and CurrHouse then
        return Builder.Open(CurrHouse.house_id, INSIDE)
    end

    local coords = GetEntityCoords(PlayerPedId())

    for houseId in pairs(OwnedHouses) do
        local enter = AllHouses[houseId] and AllHouses[houseId].enter
        local atDoor = enter and #(coords - vec3(enter.x, enter.y, enter.z)) <= Config.Camera.radius

        if (atDoor or InHousePlot(houseId, coords.x, coords.y, coords.z)) and MayBuildHouse(houseId) then
            return Builder.Open(houseId, OUTSIDE)
        end
    end

    Notify({ description = Lang.builder.nowhere, type = 'error' })
end

TE.command('furnish', function()
    CreateThread(Builder.OpenHere)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RES then shut() end
end)
