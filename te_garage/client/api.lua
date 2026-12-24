-- Interface for other resources (client side).
--
-- Counterpart to server/api.lua. Meant for garages another resource
-- registered – e.g. house garages from a housing script.
--
-- ── Usage (client side in the foreign resource) ─────────────────────
--
--   exports['te_garage']:OpenGarage('house_42')   -- open the panel
--   exports['te_garage']:ParkVehicle('house_42')  -- store the vehicle
--
-- Marker, blip and the question who is shown the garage at all stay with
-- the calling resource. te_garage takes care of everything from opening
-- on.

--- Opens the panel for any garage.
---
--- For registered garages we fetch the definition fresh from the server
--- every time instead of taking it from the cache: the server only returns
--- it with access rights, so an open attempt without rights fails right
--- away and visibly – instead of pulling up an empty panel where only the
--- vehicle list reports "no_access".
---
--- Return value:
---   false – call refused (invalid id, or a panel is already open; for a
---           garage from the config false reliably means "not opened").
---   true  – for config garages: the panel is open.
---           For registered garages (house garages): the request is out.
---           Whether it goes through is decided by the server – whoever
---           must react to it listens to 'te_garage:notify'.
local function openGarage(garageId)
    if type(garageId) ~= 'string' or garageId == '' then return false end

    -- Only set CurrentGarage once the panel really opens.
    --
    -- OpenGarageUI quietly bails out if a panel is already open. Otherwise
    -- CurrentGarage would point to the new garage while the player sees the
    -- old one – and storing with E would book the vehicle into the wrong
    -- garage.
    local static = Config.Garages[garageId]
    if static then
        if not OpenGarageUI(garageId, static) then return false end
        CurrentGarage = { id = garageId, garage = static }
        return true
    end

    TE.callback.trigger('te_garage:getGarage', function(def)
        if not def then
            return TriggerEvent('te_garage:notify', 'no_access', 'error')
        end

        local clean = GarageCacheDef(garageId, def)
        if not clean then
            return TriggerEvent('te_garage:notify', 'bad_garage', 'error')
        end

        if not OpenGarageUI(garageId, clean) then return end
        CurrentGarage = { id = garageId, garage = clean }
    end, garageId)

    -- On the dynamic path the result is only known after the server
    -- callback. So `true` here only means "request is out", not "panel is
    -- open" – that is noted in the documentation above.
    return true
end

exports('OpenGarage', openGarage)

exports('HallEnter', function(garageId)
    if type(garageId) ~= 'string' or garageId == '' then return false end
    CreateThread(function() HallEnter(garageId) end)
    return true
end)

exports('HallDriveIn', function(garageId)
    if type(garageId) ~= 'string' or garageId == '' then return false end
    CreateThread(function() HallDriveIn(garageId) end)
    return true
end)

exports('HallInviteFor', function(garageId)
    return HallInviteFor(garageId)
end)

exports('HallVisit', function(garageId)
    if type(garageId) ~= 'string' or garageId == '' then return false end
    CreateThread(function() HallVisit(garageId) end)
    return true
end)

exports('HallCurrent', function()
    return HallCurrent()
end)

--- Text UI for housing scripts, through the shared TextUI owner 'house'
--- (client/utils.lua), so it does not hide the garage's own hints. true = the caller may react to its key now.
exports('ShowHouseText', function(msg)
    if type(msg) ~= 'string' then return false end
    return GarageShowText('house', msg)
end)

exports('HideHouseText', function()
    GarageHideText('house')
end)

--- Stores the current vehicle in this garage.
--- Only checks here whether the player sits at the wheel at all; access,
--- ownership and vehicle type are checked by the server.
--- Return value: false if nothing was sent (invalid id, player not at the
--- wheel). true means "sent" – whether the server accepts the vehicle it
--- reports through 'te_garage:notify' or 'te_garage:parked'.
exports('ParkVehicle', function(garageId)
    if type(garageId) ~= 'string' or garageId == '' then return false end
    return ParkCurrentVehicle(garageId) == true
end)

-----------------------------------------------------------------------
-- Vehicle keys for other resources
--
-- Meant for scripts that put vehicles into the world themselves (job
-- vehicles, rentals, shops). Without key state our engine block
-- deliberately leaves a vehicle alone – whoever wants to secure it calls
-- here:
--
--   exports['te_garage']:GiveKeys(vehicle)    I get the key, the vehicle
--                                             is secured from now on
--   exports['te_garage']:RemoveKeys(vehicle)  my key is gone
--   exports['te_garage']:HasKeys(vehicle)     do I have one?
--
-- The names deliberately follow qs-vehiclekeys, so existing calls can be
-- replaced one to one.
--
-- The key is set on the server (server/keys.lua): otherwise a client could
-- issue itself one.
-----------------------------------------------------------------------

local function netIdOf(vehicle)
    local veh = tonumber(vehicle)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    local netId = NetworkGetNetworkIdFromEntity(veh)
    if not netId or netId == 0 then return nil end
    return netId
end

exports('GiveKeys', function(vehicle)
    local netId = netIdOf(vehicle)
    if not netId then return false end
    TriggerServerEvent('te_garage:keys:apiGive', netId)
    return true
end)

exports('RemoveKeys', function(vehicle)
    local netId = netIdOf(vehicle)
    if not netId then return false end
    TriggerServerEvent('te_garage:keys:apiRemove', netId)
    return true
end)

--- Lock/unlock like with the remote key, including flashing and sound.
--- The key check is done by the server (te_garage:keys:toggleLock).
exports('ToggleLock', function(vehicle)
    local netId = netIdOf(vehicle)
    if not netId then return false end
    TriggerServerEvent('te_garage:keys:toggleLock', netId)
    return true
end)

exports('HasKeys', function(vehicle)
    local veh = tonumber(vehicle)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end

    local keys = Entity(veh).state.keys
    -- Unsecured vehicle: for us anyone drives it, so "yes".
    if type(keys) ~= 'table' then return true end

    -- Through the cache from client/keys.lua instead of building the list
    -- here on every call. Foreign resources like to call such an export
    -- every frame or once per ox_target target, and the values only change
    -- on a job change.
    return Keys.TableHasAny(keys, GarageMyKeyIds())
end)
