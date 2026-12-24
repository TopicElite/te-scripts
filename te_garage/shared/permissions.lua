-- Permission helpers for the impound.
-- Used on both client and server so the logic lives in one place.

Permissions = Permissions or {}

--- Checks a grade against a jobname -> min_grade table.
local function allowedBy(list, job)
    if type(job) ~= 'table' or not job.name then return false end
    local minGrade = list and list[job.name]
    if minGrade == nil then return false end
    return (job.grade or 0) >= minGrade
end

--- Checks whether a player may impound.
--- job: { name = 'police', grade = 2 } (job table of the framework)
function Permissions.CanImpound(job)
    return allowedBy(Config.ImpoundJobs, job)
end

--- Checks whether a player may open the impound management and release
--- vehicles.
---
--- Deliberately separate from impounding: any patrol officer may seize a
--- vehicle, but only a higher grade may release it again. If
--- Config.ImpoundAdminJobs is not set, the impound list applies.
function Permissions.CanManageImpound(job)
    return allowedBy(Config.ImpoundAdminJobs or Config.ImpoundJobs, job)
end
