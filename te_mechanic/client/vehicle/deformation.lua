Deformation = {}

-- GTA does not keep dents as a list one could store. The only way is to sample
-- how far the panel is pushed in at a number of points around the vehicle and
-- reapply the same damage later.
--
-- Deliberate limits: fine dents are lost, supercars barely deform at all. The
-- result looks SIMILAR after unparking, not identical. Built to be switchable -
-- if it does not convince in practice, it goes off and nothing else breaks.

local SAMPLE_POINTS = {
    { 0.0, 2.4, 0.2 }, { -0.8, 2.2, 0.2 }, { 0.8, 2.2, 0.2 },
    { -1.0, 1.2, 0.2 }, { 1.0, 1.2, 0.2 },
    { -1.0, 0.0, 0.2 }, { 1.0, 0.0, 0.2 },
    { -1.0, -1.2, 0.2 }, { 1.0, -1.2, 0.2 },
    { 0.0, -2.4, 0.2 }, { -0.8, -2.2, 0.2 }, { 0.8, -2.2, 0.2 },
    { 0.0, 1.6, 0.6 }, { 0.0, -1.6, 0.6 },
    { -0.9, 0.6, 0.5 }, { 0.9, 0.6, 0.5 },
    { -0.9, -0.6, 0.5 }, { 0.9, -0.6, 0.5 },
    { 0.0, 2.4, -0.2 }, { 0.0, -2.4, -0.2 },
}

local MIN_DEFORMATION = 0.08

function Deformation.capture(vehicle)
    if not Config.Deformation or not Config.Deformation.enabled then return nil end
    if not DoesEntityExist(vehicle) then return nil end

    local samples = {}

    for index, point in ipairs(SAMPLE_POINTS) do
        local amount = GetVehicleDeformationAtPos(vehicle, point[1], point[2], point[3])

        -- Tiny dents are dropped on purpose: they cost storage and nobody sees
        -- the difference.
        if amount and amount > MIN_DEFORMATION then
            samples[#samples + 1] = { i = index, v = math.floor(amount * 100) / 100 }
        end
    end

    if #samples == 0 then return nil end
    return samples
end

function Deformation.apply(vehicle, samples)
    if not Config.Deformation or not Config.Deformation.enabled then return end
    if type(samples) ~= 'table' or not DoesEntityExist(vehicle) then return end

    for _, sample in ipairs(samples) do
        local point = SAMPLE_POINTS[sample.i]
        if point then
            SetVehicleDamage(vehicle, point[1], point[2], point[3],
                sample.v * 100.0, Config.Deformation.radius, true)
        end
    end
end

AddEventHandler('te_garage:vehicleSpawned', function(data)
    if type(data) ~= 'table' or not data.vehicle then return end

    local state = Entity(data.vehicle).state[Const.StateBag.WEAR]
    if type(state) == 'table' and state.deformation then
        Deformation.apply(data.vehicle, state.deformation)
    end
end)

AddEventHandler('te_garage:vehicleParked', function(data)
    if type(data) ~= 'table' or not data.vehicle then return end

    local samples = Deformation.capture(data.vehicle)
    if samples then
        TriggerServerEvent('te_mechanic:saveDeformation', data.plate, samples)
    end
end)
