Inspect = {}

-- Whether the readout window is currently open. Needed so focus is released
-- only once - a second Page.release() on a window that another part
-- of the resource has opened in the meantime takes the mouse away from it.
local panelOpen = false

local function isInspector()
    if not Config.Inspection.enabled or not Config.Inspection.policeCanCheck then
        return false
    end

    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
    return Permissions.canInspect(playerData.job)
end

local function plateOf(vehicle)
    if vehicle and vehicle ~= 0 and DoesEntityExist(vehicle) then
        return Const.Plate(GetVehicleNumberPlateText(vehicle))
    end

    local coords = GetEntityCoords(PlayerPedId())
    local closest = ClosestVehicle(coords)

    if not closest or closest == 0
        or #(coords - GetEntityCoords(closest)) > Config.VehicleDistance then
        return nil
    end

    return Const.Plate(GetVehicleNumberPlateText(closest))
end

--- Close the readout window again.
---
--- Its own path and not Nui.close(): the readout belongs to the police at the
--- vehicle, not to the tablet. Nui.close() clears a workshop and the tablet
--- prop, and this view never had either.
function Inspect.close()
    if not panelOpen then return end

    panelOpen = false
    Page.release()
end

--- Pass what the server delivered to the UI.
---
--- The inspection sticker goes through unchanged: 'until_' and 'remaining'
--- come pre-formatted from Inspection.status, and the UI must not do a second
--- calculation next to it. Plate and VIN sit beside it - they belong to the
--- vehicle, not to the sticker.
local function show(plate, inspection, vin)
    panelOpen = true

    Page.focus()
    Page.send({
        action     = 'inspection',
        plate      = plate,
        vin        = vin,
        inspection = inspection,
    })
end

function Inspect.readOut(vehicle)
    local plate = plateOf(vehicle)
    if not plate then return Notify.error('general.vehicle_not_found') end

    local response = TE.callback.await('te_mechanic:checkInspection', plate)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.no_permission')
    end

    -- The VIN is a second call and may fail: without it the sticker is still
    -- shown, the window then only says the number could not be read.
    local vin = TE.callback.await('te_mechanic:readVin', plate)

    show(plate, response.inspection, vin and vin.ok and vin.vin or nil)
end

local function registerTarget()
    if not Target.isAvailable() then return end

    Target.addVehicleOptions({
        {
            name = 'te_mechanic_inspection_check',
            label = L('inspection.readout_title'),
            icon = 'fa-solid fa-clipboard-check',
            distance = Config.InteractionDistance,
            onSelect = function(data)
                Inspect.readOut(data and data.entity or nil)
            end,
            canInteract = isInspector,
        },
    })
end

Command('inspectionsticker', function()
    if not isInspector() then return Notify.error('general.no_permission') end
    Inspect.readOut(nil)
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    CreateThread(function()
        TE.waitForBridge() -- targets, see client/stations/targets.lua
        registerTarget()
    end)
end)
