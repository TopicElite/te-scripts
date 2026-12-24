-- Entering and leaving, the markers in the interior and the menu in front of the front door.
--
-- The client asks the server to enter and only teleports once it has answered - the bucket is set over there.

local interiorMarkers = {}
local deathWatch = false

-- House from viewing:start; ViewingReturn only counts once the server allows the entry
local viewingHouse

local function teleport(coords)
    local ped = PlayerPedId()

    SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, true)
    if coords.w or coords.h then
        SetEntityHeading(ped, coords.w or coords.h)
    end

    -- Without waiting for the collision the ped falls through the floor in the interior.
    local waited = 0
    while not HasCollisionLoadedAroundEntity(ped) and waited < 3000 do
        Wait(50)
        waited = waited + 50
    end
end

-- How long the place of a dead player is watched after they were put outside.
local SETTLE_MS = 6000

--- The body has to lie in front of the door, not on the roof above it: the game may lift a dead ped to the next free
--- surface, and an ambulance script reviving in the same moment takes over whatever place it finds.
local function holdOnGround(coords)
    CreateThread(function()
        local giveUp = GetGameTimer() + SETTLE_MS

        while GetGameTimer() < giveUp and not InsideHouse do
            Wait(250)

            local ped = PlayerPedId()
            local at = GetEntityCoords(ped)
            local dx, dy = at.x - coords.x, at.y - coords.y

            if dx * dx + dy * dy > 100.0 then return end -- somebody took them along (hospital, admin)
            if math.abs(at.z - coords.z) > 1.8 then
                SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, false, false, false)
            end
        end
    end)
end

--- At the exit: whoever has a garage of their own in the house also goes into it from here.
function HouseDoorMenu(houseId)
    local info = GetResourceState('te_garage') == 'started'
        and TE.callback.await('garage:info', houseId)

    if not info or not info.hall then return LeaveHouse() end

    IsMenuOpen = true
    Menu.Open({
        id = 'te_housing_door',
        title = Lang.house.menu_title:format(houseId),
        options = {
            {
                label = Lang.garage.leave_house,
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                    LeaveHouse()
                end,
            },
            {
                label = Lang.garage.to_garage,
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                    DoScreenFadeOut(400)
                    TriggerServerEvent('te_housing:garage:toGarage', houseId)
                end,
            },
        },
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

local function buildInteriorMarkers(houseId)
    ClearMarkers(interiorMarkers)

    local interior = GetInterior(houseId)
    if not interior then return end

    if interior.door then
        AddMarker(interiorMarkers, vec3(interior.door.x, interior.door.y, interior.door.z),
            Lang.house.marker_exit, function()
                local ok, reason = CanInteract()
                if not ok then return Notify({ description = reason, type = 'error' }) end
                CreateThread(function() HouseDoorMenu(houseId) end)
            end, 'fa-solid fa-door-open', nil, { CameraOption(houseId) })
    end

    -- Wardrobe and stash stand where the residents put them (client/house/spots.lua). Whether someone may use the
    -- stash is decided by the server on opening.
    local spots = HouseSpots(houseId)

    if spots.wardrobe then
        AddMarker(interiorMarkers, vec3(spots.wardrobe.x, spots.wardrobe.y, spots.wardrobe.z),
            Lang.house.marker_closet, function()
                local ok, reason = CanInteract()
                if not ok then return Notify({ description = reason, type = 'error' }) end
                exports.te_bridge:openClothing()
            end, 'fa-solid fa-shirt')
    end

    local function storage(spot, index, label)
        AddMarker(interiorMarkers, vec3(spot.x, spot.y, spot.z), label, function()
            local ok, reason = CanInteract()
            if not ok then return Notify({ description = reason, type = 'error' }) end
            TriggerServerEvent('te_housing:warehouse:open', houseId, index)
        end, 'fa-solid fa-box-open')
    end

    if spots.storage1 then storage(spots.storage1, 1, Lang.spots.marker1) end
    if spots.storage2 then storage(spots.storage2, 2, Lang.spots.marker2) end

    -- If the residents never set up a stash, the burglar finds it at the house menu.
    local info = GetHouseOwner(houseId)

    if not spots.storage1 and info and info.robbing and not HasHouseKey(info) and interior.menu then
        storage(interior.menu, 1, Lang.spots.marker_rob)
    end

    -- The house menu belongs to the residents. Whoever is inside during a burglary without a key does not get to see
    -- it.
    local menuAt = not (info and info.robbing and not HasHouseKey(info)) and HouseSpots(houseId).menu

    if menuAt then
        AddMarker(interiorMarkers, vec3(menuAt.x, menuAt.y, menuAt.z),
            Lang.house.marker_menu, function()
                local ok, reason = CanInteract()
                if not ok then return Notify({ description = reason, type = 'error' }) end

                SetDisplayMenu(true)
                SetTimeout(100, function() SetHouseData(CurrHouse) end)
            end, 'fa-solid fa-sliders')
    end

    ShowUpkeep(houseId)
end

--- Whoever dies in the house is put in front of the door: in the bucket of the house no paramedic finds them.
local function watchDeath()
    if deathWatch or not Config.DeathTeleport then return end
    deathWatch = true

    CreateThread(function()
        while InsideHouse do
            Wait(1000)

            if InsideHouse and IsEntityDead(PlayerPedId()) then
                Notify({ description = Lang.house.died_inside, type = 'error' })
                LeaveHouse(true)
                break
            end
        end

        deathWatch = false
    end)
end

--- After the server's approval: go inside, set the markers.
local function moveInside(houseId)
    CurrHouse = GetCatalog(houseId)
    if not CurrHouse then return end

    local interior = GetInterior(houseId)
    if not interior or not interior.door then return end

    InsideHouse = true
    IsMenuOpen = false

    RefreshMarkers()

    -- First the model, then the player: without a floor they would fall into the void.
    local built, reason = SpawnShell(CurrHouse)
    if not built then
        NotifyShellFailed(reason)
        return LeaveHouse()
    end

    teleport(interior.door)

    -- Blood and bullet holes are client-local and survive the bucket: without this, one would see in house B what
    -- happened in house A with the same interior.
    RemoveDecalsInRange(interior.door.x, interior.door.y, interior.door.z, 30.0)

    buildInteriorMarkers(houseId)
    Props.EnterInside(houseId)
    watchDeath()
end

--- Rebuilds the markers in the house, e.g. when a stash was moved.
function RefreshInteriorMarkers()
    if InsideHouse and CurrHouse then buildInteriorMarkers(CurrHouse.house_id) end
end

function EnterHouse(houseId)
    -- Ask before the server lets the player in: a house whose shell is not streamed would otherwise move them into
    -- the bucket, log the entry and throw them straight out again.
    if ShellMissing(GetCatalog(houseId)) then
        return NotifyShellFailed('missing')
    end

    TriggerServerEvent('te_housing:house:enter', houseId)
end

local function clearInside()
    InsideHouse = false
    IsMenuOpen = false
    CurrHouse = nil

    ClearMarkers(interiorMarkers)
    HideUpkeep()
    RemoveShell()
    CloseHouseCameras()
    Props.LeaveInside()
    -- The check markers from /showhousepoints lie on interior coordinates and would stand there again in the next
    -- house with the same interior.
    ClearPointMarkers()
end

function LeaveHouse(dead)
    local house = CurrHouse

    TriggerServerEvent('te_housing:house:leave')
    clearInside()

    -- Whoever signed during the viewing goes in front of their own door
    if ViewingReturn and house and HasHouseKey(GetHouseOwner(house.house_id)) then
        ViewingReturn = nil
    end

    if ViewingReturn then
        teleport(ViewingReturn)
        ViewingReturn = nil
    elseif house and house.enter then
        teleport(house.enter)
        if dead then holdOnGround(house.enter) end
    end

    RefreshMarkers()
end

-- The way out without the marker: a target or prompt script that fails must never lock anybody in. Only near the exit,
-- so it is no shortcut out of a burglary.
local EXIT_COMMAND_REACH = 10.0
-- Farther away than this nobody is in the house any more, whatever this file still believes.
local GONE_REACH = 100.0

TE.command('leavehouse', function()
    if not InsideHouse or not CurrHouse then return Notify({ description = Lang.house.not_inside, type = 'error' }) end

    local interior = GetInterior(CurrHouse.house_id)
    local door = interior and interior.door
    local distance = door and #(GetEntityCoords(PlayerPedId()) - vec3(door.x, door.y, door.z)) or 0.0

    if distance > GONE_REACH then
        TriggerServerEvent('te_housing:house:leave')
        clearInside()
        return RefreshMarkers()
    end
    if distance > EXIT_COMMAND_REACH then
        return Notify({ description = Lang.house.go_to_exit, type = 'info' })
    end

    LeaveHouse()
end)

-- Another script moved the player out; the server noticed.
RegisterNetEvent('te_housing:house:taken', function(houseId)
    if not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then return end

    ViewingReturn = nil
    clearInside()
    RefreshMarkers()
end)

RegisterNetEvent('te_housing:garage:leftHouse', function()
    clearInside()
end)

AddEventHandler('te_garage:hall:left', function()
    if not InsideHouse then RefreshMarkers() end
end)

RegisterNetEvent('te_housing:house:entered', function(houseId)
    if type(houseId) ~= 'string' then return end

    ViewingReturn = nil
    if viewingHouse == houseId then
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        ViewingReturn = vector4(coords.x, coords.y, coords.z, GetEntityHeading(ped))
    end
    viewingHouse = nil

    moveInside(houseId)
    if IsScreenFadedOut() or IsScreenFadingOut() then DoScreenFadeIn(400) end
end)

-- After a restart or login the player already stands in the bucket of the house; only teleport and markers are
-- added here.
RegisterNetEvent('te_housing:house:restore', function(houseId)
    if type(houseId) ~= 'string' then return end
    if InsideHouse and CurrHouse and CurrHouse.house_id == houseId then return end

    -- The catalogue may still be on its way when the server restores early.
    local tries = 0
    while not AllHouses[houseId] and tries < 40 do
        Wait(250)
        tries = tries + 1
    end

    moveInside(houseId)
end)

-- After a relog this still holds the house of the previous character; the server knows the state
FW.OnPlayerLoaded(function()
    ViewingReturn = nil
    viewingHouse = nil
    if not InsideHouse then return end

    clearInside()
    RefreshMarkers()
end)

RegisterNetEvent('te_housing:viewing:start', function(houseId)
    if type(houseId) ~= 'string' then return end

    viewingHouse = houseId
    EnterHouse(houseId)
end)

RegisterNetEvent('te_housing:viewing:end', function(houseId)
    if type(houseId) ~= 'string' then return end

    viewingHouse = nil
    if not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then return end

    LeaveHouse()
    Notify({ description = Lang.agent.viewing_ended, type = 'info' })
end)

-- The agent changed the interior - inside, the player would keep standing in the old one.
RegisterNetEvent('te_housing:house:kick', function(houseId, gone)
    if type(houseId) ~= 'string' then return end
    if not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then return end

    LeaveHouse()
    Notify({ description = gone and Lang.house.removed or Lang.house.interior_new, type = 'info' })
end)

-- The bell only lets in, the guest has to go inside themselves - the server checks the permission on the next
-- entry.
RegisterNetEvent('te_housing:bell:letIn', function(houseId)
    if type(houseId) ~= 'string' then return end

    ViewingReturn = nil
    EnterHouse(houseId)
end)

local function postMenu(houseId)
    local job = FW.GetJob()
    local options = {
        { label = Lang.posts.note, value = 'note' },
        { label = Lang.posts.document, value = 'document' },
    }

    if job and Util.contains(Config.AuthorityJobs, job.name) then
        table.insert(options, 2, { label = Lang.posts.warrant, value = 'warrant' })
    end

    local entries = {}
    for _, option in ipairs(options) do
        entries[#entries + 1] = {
            label = option.label,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false

                CreateThread(function()
                    if option.value == 'document' then
                        local values = OpenInput(Lang.posts.document, {
                            { label = Lang.posts.input_title },
                            { label = Lang.posts.input_body, type = 'textarea' },
                            { label = Lang.posts.input_link },
                        })

                        if not values or not values[2] or values[2] == '' then
                            return Notify({ description = Lang.posts.invalid_body, type = 'error' })
                        end

                        TriggerServerEvent('te_housing:post:create', houseId, 'document', {
                            titel   = values[1],
                            message = values[2],
                            link    = values[3],
                        })
                        return
                    end

                    local message = OpenInputSingle(Lang.posts.menu_title:format(houseId), Lang.posts.input_body)
                    if not message then
                        return Notify({ description = Lang.posts.invalid_body, type = 'error' })
                    end

                    TriggerServerEvent('te_housing:post:create', houseId, option.value, { message = message })
                end)
            end,
        }
    end

    entries[#entries + 1] = { label = Lang.common.back, icon = 'ArrowLeft', onSelect = Menu.Back }

    Menu.Open({
        id = 'te_housing_posts',
        title = Lang.posts.menu_title:format(houseId),
        options = entries,
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

--- Agent from Config.Agents.minGrade, going by what the client knows about the job.
function IsHousingAgent()
    local job = FW.GetJob()

    return job ~= nil and job.name == Config.Agents.job and (job.grade or 0) >= Config.Agents.minGrade
end

--- Agents with the tools (Config.Agents.toolsMinGrade): only they draw plots. The same rule as Housing.HasTools
--- on the server, which decides in the end.
function HasAgentTools()
    local job = FW.GetJob()

    return job ~= nil and job.name == Config.Agents.job and (job.grade or 0) >= Config.Agents.toolsMinGrade
end

--- Agents from Config.Agents.propsMinGrade: edit the furnishing of every house. The same rule as
--- Housing.IsPropStaff on the server, which decides in the end.
function IsPropStaff()
    local job = FW.GetJob()

    return job ~= nil and job.name == Config.Agents.job and (job.grade or 0) >= Config.Agents.propsMinGrade
end

--- The agent's menu at a free property: there is no house menu there.
function OpenAgentDoorMenu(houseId)
    local house = GetCatalog(houseId)
    if not house then return end

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_agentdoor',
        title = Lang.house.menu_title:format(houseId),
        options = {
            { label = Lang.house.free_short },
            {
                label = house.plot and Lang.plot.menu_edit or Lang.plot.menu_new,
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                    EditHousePlot(houseId)
                end,
            },
            { label = Lang.common.back, icon = 'ArrowLeft', onSelect = function()
                Menu.Close()
                IsMenuOpen = false
            end },
        },
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

function OpenHouseMenu(houseId)
    local info = GetHouseOwner(houseId)
    if not info then return end

    local job = FW.GetJob()
    local authority = job and Util.contains(Config.AuthorityJobs, job.name)

    IsMenuOpen = true

    local options = {
        {
            label = Lang.house.menu_bell,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                TriggerServerEvent('te_housing:bell:ring', houseId)
            end,
        },
        {
            label = info.locked and Lang.house.menu_unlock or Lang.house.menu_lock,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                TriggerServerEvent('te_housing:house:lock', houseId)
            end,
        },
        {
            label = Lang.house.menu_enter,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                EnterHouse(houseId)
            end,
        },
        {
            label = Lang.posts.menu_title:format(houseId),
            arrow = true,
            onSelect = function() postMenu(houseId) end,
        },
    }

    -- The server refuses residents anyway.
    if not HasHouseKey(info) then
        options[#options + 1] = {
        label = Lang.house.menu_rob,
        onSelect = function()
            Menu.Close()
            IsMenuOpen = false
            -- Same check as EnterHouse, before the lock is picked: without the shell nobody gets in.
            if ShellMissing(GetCatalog(houseId)) then return NotifyShellFailed('missing') end
            TriggerServerEvent('te_housing:robbery:start', houseId)
        end,
    }
    end

    -- Whoever is neither key holder nor authority but furnishes as the real estate office also gets into a locked
    -- house.
    if not authority and not HasHouseKey(info) and IsPropStaff() then
        table.insert(options, 3, {
            label = Lang.house.menu_staff,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                EnterHouse(houseId)
            end,
        })
    end

    if authority then
        table.insert(options, 3, {
            label = info.robbing and Lang.house.menu_operation or Lang.house.menu_authority,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                EnterHouse(houseId)
            end,
        })
    end

    if MayBuildHouse(houseId) then
        options[#options + 1] = {
            label = GetCatalog(houseId).plot and Lang.builder.menu or Lang.builder.menu_door,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                Builder.Open(houseId, 0)
            end,
        }
    end

    -- Pre-filtered by the job; whether they really may is decided by the server on saving.
    if HasAgentTools() then
        options[#options + 1] = {
            label = GetCatalog(houseId).plot and Lang.plot.menu_edit or Lang.plot.menu_new,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                EditHousePlot(houseId)
            end,
        }
    end

    Menu.Open({
        id = 'te_housing_house',
        title = Lang.house.menu_title:format(houseId),
        options = options,
        -- Do not rely on fromBack: Backspace in the top menu also arrives as fromBack, and with esx_menu_default that
        -- is the only way out.
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

-- The vehicles are managed by te_garage; here is only the way there.
function OpenGarageMenu(houseId, agentOnly)
    if GetResourceState('te_garage') ~= 'started' then
        return Notify({ description = Lang.garage.missing, type = 'error' })
    end

    CreateThread(function() HouseGarageMenu(houseId, agentOnly) end)
end

local function garageFloorConfirm(houseId, step)
    Menu.Open({
        id = 'te_housing_garage_floor',
        title = Lang.garage.floor_title:format(step.next),
        options = {
            {
                label = Lang.garage.confirm:format(step.price and TE.money(step.price) or '?'),
                icon = 'Check',
                disabled = step.price == nil,
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                    TriggerServerEvent('te_housing:garage:buyFloor', houseId, step.price)
                end,
            },
            {
                label = Lang.garage.abort,
                icon = 'X',
                onSelect = function() Menu.Back() end,
            },
        },
    })
end

local function garageCustomerMenu(houseId, data, hall, offer)
    local options = {}
    if not offer then
        options[#options + 1] = {
            label = Lang.garage.agent_alone,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                TriggerServerEvent('te_housing:garage:show', houseId, hall.hall, nil)
            end,
        }
    end
    for _, p in ipairs(data.players) do
        local blocked = offer and not p.right
        options[#options + 1] = {
            label = p.name,
            description = blocked and Lang.garage.customer_no_right
                or (p.current and Lang.garage.customer_has:format(p.current) or nil),
            disabled = blocked,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                TriggerServerEvent(offer and 'te_housing:garage:offer' or 'te_housing:garage:show', houseId, hall.hall, p.id)
            end,
        }
    end
    if #data.players == 0 then
        options[#options + 1] = { label = Lang.garage.no_customer, disabled = true }
    end
    Menu.Open({
        id = 'te_housing_garage_customer',
        title = hall.label,
        options = options,
    })
end

local function garageAgentMenu(houseId, offer)
    local data = TE.callback.await('garage:agent', houseId)
    if not data then return Notify({ description = Lang.common.too_far, type = 'error' }) end

    local options = {}
    for _, hall in ipairs(data.halls) do
        options[#options + 1] = {
            label = hall.label,
            value = offer and hall.price and TE.money(hall.price) or nil,
            disabled = offer and hall.price == nil,
            arrow = true,
            onSelect = function() garageCustomerMenu(houseId, data, hall, offer) end,
        }
    end
    Menu.Open({
        id = offer and 'te_housing_garage_offer' or 'te_housing_garage_show',
        title = offer and Lang.garage.agent_offer or Lang.garage.agent_show,
        options = options,
    })
end

RegisterNetEvent('te_housing:garage:offered', function(offer)
    if type(offer) ~= 'table' or not offer.houseId then return end

    local answered = false
    local function respond(accepted)
        if answered then return end
        answered = true
        Menu.Close()
        TriggerServerEvent('te_housing:garage:respond', accepted)
    end

    local options = {
        { label = Lang.contract.offer_agent:format(offer.agentName), disabled = true },
        { label = Lang.garage.offer_hall:format(offer.label), disabled = true },
    }
    if offer.replaces then
        options[#options + 1] = { label = Lang.garage.offer_replaces:format(offer.replaces), disabled = true }
    end
    options[#options + 1] = { label = Lang.garage.offer_price:format(offer.price), disabled = true }
    options[#options + 1] = { label = Lang.garage.offer_accept:format(offer.price), icon = 'Check', onSelect = function() respond(true) end }
    options[#options + 1] = { label = Lang.contract.offer_decline, icon = 'X', onSelect = function() respond(false) end }

    Menu.Open({
        id = 'te_housing_garage_offered',
        title = Lang.garage.offer_title:format(offer.houseId),
        options = options,
        onClose = function() respond(false) end,
    })
end)

function HouseGarageMenu(houseId, agentOnly)
    local garageId = ('house_%s'):format(houseId)
    local info = TE.callback.await('garage:info', houseId) or {}
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    local driving = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped

    if agentOnly then
        if not info.agent then
            return Notify({ description = Lang.house.garage_denied, type = 'error' })
        end
        if driving then
            return Notify({ description = Lang.garage.agent_on_foot, type = 'error' })
        end
        IsMenuOpen = true
        return Menu.Open({
            id = 'te_housing_garage',
            title = Lang.garage.title:format(houseId),
            options = {
                { label = Lang.garage.agent_show, arrow = true, onSelect = function() garageAgentMenu(houseId, false) end },
                { label = Lang.garage.agent_offer, arrow = true, onSelect = function() garageAgentMenu(houseId, true) end },
            },
            onClose = function()
                if Menu.IsOpen() then return end
                IsMenuOpen = false
            end,
        })
    end

    IsMenuOpen = true

    local options = {
        {
            label = Lang.garage.take,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                exports.te_garage:OpenGarage(garageId)
            end,
        },
        {
            label = Lang.garage.store,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                exports.te_garage:ParkVehicle(garageId)
            end,
        },
    }

    if info.hall then
        table.insert(options, 1, {
            label = driving and Lang.garage.drive_in or Lang.garage.enter,
            description = Lang.garage.bought:format(info.label or ''),
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                if driving then
                    exports.te_garage:HallDriveIn(garageId)
                else
                    exports.te_garage:HallEnter(garageId)
                end
            end,
        })
    end

    local host = not driving and exports.te_garage:HallInviteFor(garageId)
    if host then
        options[#options + 1] = {
            label = Lang.garage.visit:format(host),
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false
                exports.te_garage:HallVisit(garageId)
            end,
        }
    end

    if info.floor then
        local step = info.floor
        options[#options + 1] = {
            label = Lang.garage.buy_floor:format(step.next),
            value = step.price and TE.money(step.price) or nil,
            arrow = true,
            onSelect = function() garageFloorConfirm(houseId, step) end,
        }
    end

    if info.agent and not driving then
        options[#options + 1] = {
            label = Lang.garage.agent_show,
            arrow = true,
            onSelect = function() garageAgentMenu(houseId, false) end,
        }
        options[#options + 1] = {
            label = Lang.garage.agent_offer,
            arrow = true,
            onSelect = function() garageAgentMenu(houseId, true) end,
        }
    end

    Menu.Open({
        id = 'te_housing_garage',
        title = Lang.garage.title:format(houseId),
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end
