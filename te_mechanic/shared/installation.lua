Installation = {}

Installation.deferred = { door = true, window = true, headlight = true }
local directRepairs = {
    engine = true, body = true, dents = true, dirt = true, axle = true, tire = true,
}
-- These jobs already restore all four wheels in the mechanic's choreography.
-- Repeat the final repair on the controlling client so it also replicates.
Installation.wheelJobs = {
    wheels = true, rearwheels = true, tires = true, tire = true,
    brakes = true, brakes1 = true, brakes2 = true, brakes3 = true,
    brakesystem = true,
}

function Installation.needsControl(service, serviceId)
    if not service then return false end
    if service.bridge and not (service.bridge == 'tuner' and Config.Tuning.enabled) then
        return false
    end
    if Installation.wheelJobs[serviceId] then return true end
    if service.repairs or directRepairs[service.restores] then return true end
    if service.modType ~= nil or service.tyreLetters ~= nil or Variant.kindOf(service) then
        return true
    end
    -- A removal without a choice ('removes' with a target, e.g. 'tiresmoke_remove')
    -- has neither 'variants' nor 'modType' but still switches a slot off on the
    -- vehicle (client/vehicle/install.lua). Without this line it ran without a
    -- check and without 'Install.apply', so the effect stayed.
    if service.removes and service.target ~= nil then return true end
    return service.tuning ~= nil and service.tuning.remove == true
        and (service.tuning.feature == 'rgb' or service.tuning.feature == 'xenon')
end
