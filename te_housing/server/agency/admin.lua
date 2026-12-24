-- Permissions, the delete command and the retrofit of the interior points.
--
-- Both commands are deliberately not registered as restricted: besides the ACE
-- groups the agent from minGrade on gets through as well, and with the native gate
-- there would be two rules for the same action, one of them invisible.

-- To give the right to single players or another group, add it to the
-- server.cfg:
--   add_ace group.supporter te_housing.admin allow
local ACE = 'te_housing.admin'

--- Admin of housing: the ACE right te_housing.admin.
function Housing.IsAdmin(src)
    -- TE.aceAllowed answers a boolean (IsPlayerAceAllowed may answer 0, which passes a plain truth test)
    return TE.aceAllowed(src, ACE)
end

--- Agent from Config.Agents.toolsMinGrade on: who has the agent tools.
function Housing.HasTools(src)
    local job = FW.GetJob(src)

    return job ~= nil and job.name == Config.Agents.job and (job.grade or 0) >= Config.Agents.toolsMinGrade
end

--- Agent from Config.Agents.propsMinGrade on: edits the furnishing of every house.
function Housing.IsPropStaff(src)
    local job = FW.GetJob(src)

    return job ~= nil and job.name == Config.Agents.job and (job.grade or 0) >= Config.Agents.propsMinGrade
end

--- Who creates and deletes houses, draws plots and sets the points of the shells:
--- admins and agents with the tools.
function Housing.MayManage(src)
    return Housing.IsAdmin(src) or Housing.HasTools(src)
end

-- For the entries in the eye (client/agency/tools.lua): who sees the agent tools. That
-- is the agent job alone (Config.Agents.job from toolsMinGrade on) - an admin without this
-- job does not see them and uses the commands. admin shows the menu entries that even
-- an agent may only use as admin. Every action is checked anew.
TE.callback.register('tools:rights', function(src)
    return { manage = Housing.HasTools(src), admin = Housing.IsAdmin(src) }
end)

-- src -> { action, houseId, owner, expires }: what a command asked the player to confirm
local asked = {}
local CONFIRM_SECONDS = 60

--- /evicthouse ends the tenancy and keeps the house, /deletehouse removes the house itself. Both are final, so the
--- player confirms first and sees who lives there.
local function askRemoval(src, args, command, action)
    if src == 0 then return print(('[te_housing] %s works in the game only'):format(command)) end

    if not Housing.MayManage(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    local houseId = args[1] and tostring(args[1])
    if not houseId then
        return Notify({
            target = src,
            description = Lang.creator.delete_usage:format(TE.commandName(command)),
            type = 'error',
        })
    end

    local house = Houses[houseId]
    if not AllHouses[houseId] and not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end
    if action == 'evict' and not house then
        return Notify({ target = src, description = Lang.creator.evict_empty:format(houseId), type = 'info' })
    end

    asked[src] = { action = action, houseId = houseId, owner = house and house.owner, expires = os.time() + CONFIRM_SECONDS }
    TriggerClientEvent('te_housing:remove:ask', src, houseId, action, house and (house.ownerName or Lang.common.unknown))
end

local function remove(src, request)
    local houseId, house = request.houseId, Houses[request.houseId]

    if (house and house.owner) ~= request.owner then
        return Notify({ target = src, description = Lang.creator.delete_changed, type = 'error' })
    end

    if request.action == 'delete' then Housing.SendOutside(houseId, true) end

    if house and not Housing.Evict(src, houseId, request.action == 'delete' and 'admin_delete' or 'admin_evict') then
        return Notify({ target = src, description = Lang.creator.delete_failed, type = 'error' })
    end

    if request.action == 'evict' then
        return Notify({ target = src, description = Lang.creator.evicted:format(houseId), type = 'success' })
    end

    if not Housing.RemoveObject(houseId) then
        return Notify({ target = src, description = Lang.creator.delete_failed, type = 'error' })
    end

    Notify({ target = src, description = Lang.creator.deleted:format(houseId), type = 'success' })
    Audit.Log('HouseDeleted', src, houseId)
end

RegisterNetEvent('te_housing:remove:confirm', function(houseId, confirmed)
    local src = source
    local request = asked[src]
    asked[src] = nil

    if not request or request.houseId ~= houseId or confirmed ~= true or request.expires < os.time() then return end
    if not Housing.MayManage(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    Security.OnHouse(src, houseId, function() remove(src, request) end)
end)

AddEventHandler('playerDropped', function() asked[source] = nil end)

TE.command('deletehouse', { legacy = Config.Commands.delete }, function(src, args)
    askRemoval(src, args, 'deletehouse', 'delete')
end)

TE.command('evicthouse', function(src, args)
    askRemoval(src, args, 'evicthouse', 'evict')
end)
local optionalPoints = { 'plant', 'power', 'damage' }

-- A point that never existed and a point loaded empty look the same in memory: the
-- config takeover in the creator stores an empty table.
local function empty(value)
    return value == nil or next(value) == nil
end

--- Adds plant, power meter and defect spots to objects whose interior lists them in
--- Config.Interiors. Only what is empty gets filled, a set point
--- stays.
---
--- A house created in the creator without a plant looks like the old stock in its
--- points. points_checked tells the two apart: the creator sets it, the old stock
--- does not have it. Without all the retrofit therefore only runs over objects
--- nobody has decided on yet - so it can run at every start without overruling a
--- decision. all = true (the command) takes every object.
---
--- An object is only ticked off once the config lists something to maintain for its
--- interior. The others stay open and get their turn as soon as their points are in
--- the config.
---
--- Whoever gets something new starts fresh with it (Upkeep.Renewed): a new meter with
--- starting credit, a new plant watered, new defect spots without a defect.
---
--- Returns: number of objects that got something, and the house numbers that could
--- not be written. Nothing is synced here.
function Housing.RetrofitPoints(all)
    local now = os.time()
    local todo = {}

    for houseId, house in pairs(AllHouses) do
        -- For a shell, interior_id is the name of the prop. If it happened to be in
        -- the config too, its points would be in the wrong coordinate space.
        local cfg = not house.shell_spawn and Config.Interiors[house.interior_id]

        if cfg and (all or not house.points_checked) then
            local points = Housing.InteriorPoints(cfg)
            local fields = {}
            local gained = false

            for _, name in ipairs(optionalPoints) do
                if empty(house[name]) and points[name] ~= Housing.NULL then
                    fields[name] = points[name]
                    gained = true
                end
            end

            if not house.points_checked and Housing.InteriorHasCare(cfg) then
                fields.points_checked = 1
            end

            if next(fields) then
                local entry = { houseId = houseId, fields = fields, gained = gained }
                entry.statements = { Housing.CatalogUpdate(houseId, fields) }

                if Houses[houseId] and gained then
                    entry.owner = Houses[houseId]
                    entry.upkeep = Upkeep.Renewed(entry.owner.upkeep, {
                        plant  = fields.plant ~= nil,
                        power  = fields.power ~= nil,
                        damage = fields.damage ~= nil,
                    }, now)

                    entry.statements[2] = Upkeep.Statement(houseId, entry.upkeep)
                end

                todo[#todo + 1] = entry
            end
        end
    end

    -- In blocks, so a catalog with a few thousand objects does not hang on the
    -- database as one single transaction.
    local fixed, failed = 0, {}

    for from = 1, #todo, 50 do
        local last = math.min(from + 49, #todo)
        local statements = {}

        for i = from, last do
            for _, statement in ipairs(todo[i].statements) do
                statements[#statements + 1] = statement
            end
        end

        local ok = DB.Transaction(statements)

        for i = from, last do
            local entry = todo[i]

            if ok then
                Housing.ApplyCatalog(entry.houseId, entry.fields)

                -- During the transaction the house may have been terminated and given
                -- out again; then a different table is behind the number.
                if entry.upkeep and Houses[entry.houseId] == entry.owner then
                    entry.owner.upkeep = entry.upkeep
                end

                if entry.gained then fixed = fixed + 1 end
            elseif entry.gained then
                failed[#failed + 1] = entry.houseId
            end
        end
    end

    return fixed, failed
end

-- The retrofit by hand, for every object - including those where something was left
-- out on purpose in the creator. Normally the start does this on its own
-- (Config.Upkeep.retrofit).
TE.command('fixhousepoints', function(src)
    if src == 0 then return end

    if not Housing.MayManage(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    local fixed, failed = Housing.RetrofitPoints(true)

    if fixed == 0 and #failed == 0 then
        return Notify({ target = src, description = Lang.creator.points_none, type = 'info' })
    end

    if fixed > 0 then
        Housing.SyncCatalog()
        Housing.Sync()
        Notify({ target = src, description = Lang.creator.points_done:format(fixed), type = 'success' })
    end

    if #failed > 0 then
        Notify({
            target = src,
            description = Lang.creator.points_failed:format(table.concat(failed, ', ')),
            type = 'error',
        })
    end

    Audit.Log('PointsRetrofitted', src, nil,
        'Retrofitted', fixed == 1 and '1 object' or (fixed .. ' objects'),
        'Not written', #failed > 0 and table.concat(failed, ', ') or nil)
end)
