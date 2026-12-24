Permissions = {}

-- The server runs a multijob system, so a player can hold several jobs at once.
-- Two different questions need two different answers:
--
--   Working  - accepting an order, using a lift, issuing an invoice.
--              The ACTIVE job counts. Someone on police duty does not fix cars
--              on the side.
--
--   Belonging - seeing the storage, appearing in the staff list.
--               ALL jobs count, otherwise employees with a second job vanish
--               from their own workshop.
--
-- Do not collapse these two into one check.

function Permissions.isWorkingFor(job, workshopId)
    if type(job) ~= 'table' or not job.name then return false end
    return job.name == workshopId
end

function Permissions.belongsTo(jobs, workshopId)
    if type(jobs) ~= 'table' then return false end

    for _, job in pairs(jobs) do
        local name = type(job) == 'table' and (job.job or job.name or job.jobname) or job
        if name == workshopId then return true end
    end
    return false
end

function Permissions.hasGrade(job, minGrade)
    if type(job) ~= 'table' then return false end
    return (job.grade or 0) >= (minGrade or 0)
end

function Permissions.isOnDuty(job, workshopId)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return false end
    return Permissions.isWorkingFor(job, workshopId)
        and Permissions.hasGrade(job, workshop.duty)
end

--- May this employee DECIDE for the workshop?
---
--- Meant are things that last longer than an order: discount agreements with
--- a faction, contracts, prices. A mechanic on duty should be able to work
--- through an order, but not sign a contract with the police.
---
--- If 'manage' is missing for the workshop, the duty grade applies - then
--- everyone on duty may. That is the cautious fallback: better everyone than
--- nobody reaching a setting because a number was guessed here. To narrow it,
--- add 'manage' in Config.Workshops.
function Permissions.canManage(job, workshopId)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return false end

    return Permissions.isOnDuty(job, workshopId)
        and Permissions.hasGrade(job, workshop.manage or workshop.duty)
end

--- Is this employee the workshop management?
---
--- Meant is the owner or workshop lead, and only for supervising OTHER
--- people's orders: seeing all orders of the workshop, cancelling, releasing
--- or completing one - even if it is assigned to a colleague. Without this an
--- order whose mechanic is no longer online cannot be moved by anyone and
--- keeps its plate locked.
---
--- The boss flag of the job comes from te_bridge ('boss': 'isboss' of the grade
--- on QBCore and Qbox, the grade name 'boss' on ESX). A workshop with 'manage'
--- set also counts everyone from that grade on, for frameworks or jobs
--- without a boss grade.
---
--- 'isOnDuty' is added: a boss who is not on duty should not be able to
--- cancel a colleague's order - the same barrier as for every other order
--- action.
---
--- Without a boss flag and without 'manage' nobody is management. 'canManage'
--- above deliberately falls the other way ("better everyone than nobody");
--- here that would give EVERY employee the power to cancel a colleague's order.
---
--- The server decides. The UI gets the answer with the order list
--- (server/order/api.lua).
function Permissions.isBoss(job, workshopId)
    local workshop = Config.Workshops[workshopId]
    if not workshop or not Permissions.isOnDuty(job, workshopId) then return false end
    if job.boss == true then return true end

    return workshop.manage ~= nil and Permissions.hasGrade(job, workshop.manage)
end

function Permissions.canInspect(job)
    if type(job) ~= 'table' or not job.name then return false end

    local minGrade = Config.Inspection.inspectorJobs[job.name]
    if minGrade == nil then return false end
    return (job.grade or 0) >= minGrade
end

function Permissions.workshopKind(workshopId)
    local workshop = Config.Workshops[workshopId]
    return workshop and workshop.kind or nil
end

--- May illegal work be done here? True for 'illegal' and for 'all'.
function Permissions.allowsIllegal(workshopId)
    return Const.KindMatches(Permissions.workshopKind(workshopId), Const.WorkshopKind.ILLEGAL)
end

--- May this player use the tuning editors - suspension, exhaust, purge
--- points, backfires?
---
--- Only illegal tuners on duty. What the customer may toggle himself (neon,
--- xenon, antilag on/off) does NOT depend on this: that is operating your own
--- car, this is workshop work. One rule in one place - the client hides the
--- entries based on it, the server rejects based on it.
function Permissions.canTune(job)
    if type(job) ~= 'table' or not job.name then return false end

    return Permissions.allowsIllegal(job.name)
        and Permissions.isOnDuty(job, job.name)
end

--- May official work be done here - inspection sticker, roadworthiness test?
--- True for 'legal' and for 'all'.
function Permissions.allowsLegal(workshopId)
    return Const.KindMatches(Permissions.workshopKind(workshopId), Const.WorkshopKind.LEGAL)
end

--- Is this player currently sitting in the vehicle with this plate?
---
--- The answer to almost every abuse question: a plate from a net event is a
--- claim. Without this check any client could give other people's vehicles
--- mileage, dents, battery levels and workshop keys.
function Permissions.sitsIn(source, plate)
    if not IsDuplicityVersion() or type(plate) ~= 'string' then return false end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle or vehicle == 0 then return false end

    return Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate)
end

--- Is this player standing close enough to the vehicle with this plate?
--- For everything done to the car without sitting in it.
function Permissions.standsAt(source, plate, distance)
    if not IsDuplicityVersion() or type(plate) ~= 'string' then return false end
    if type(GetAllVehicles) ~= 'function' then return false end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    local coords = GetEntityCoords(ped)
    local wanted = Const.Plate(plate)
    local reach = distance or 10.0

    for _, entity in ipairs(GetAllVehicles()) do
        if Const.SamePlate(GetVehicleNumberPlateText(entity), wanted) then
            return #(coords - GetEntityCoords(entity)) <= reach
        end
    end

    return false
end

--- Is this player standing close enough to these coordinates?
--- For everything where the client sends a location.
function Permissions.isNear(source, coords, distance)
    if not IsDuplicityVersion() or type(coords) ~= 'table' then return false end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    local target = vector3(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
    return #(GetEntityCoords(ped) - target) <= (distance or 30.0)
end

-- Admins may install catalog items straight away, without an order and free of
-- charge. Meant for tests, events and support cases.
--
-- Only answerable on the server: the client has no way to check an ACE and
-- anything it claimed would be a client claim, not a fact.
function Permissions.hasAdminAce(source)
    if not IsDuplicityVersion() then return false end
    -- TE.aceAllowed: true/1 of every build, and refused while every player holds the ACE
    return TE.aceAllowed ~= nil and TE.aceAllowed(source, Config.AdminAce)
end

--- May this player use /admintuning - catalog everywhere, all categories,
--- install without an order and free of charge?
---
--- Decided by the ACE of the admin command, so it is granted the same way as
--- any other command in server.cfg (see below).
function Permissions.mayAdminTune(source)
    if not IsDuplicityVersion() then return false end

    -- The ACE of the admin command (no framework group): add_ace group.admin command.admintuning allow. Through
    -- te_bridge the te_staff right of AdminTuningStaffRight counts too, while te_staff runs.
    -- a te_bridge without admin tools registers commands without restriction, so command.admintuning is open to all
    if not TE.admin then return false end
    return TE.admin.allowed(source, 'admintuning', 'command.admintuning')
end
