-- Who sees an app. Three sources, the first that has an answer wins:
--   1. a row of te_phone_apps (written by the admin panel or another tool, read every 60 s),
--   2. appAccess of the config (servers without the panel),
--   3. the jobs an app of another resource asked for in RegisterApp.
-- System apps are always there. Pure Lua, tested in src/test/lua/te_phone_apprules_test.lua.

PhoneAppRules = {}

--- { job = min grade } from a table of the config or of RegisterApp; nil when it names no job.
function PhoneAppRules.jobs(raw)
    if type(raw) ~= 'table' then return nil end
    local jobs = {}
    for job, grade in pairs(raw) do
        if type(job) == 'string' and tonumber(grade) then jobs[job] = math.floor(tonumber(grade)) end
    end
    return next(jobs) and jobs or nil
end

--- appAccess of the config → { [id] = { enabled, jobs } }, problems (texts for the console).
function PhoneAppRules.access(raw)
    local out, problems = {}, {}
    if type(raw) ~= 'table' then return out, problems end
    for id, entry in pairs(raw) do
        if type(id) ~= 'string' or not id:match('^[%l%d_]+$') then
            problems[#problems + 1] = ('appAccess: %s is no app id'):format(tostring(id))
        elseif type(entry) ~= 'table' then
            problems[#problems + 1] = ('appAccess.%s must be a table { enabled, jobs }'):format(id)
        else
            out[id] = { enabled = entry.enabled ~= false, jobs = PhoneAppRules.jobs(entry.jobs) }
        end
    end
    return out, problems
end

--- Whether a player with `grades` ({ job = grade }) may use the app at all.
function PhoneAppRules.allowed(jobs, grades)
    if not jobs or not next(jobs) then return true end
    for name, minGrade in pairs(jobs) do
        local grade = grades and grades[name]
        if grade and grade >= minGrade then return true end
    end
    return false
end

--- row = te_phone_apps entry or nil, access = appAccess entry or nil, ownJobs = jobs from RegisterApp or nil.
function PhoneAppRules.visible(system, row, access, ownJobs, grades)
    if system then return true end
    local rule = row or access
    -- a rule without jobs keeps the jobs the app asked for itself
    if rule then return rule.enabled ~= false and PhoneAppRules.allowed(rule.jobs or ownJobs, grades) end
    return PhoneAppRules.allowed(ownJobs, grades)
end

--- App of a call from the phone window; calls that are not here belong to system apps or to several apps.
PhoneAppRules.OP_APP = {
    placeList = 'maps', placeSave = 'maps', placeDelete = 'maps', mapFirms = 'maps',
    alarmSave = 'clock', alarmDelete = 'clock',
    weather = 'weather',
    memoList = 'memos', memoSave = 'memos', memoRename = 'memos', memoDelete = 'memos',
    songList = 'music', songAdd = 'music', songDelete = 'music',
    liveStart = 'camera',
}

local WINDOW_MS, WINDOW_CALLS = 1000, 30

--- One call more of a player in this second. state = what the last call returned (nil at first). → state, whether it is fine
function PhoneAppRules.pace(state, now)
    if not state or now - state.at > WINDOW_MS then state = { at = now, count = 0 } end
    state.count = state.count + 1
    return state, state.count <= WINDOW_CALLS
end
