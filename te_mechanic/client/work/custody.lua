CustodyDesk = {}

-- Custody.
--
-- A vehicle that stays in the workshop for longer than one session is kept in
-- the workshop garage. The owner does not change - custody only means: the
-- car is parked there and the business has a key.
--
-- THE GARAGE BELONGS TO te_garage. Blip, ground marker, E key and the panel
-- come from there, like for any other garage - te_mechanic only registers it
-- (server/core/bootstrap.lua) and answers who may use it.
--
-- A separate ox_target with its own menu entries was the wrong approach: it
-- looked different from a garage, worked differently, and did not show on the
-- map. A workshop garage IS a garage - it only has different rules for who
-- opens it.
--
-- So te_mechanic only contributes what te_garage cannot know:
--
--   * A parked vehicle belongs to an ORDER. The hook below records that when
--     te_garage reports that a vehicle was parked.
--   * The customer can take their vehicle back. A target remains for that -
--     they have no access to the garage itself.

local function playerJob()
    return ({ job = PlayerJob(), identifier = TE.getCharacterId() } or {}).job
end

local function onDutyAt(workshopId)
    local job = playerJob()
    if not job or job.name ~= workshopId then return false end

    local workshop = Config.Workshops[workshopId]
    return workshop ~= nil and (job.grade or 0) >= (workshop.duty or 0)
end

--- The workshop garage's menu point: where the ox_target sits and where the
--- vehicle is driven to.
---
--- NOT the spawn point: a real workshop garage has a gate with the parking
--- bays behind it - and since 'spawn' may be a LIST, 'spawn.x' would not
--- return anything anyway.
local function point(workshopId)
    local menu = Const.CustodyPoints(Config.Workshops[workshopId])
    if not menu then return nil end

    return vector3(menu.x, menu.y, menu.z)
end

-- ── Customer: take back ─────────────────────────────────────────────────

-- Which workshop the window is currently open for. The NUI only reports order
-- number and plate back - and for a car without an order, the number is all
-- that would identify the business.
local openFor = nil

--- The player's own vehicles that are currently in custody.
local function myCustodyOrders()
    local response = TE.callback.await('te_mechanic:myOrders')
    if not response or not response.ok then return {} end

    local mine = {}

    for _, order in ipairs(response.orders or {}) do
        if order.custody == 1 then mine[#mine + 1] = order end
    end

    return mine
end

--- What the window needs besides the orders: the vehicles without an order,
--- the label for each plate and what taking each one back costs.
local function deskData(workshopId)
    local response = TE.callback.await('te_mechanic:custodyDesk', workshopId)
    if not response or not response.ok then return {}, {}, {} end

    return response.parked or {}, response.names or {}, response.due or {}
end

--- The server keys the names by the TRIMMED plate. What the order holds may
--- be the padded form - GTA plates are eight characters wide.
local function nameOf(names, plate)
    if type(plate) ~= 'string' then return nil end
    return names[plate] or names[Const.Plate(plate)]
end

--- Labelled like the garage does it: the custom nickname first, then the name
--- from the order, then the one resolved from the model. If nothing is left,
--- the window shows the plate - which is shown below anyway.
local function displayName(info, fromOrder)
    if type(info) == 'table' and type(info.nickname) == 'string' and info.nickname ~= '' then
        return info.nickname
    end

    if type(fromOrder) == 'string' and fromOrder ~= '' then return fromOrder end

    local model = type(info) == 'table' and tonumber(info.model) or nil
    if not model then return nil end

    local name = GetDisplayNameFromVehicleModel(model)
    if not name or name == '' or name == 'CARNOTFOUND' then return nil end

    local label = GetLabelText(name)
    if not label or label == '' or label == 'NULL' then return name end

    return label
end

--- How far the order is: completed and total steps.
---
--- Via 'pairs' with its own counter: the order has been through JSON, its
--- keys may be strings, and '#' does not answer reliably for such a table.
local function progressOf(order)
    local done, total = 0, 0

    for _, step in pairs(order.steps or {}) do
        if type(step) == 'table' then
            total = total + 1

            if step.state == Const.StepState.DONE
                or step.state == Const.StepState.SKIPPED
            then
                done = done + 1
            end
        end
    end

    return done, total
end

--- Taking a vehicle out of custody.
---
--- The confirmation lives in the UI itself - and only shows as a warning when
--- something is actually still open.
--- Reclaiming a vehicle without an order. Nothing is billed, the car only
--- moves from the workshop garage to the return garage.
function CustodyDesk.reclaimParked(plate)
    if not openFor then return false end

    local response = TE.callback.await('te_mechanic:reclaimParked', openFor, plate)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    Notify.success('custody.reclaimed', plate or '?')
    return true
end

function CustodyDesk.reclaim(orderId, plate)
    local response = TE.callback.await('te_mechanic:reclaimVehicle', orderId)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    -- NO opening of the workshop garage: the customer has no access to it,
    -- and that is its purpose. When custody ends the server moves the vehicle
    -- into the return garage (Config.Custody.returnGarage) - the customer
    -- takes it out from there like any other.

    if (response.billed or 0) > 0 then
        Notify.success('custody.reclaimed_paid', plate or '?', Money(response.billed))
    else
        Notify.success('custody.reclaimed', plate or '?')
    end

    return true
end

-- ── Interaction point ───────────────────────────────────────────────────


--- The point at the workshop gate where the CUSTOMER takes their vehicle back.
---
--- Only for them: the mechanic uses the garage itself, which te_garage draws
--- at the same spot. Anyone with the workshop job does not see this point -
--- otherwise two controls would sit on top of each other.
--- Shows the customer's vehicles here, with the state of the work.
---
--- One window with the vehicles, their plate, the
--- progress and the button to take it back. Whoever only wants to check on
--- their car closes it again afterwards.
local function showMenu(workshopId)
    if not Config.Custody.allowReclaim then
        return Notify.info('custody.nothing_here')
    end

    local parked, names, due = deskData(workshopId)
    local here = {}

    for _, order in ipairs(myCustodyOrders()) do
        -- Only those from THIS business: standing at one workshop you do not
        -- pick up what is parked at another.
        if order.workshop == workshopId then
            local done, total = progressOf(order)
            local cost = due[tostring(order.id)] or {}

            here[#here + 1] = {
                id = order.id,
                plate = order.plate,
                vehicle = displayName(nameOf(names, order.plate), order.vehicleLabel),
                done = done,
                total = total,
                state = order.state,
                due = cost.amount,
                unagreed = cost.unagreed,

                -- Billed means: the work is done and paid, the customer
                -- PICKS UP. Everything else is a reclaim - whatever is still
                -- open is forfeited.
                ready = order.state == 'billed',
            }
        end
    end

    -- No order, but in the yard: a car parked through te_garage without any
    -- order. It shows up in no order list and would otherwise sit in a
    -- garage the customer cannot access. There is nothing to bill, so it is
    -- ready for pickup right away.
    for _, plate in ipairs(parked) do
        here[#here + 1] = {
            id = ('parked:%s'):format(plate),
            plate = plate,
            vehicle = displayName(nameOf(names, plate)),
            done = 0,
            total = 0,
            ready = true,
            orderless = true,
        }
    end

    if #here == 0 then return Notify.info('custody.none_of_yours') end

    openFor = workshopId
    Page.focus()
    Page.send({
        action = 'custody',
        custody = {
            workshop = Config.Workshops[workshopId].label,
            orders = here,
        },
    })
end

function CustodyDesk.register()
    if not Config.Custody.enabled then return end
    if not Target.isAvailable() then return end

    for workshopId in pairs(Config.Workshops) do
        local coords = point(workshopId)

        if coords then
            local name = ('custody_%s'):format(workshopId)

            Target.addSphere(name, coords, Config.InteractionDistance, {
                {
                    name = 'te_mechanic_' .. name,
                    label = L('custody.reclaim'),
                    icon = 'fa-solid fa-key',
                    onSelect = function() showMenu(workshopId) end,

                    -- Customers only. Staff use the garage itself - te_garage
                    -- draws it at the same spot, and two controls on top of
                    -- each other are one too many.
                    canInteract = function()
                        return Config.Custody.allowReclaim and not onDutyAt(workshopId)
                    end,
                },
            })
        end
    end
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    CreateThread(function()
        TE.waitForBridge() -- targets, see client/stations/targets.lua
        CustodyDesk.register()
    end)
end)


-----------------------------------------------------------------------
-- Parking in the workshop garage = custody
--
-- te_garage reports every park with the garage id (client/spawn.lua,
-- 'te_garage:vehicleParked'). If it is a workshop garage, the car belongs to
-- its order from now on - the server records that.
--
-- This way round and not via a separate park button: the mechanic should use
-- the garage like any other. That it becomes custody is a consequence, not a
-- second action.
-----------------------------------------------------------------------
-----------------------------------------------------------------------
-- Taking out of the workshop garage = pickup, if it was the customer
--
-- The same hook, the other way round. te_garage reports every take-out
-- (client/spawn.lua, 'te_garage:vehicleSpawned'), and whoever takes it out is
-- either the business - then the work continues and custody remains - or the
-- customer collecting their released vehicle. Which of the two it was is
-- decided by the SERVER; this only reports.
-----------------------------------------------------------------------
AddEventHandler('te_garage:vehicleSpawned', function(data)
    if not Config.Custody.enabled then return end
    if type(data) ~= 'table' or type(data.garageId) ~= 'string' then return end
    if type(data.plate) ~= 'string' or data.plate == '' then return end

    local workshopId = Const.WorkshopOfCustodyGarage(data.garageId)
    if not workshopId then return end

    Log.debug('Taken out of workshop garage %s: %s', data.garageId, tostring(data.plate))

    -- The mechanic takes cars out to work on them, which is the more common
    -- case. Asking the server first would be a callback on every take-out for
    -- an answer that is already known here.
    if onDutyAt(workshopId) then return end

    local response = TE.callback.await('te_mechanic:vehicleCollected',
        workshopId, Const.Plate(data.plate))

    if not response or not response.ok then return end

    Notify.success('pickup.collected', Const.Plate(data.plate))
end)


AddEventHandler('te_garage:vehicleParked', function(data)
    if not Config.Custody.enabled then return end
    if type(data) ~= 'table' or type(data.garageId) ~= 'string' then return end
    if type(data.plate) ~= 'string' or data.plate == '' then return end

    -- Which business? The id carries it (Const.CustodyGarageId).
    local workshopId = Const.WorkshopOfCustodyGarage(data.garageId)
    if not workshopId then return end

    Log.debug('Parked in workshop garage %s: %s', data.garageId, tostring(data.plate))

    local response = TE.callback.await('te_mechanic:custodyParked',
        workshopId, Const.Plate(data.plate))

    if not response or not response.ok then
        Log.debug('Custody for %s not created: %s', tostring(data.plate),
            tostring(response and response.reason or 'no order'))
        -- No order for the vehicle is not an error: the workshop may also just
        -- park something. Only what went wrong is reported.
        if response and response.reason then Notify.warn(response.reason) end
        return
    end

    Notify.success('custody.started', Const.Plate(data.plate))
end)
