-- State, blips, markers and the shells.
--
-- AllHouses is the catalogue from the server, OwnedHouses the state of the allocated houses. Both come in as a
-- whole table; then blips and markers are set anew. That happens rarely enough not to break it down any finer.

RES = GetCurrentResourceName()

AllHouses = {}
OwnedHouses = {}

InsideHouse = false
CurrHouse = nil
IsMenuOpen = false
IsUIOpen = false

-- Position before a viewing. Only then the player is put back there on leaving instead of in front of the front
-- door.
ViewingReturn = nil

local blips = {}
local markers = {}
local shells = {}

--- Only gives up the focus when none of the UIs still needs it. House UI, menu, input form and game live on the
--- same page and share it.
function ReleaseNuiFocus()
    if IsUIOpen or Menu.IsOpen() or Games.IsRunning() or InputPending() then return end

    DropNuiFocus()
end

function GetHouseOwner(houseId)
    return OwnedHouses[houseId]
end

function GetCatalog(houseId)
    return AllHouses[houseId]
end

--- The points in the interior. They belong to the house, not to the interior type - a house keeps the points it
--- was created with. Plant and power meter may be missing, then the house does not have them; the defect spots
--- come as a list, even when none are set.
function GetInterior(houseId)
    local house = AllHouses[houseId]
    if not house then return nil end

    return {
        door     = house.door,
        wardrobe = house.wardrobe,
        menu     = house.menu,
        robbery  = house.robbery,
        plant    = house.plant,
        power    = house.power,
        damage   = house.damage or {},
    }
end

-- The identifier only changes with the character, so it is fetched once.
local myIdentifier

function MyIdentifier()
    if myIdentifier then return myIdentifier end

    local player = FW.GetPlayerData()
    myIdentifier = player and player.identifier

    return myIdentifier
end

function HasHouseAccess(info)
    if not info then return false end

    local identifier = MyIdentifier()

    if info.owner == identifier or not info.locked then return true end

    for _, key in ipairs(info.keys or {}) do
        local id = type(key) == 'table' and key.identifier or key
        if id == identifier then return true end
    end

    return false
end

--- The same rule as Housing.HasAccess on the server: owner or key. Wherever it is about the state of the house,
--- that is the right question - HasHouseAccess also lets anyone into an unlocked house.
function HasHouseKey(info)
    if not info then return false end

    local identifier = MyIdentifier()
    if not identifier then return false end

    if info.owner == identifier then return true end

    for _, key in ipairs(info.keys or {}) do
        local id = type(key) == 'table' and key.identifier or key
        if id == identifier then return true end
    end

    return false
end

function CanInteract(allowVehicle)
    if IsMenuOpen or IsUIOpen or IsNuiFocused() then
        return false, Lang.common.busy_menu
    end

    local ped = PlayerPedId()
    if IsEntityDead(ped) then
        return false, Lang.common.busy_dead
    end

    if not allowVehicle and IsPedInAnyVehicle(ped, false) then
        return false, Lang.common.busy_vehicle
    end

    return true
end

function GetOwnerDate(keys)
    for _, key in ipairs(keys or {}) do
        if type(key) == 'table' and key.access == 'owner' then
            return key.date or Lang.common.unknown
        end
    end

    return Lang.common.unknown
end

--- #RRGGBB into the three channels DrawMarker wants.
local function hexToRgb(hex)
    if type(hex) ~= 'string' then return 255, 255, 255 end

    local r, g, b = hex:match('^#(%x%x)(%x%x)(%x%x)$')
    if not r then return 255, 255, 255 end

    return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
end

local function markerSpec(coords, label, onSelect, icon, garage, more)
    local cfg = Config.Marker
    local r, g, b = hexToRgb(cfg.colour)

    return {
        coords   = coords,
        type     = cfg.type,
        size     = cfg.size,
        height   = cfg.height,
        color    = { r = r, g = g, b = b, a = cfg.alpha },
        -- The points are the middle of the body, read with GetEntityCoords. The arrow should hover at this height, the
        -- default offset put it on the ground.
        zOffset  = 0.0,
        distance = cfg.drawDistance,
        zone     = garage == true,
        radius   = garage and cfg.garageRadius or cfg.interactDistance,
        reach    = garage and cfg.garageReach or cfg.reach,
        bob      = cfg.bob,
        rotate   = cfg.rotate,
        label    = label,
        icon     = icon,
        onSelect = onSelect,
        more     = more,
    }
end

--- Creates markers for a list of points and keeps them in a table of their own, so that they can disappear one
--- by one. label is shown in the target eye, icon is a Font Awesome class and may be missing. garage takes the
--- further dimensions of the garage point, more = further options at the same spot (World.Marker).
function AddMarker(bucket, coords, label, onSelect, icon, garage, more)
    local handle = World.Marker(markerSpec(coords, label, onSelect, icon, garage, more))
    bucket[#bucket + 1] = handle

    return handle
end

function ClearMarkers(bucket)
    for i = 1, #bucket do
        bucket[i]:Remove()
    end

    for i = #bucket, 1, -1 do
        bucket[i] = nil
    end
end

local function openHouseMarker(houseId)
    local ok, reason = CanInteract()
    if not ok then
        return Notify({ description = reason, type = 'error' })
    end

    if not GetHouseOwner(houseId) then
        -- A free property has no house menu. The agent still gets to the plot here, everyone else gets the hint.
        if HasAgentTools() then return OpenAgentDoorMenu(houseId) end

        return Notify({ description = Lang.house.free:format(houseId), type = 'info' })
    end

    OpenHouseMenu(houseId)
end

local function openGarageMarker(houseId)
    -- No vehicle check: te_garage only parks when the player sits in the driver's seat.
    local ok, reason = CanInteract(true)
    if not ok then
        return Notify({ description = reason, type = 'error' })
    end

    local info = GetHouseOwner(houseId)
    if not info or not HasHouseAccess(info) then
        local garageId = ('house_%s'):format(houseId)
        if GetResourceState('te_garage') == 'started' and exports.te_garage:HallInviteFor(garageId) then
            return exports.te_garage:HallVisit(garageId)
        end
        if IsHousingAgent() then return OpenGarageMenu(houseId, true) end
        return Notify({ description = Lang.house.garage_denied, type = 'error' })
    end

    OpenGarageMenu(houseId)
end

local KEY_PARK, KEY_DRIVE_IN = 38, 47

local function garageInReach(pc)
    local reach = Config.Marker.garageReach or 8.0
    local best, bestDist
    for houseId, data in pairs(AllHouses) do
        local g = data.garage
        if g then
            local d = #(pc - vec3(g.x, g.y, g.z))
            if d <= reach and (not bestDist or d < bestDist) and HasHouseKey(GetHouseOwner(houseId)) then
                best, bestDist = houseId, d
            end
        end
    end
    return best
end

CreateThread(function()
    local shownFor, hasHall, text = nil, false, nil
    -- The text is shown again every 250 ms, not every frame (export of te_garage): a higher-priority text that
    -- pushed it out and is gone again lets it reappear from there.
    local nextShow = 0
    local mine = false   -- the key is ours: nobody else's hint is stronger, no window is open

    local function hide()
        if text then exports.te_garage:HideHouseText() end
        shownFor, hasHall, text = nil, false, nil
        nextShow, mine = 0, false
    end

    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local houseId = nil

        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and not InsideHouse and not IsMenuOpen
            and GetResourceState('te_garage') == 'started' and not exports.te_garage:HallCurrent() then
            houseId = garageInReach(GetEntityCoords(veh))
        end

        if not houseId then
            if shownFor then hide() end
        else
            sleep = 0
            if shownFor ~= houseId then
                hide()
                local info = TE.callback.await('garage:info', houseId) or {}
                shownFor, hasHall = houseId, info.hall ~= nil
                text = hasHall and (Lang.garage.key_park .. '  \n' .. Lang.garage.key_drive) or Lang.garage.key_park
            end
            local now = GetGameTimer()
            if now >= nextShow then
                nextShow = now + 250
                mine = exports.te_garage:ShowHouseText(text)
            end

            local garageId = ('house_%s'):format(houseId)
            if mine and IsControlJustReleased(0, KEY_PARK) then
                hide()
                exports.te_garage:ParkVehicle(garageId)
                Wait(1500)
            elseif mine and hasHall and IsControlJustReleased(0, KEY_DRIVE_IN) then
                hide()
                exports.te_garage:HallDriveIn(garageId)
                Wait(1500)
            end
        end

        Wait(sleep)
    end
end)

--- The markers in front of the houses. In the interior they are cleared away: the bucket separates the players,
--- but not the drawn markers, and some interiors lie right above someone else's house entrance.
function RefreshMarkers()
    ClearMarkers(markers)
    if InsideHouse then return end

    for houseId, data in pairs(AllHouses) do
        if data.enter then
            AddMarker(markers, vec3(data.enter.x, data.enter.y, data.enter.z), Lang.house.marker_house,
                function() openHouseMarker(houseId) end)
        end

        if data.garage then
            AddMarker(markers, vec3(data.garage.x, data.garage.y, data.garage.z), Lang.house.marker_garage,
                function() openGarageMarker(houseId) end, 'fa-solid fa-warehouse', true)
        end
    end
end

local function blipStyle(houseId, identifier, isAgent)
    local info = OwnedHouses[houseId]

    if not info then
        return isAgent and Config.Blips.free or nil, Lang.house.blip_free
    end

    if info.owner == identifier then
        return Config.Blips.personal, Lang.house.blip_personal
    end

    for _, key in ipairs(info.keys or {}) do
        local id = type(key) == 'table' and key.identifier or key
        if id == identifier then
            return Config.Blips.key, Lang.house.blip_key
        end
    end

    return isAgent and Config.Blips.owned or nil, Lang.house.blip_owned
end

function RefreshBlips()
    for i = 1, #blips do blips[i]:Remove() end
    for i = #blips, 1, -1 do blips[i] = nil end

    local data = FW.GetPlayerData()
    if not data then return end

    local identifier = data.identifier
    local isAgent = data.job and data.job.name == Config.Agents.job

    for houseId, house in pairs(AllHouses) do
        if Config.Blips.enabled and house.enter then
            local style, label = blipStyle(houseId, identifier, isAgent)
            if style then
                blips[#blips + 1] = World.Blip({
                    coords     = vec3(house.enter.x, house.enter.y, house.enter.z),
                    sprite     = style.sprite,
                    color      = style.colour,
                    scale      = style.scale,
                    shortRange = style.shortRange,
                    label      = label,
                })
            end
        end
    end

    local point = Config.Agents.points[1]
    if isAgent and point and Config.Agents.blip.enabled then
        blips[#blips + 1] = World.Blip({
            coords     = vec3(point.x, point.y, point.z),
            sprite     = Config.Agents.blip.sprite,
            color      = Config.Agents.blip.colour,
            scale      = Config.Agents.blip.scale,
            shortRange = Config.Agents.blip.shortRange,
            label      = Lang.house.blip_agency,
        })
    end
end

--- Clears away the shell the player stood in.
-- To the game a shell is not an interior but an object below the map: the sun therefore casts the shadows of the
-- houses above it onto its floor. As long as the player stands in a shell, sun shadows are switched off for them
-- (Config.Shells.sunShadows). The light of the shell itself and of the lamps stays.
local shadowsOff = false

local function sunShadows(on)
    if on then
        if not shadowsOff then return end
        shadowsOff = false

        CascadeShadowsInitSession()
        return
    end

    if Config.Shells.sunShadows or shadowsOff then return end
    shadowsOff = true

    CreateThread(function()
        -- Set again once a second: other scripts and the game itself reset the shadows on weather and camera changes.
        while shadowsOff do
            CascadeShadowsSetCascadeBoundsScale(0.0)
            Wait(1000)
        end
    end)
end

function RemoveShell()
    for i = #shells, 1, -1 do
        if DoesEntityExist(shells[i]) then DeleteEntity(shells[i]) end
        shells[i] = nil
    end

    sunShadows(true)
end

--- true when the house stands in a shell whose model the game does not know (its pack is not installed or not
--- started). Such a house cannot be entered until the operator streams the shell.
function ShellMissing(house)
    if not house or not house.shell_spawn or not house.interior_id then return false end

    local model = joaat(house.interior_id)
    return not IsModelInCdimage(model) or not IsModelValid(model)
end

--- Builds the shell of a house if it has one. It is a local object and only stands while the player is in this
--- house - every client builds at most one. Returns true when it stands or the house does not need one; on failure
--- false and the reason: 'missing' (model not streamed) or 'load' (model did not load or spawn).
function SpawnShell(house)
    RemoveShell()

    if not house or not house.shell_spawn or not house.interior_id then return true end

    if ShellMissing(house) then return false, 'missing' end
    local model = joaat(house.interior_id)

    RequestModel(model)

    local giveUp = GetGameTimer() + 8000
    while not HasModelLoaded(model) and GetGameTimer() < giveUp do Wait(10) end

    if not HasModelLoaded(model) then return false, 'load' end

    local at = house.shell_spawn
    local obj = CreateObjectNoOffset(model, at.x, at.y, at.z, false, false, false)

    SetModelAsNoLongerNeeded(model)
    if obj == 0 then return false, 'load' end

    local rot = house.shell_rot
    if rot then
        SetEntityRotation(obj, (rot.x or rot[1]) + 0.0, (rot.y or rot[2]) + 0.0, (rot.z or rot[3]) + 0.0, 0, true)
    end

    FreezeEntityPosition(obj, true)
    shells[1] = obj

    sunShadows(false)

    return true
end

-- Shells whose model is not streamed fall out of the lists (Config.Shells.usable). Once after joining, the client
-- tells the server which ones, so the server console says why an agent does not see them.
CreateThread(function()
    Wait(15000)

    local missing = {}
    for _, shell in ipairs(Config.Shells.list or {}) do
        if not Config.Shells.available(shell) then missing[#missing + 1] = shell.id end
    end

    if #missing > 0 then TriggerServerEvent('te_housing:shells:missing', missing) end
end)

--- The message for a shell that could not be built (reason from SpawnShell).
function NotifyShellFailed(reason)
    Notify({
        description = reason == 'missing' and Lang.house.shell_unavailable or Lang.house.shell_missing,
        type = 'error',
    })
end

RegisterNetEvent('te_housing:houses:catalog', function(catalog)
    AllHouses = catalog or {}

    CreateThread(function()
        RefreshMarkers()
        RefreshBlips()
    end)
end)

RegisterNetEvent('te_housing:houses:owned', function(owned)
    OwnedHouses = owned or {}
    RefreshBlips()
    -- client/house/house.lua loads after this file; on the first state the function does not exist yet, and then
    -- nobody is inside either.
    if RefreshInteriorMarkers then RefreshInteriorMarkers() end
end)

FW.OnJobChange(function()
    RefreshBlips()
end)

-- On login, catalogue and house state may arrive before the player data; then RefreshBlips has no identifier yet
-- and no blip would appear.
FW.OnPlayerLoaded(function()
    myIdentifier = nil
    RefreshBlips()
end)

-- After a restart while the server is running, the server does not know when the handlers above are in place.
-- So the client fetches catalogue and house state itself. On join the server still drops the request, there
-- OnPlayerLoaded takes over.
CreateThread(function()
    -- After `restart te_bridge` this client may start te_housing before te_bridge: the answer builds target
    -- points (addTargetPoint & co.), so ask only once te_bridge runs.
    TE.waitForBridge()
    TriggerServerEvent('te_housing:houses:request')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    RemoveShell()

    for i = 1, #blips do blips[i]:Remove() end
    ClearMarkers(markers)

    -- The bucket deliberately stays: whoever stands in the house would otherwise land in the normal world in the
    -- middle of the interior. On the next start the server sets it right again through Housing.RestorePlayer.
    SetNuiFocus(false, false)
end)
