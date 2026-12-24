Bridge = {}

-- Services that another resource actually installs. We sell them through the
-- catalog and hand the work over - nothing gets rebuilt here.

local function forward(bridge, plate, step)
    if bridge == 'tuner' then
        return TriggerServerEvent('te_mechanic:applyTuner', plate, step.service)
    end
    return false
end

--- Does ANOTHER resource really take over this service?
---
--- Not the same as "has a 'bridge' field". Nine services carry
--- 'bridge = tuner'. With Config.Tuning.enabled te_mechanic does the tuning
--- itself, and the field then describes no other resource's responsibility.
---
--- Checking the FIELD instead would make preview and installation skip all
--- of these services: xenon and neon colour could be picked in the catalog,
--- and the vehicle would show nothing.
function Bridge.handles(service)
    if type(service) ~= 'table' or not service.bridge then return false end
    if service.bridge == 'tuner' and Config.Tuning.enabled then return false end

    return true
end

--- Only what te_mechanic cannot do itself is forwarded. With
--- Config.Tuning.enabled the server already installed the part when the
--- step was completed - a second attempt through te_tuner would only
--- overwrite it.
function Bridge.applyService(plate, step)
    if not Bridge.handles(step) then return true end

    return forward(step.bridge, plate, step)
end
