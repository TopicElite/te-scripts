-- Small helpers on top of te_bridge (@te_bridge/imports/lib.lua), the same on both sides.

--- 1234567 -> "1,234,567".
function GroupDigits(value)
    local digits = tostring(math.floor(tonumber(value) or 0))
    local sign = digits:sub(1, 1) == '-' and '-' or ''
    if sign ~= '' then digits = digits:sub(2) end
    local grouped = digits:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if grouped:sub(1, 1) == ',' then grouped = grouped:sub(2) end
    return sign .. grouped
end

if IsDuplicityVersion() then
    --- Character ids on duty in a job (te_bridge area `duty`: a duty script, else the duty flag of the
    --- job). nil when te_bridge does not answer.
    function OnDutyIdentifiers(job)
        local ok, sources = pcall(function() return exports.te_bridge:getOnDutySources({ job }) end)
        if not ok or type(sources) ~= 'table' then return nil end
        local ids = {}
        for _, src in ipairs(sources) do
            local id = exports.te_bridge:getCharacterId(src)
            if id then ids[#ids + 1] = id end
        end
        return ids
    end
    return
end

--- Job of the own character in the layout the resource reads (name, grade, grade_name, label, boss).
function PlayerJob()
    local job = TE.getJob()
    if not job then return nil end
    return {
        name = job.name, label = job.label, grade = tonumber(job.grade) or 0,
        grade_name = job.gradeName, grade_label = job.gradeLabel, boss = job.boss == true,
        onDuty = job.onDuty,
    }
end

--- The closest vehicle to coords (default: the own ped) and its distance; -1 when there is none.
function ClosestVehicle(coords)
    coords = coords or GetEntityCoords(PlayerPedId())
    local closest, distance = -1, -1
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local d = #(coords - GetEntityCoords(vehicle))
        if distance == -1 or d < distance then closest, distance = vehicle, d end
    end
    return closest, distance
end

local NOTIFY_KINDS = { inform = 'info', info = 'info', success = 'success', error = 'error', warning = 'warning' }

--- A message in the layout of the old notify tables ({ title, description, type }) through te_bridge.
function NotifyTable(data)
    TE.notify(data.description or data.text or '', NOTIFY_KINDS[data.type] or 'info', data.title)
end
