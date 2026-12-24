Colleagues = {}

local HANDOVER_DISTANCE = 15.0

--- Who is REALLY clocked in at this workshop?
---
--- 'Permissions.isOnDuty' promises more than it delivers: it checks whether
--- someone has the job and reaches the duty grade, but NOT the duty state of
--- the clock-in system. Someone online with the job would count as on duty
--- even after clocking out.
---
--- The right source is the te_bridge duty area (OnDutyIdentifiers), the same
--- one 'anyWorkshopStaffed' in server/modules/towing.lua asks. The colleague
--- list, the handover and the towing display depend on this function.
---
--- IF TE_BRIDGE DOES NOT ANSWER, the old behaviour stays. Same direction as
--- 'anyWorkshopStaffed': an empty colleague list because another resource is
--- restarting would take the handover away from the workshop and let tow
--- requests run into the impound. Better one too many in the list than a
--- workshop that considers itself unstaffed.
local function clockedIn(workshopId)
    local list = OnDutyIdentifiers(workshopId)
    if type(list) ~= 'table' then return nil end

    local set = {}
    for _, identifier in ipairs(list) do set[identifier] = true end
    return set
end

function Colleagues.onDuty(workshopId, exceptSource)
    local found = {}
    local onDutySet = clockedIn(workshopId)

    for _, playerId in ipairs(TE.getPlayers()) do
        local xPlayer = TE.getPlayer(playerId)

        if xPlayer and playerId ~= exceptSource
            and Permissions.isOnDuty(xPlayer.job, workshopId)
            and (onDutySet == nil or onDutySet[xPlayer.identifier]) then
            found[#found + 1] = {
                source = playerId,
                name   = xPlayer.getName(),
                grade  = xPlayer.job.grade_label or xPlayer.job.grade,
            }
        end
    end

    table.sort(found, function(a, b) return a.name < b.name end)
    return found
end

function Colleagues.nearby(source, workshopId)
    local origin = GetEntityCoords(GetPlayerPed(source))
    local found = {}

    for _, colleague in ipairs(Colleagues.onDuty(workshopId, source)) do
        local distance = #(origin - GetEntityCoords(GetPlayerPed(colleague.source)))
        if distance <= HANDOVER_DISTANCE then
            colleague.distance = math.floor(distance)
            found[#found + 1] = colleague
        end
    end

    return found
end

TE.callback.registerCb('te_mechanic:colleagues', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    cb({ ok = true, colleagues = Colleagues.nearby(source, workshopId) })
end)

-- Asked by te_garage so a customer sees where their vehicle is instead of
-- finding an empty garage slot.
exports('GetCustodyInfo', function(plate)
    if type(plate) ~= 'string' then return nil end

    local order = Repository.activeForPlate(plate)
    if not order or order.custody ~= 1 then return nil end

    local workshop = Config.Workshops[order.workshop]

    return {
        orderId  = order.id,
        workshop = order.workshop,
        label    = workshop and workshop.label or order.workshop,
        since    = Db.toEpoch(order.custody_since),
        canReclaim = Config.Custody.allowReclaim == true,

        -- Finished and released: the customer can pick the car up in the workshop
        -- garage. Without this hint their list would only say "in custody at
        -- <workshop>", and they would have no reason to drive there.
        pickup = order.pickup == 1,
    }
end)
