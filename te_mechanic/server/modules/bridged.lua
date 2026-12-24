-- Catalog services that another resource installs. The order decides whether it
-- is allowed, the other resource does the work.

local FEATURE_BY_SERVICE = {
    stancer      = 'stancer',
    lift_kit     = 'stancer',
    tire_profile = 'stancer',
    neon         = 'neon',
    xenoncolor   = 'xenon',
    nitro        = 'nos',
    antilag      = 'antilag',
    esp          = 'esp',
    controlunit  = 'controlunit',
}

local function verifiedStep(source, plate, serviceId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil end

    local order = Repository.activeForPlate(plate)
    if not order or order.mechanic ~= xPlayer.identifier then return nil end
    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then return nil end

    for _, step in ipairs(order.steps or {}) do
        if step.service == serviceId and step.state == Const.StepState.DONE then
            return order, step
        end
    end

    return nil
end

RegisterNetEvent('te_mechanic:applyTuner', function(plate, serviceId)
    if type(plate) ~= 'string' or type(serviceId) ~= 'string' then return end

    local order, step = verifiedStep(source, plate, serviceId)
    if not order then
        Log.warn('rejected tuner apply for %s from %s', plate, tostring(source))
        return
    end

    -- If te_mechanic does the tuning itself, the install has already happened.
    if Config.Tuning.enabled then return end

    local feature = FEATURE_BY_SERVICE[serviceId]
    if not feature then return end

    -- The value comes out of the order, never off the client: it was validated
    -- when the customer submitted and has been in the database since.
    if not Tuner.install(plate, feature, step.value) then
        Log.warn('te_tuner refused %s on %s', feature, plate)
    end
end)

