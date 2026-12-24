Training = {}

-- Apprentices may only do the simple jobs. Which grade unlocks what comes from
-- the workshop config, so a betrieb can loosen it without code.

local SIMPLE_SERVICES = {
    oil = true, filter = true, sparkplug = true, tires = true,
    tire = true, window = true, headlight = true, battery = true,
    diagnosis = true,
}

function Training.mayPerform(job, workshopId, serviceId)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return false end

    local minGrade = workshop.fullAccessGrade or 1
    if (job.grade or 0) >= minGrade then return true end

    return SIMPLE_SERVICES[serviceId] == true
end

exports('MayPerformService', function(source, serviceId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return false end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId then return false end

    return Training.mayPerform(xPlayer.job, workshopId, serviceId)
end)
