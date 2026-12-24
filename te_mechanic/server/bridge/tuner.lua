Tuner = {}

local RESOURCE = 'te_tuner'

-- te_tuner's net events verify that the caller is the driver of the vehicle.
-- That check protects against client spoofing and is pointless for a server
-- side call, so te_tuner needs ApplyByPlate as a second entry point into the
-- same internal function. Without it these calls return nil and the
-- catalog entries stay greyed out.
local FEATURES = {
    stancer     = true,
    rgb         = true,
    xenon       = true,
    neon        = true,
    antilag     = true,
    nos         = true,
    esp         = true,
    controlunit = true,
    exhaust     = true,
}

function Tuner.isAvailable()
    return Safe.IsAvailable(RESOURCE)
end

function Tuner.supports(feature)
    return FEATURES[feature] == true
end

local function apply(plate, feature, action, data)
    if not FEATURES[feature] then
        Safe.Log(RESOURCE, feature, 'unknown feature')
        return false
    end
    return Safe.Export(RESOURCE, 'ApplyByPlate', plate, feature, action, data) == true
end

function Tuner.install(plate, feature, data)
    return apply(plate, feature, 'install', data)
end

function Tuner.remove(plate, feature)
    return apply(plate, feature, 'remove', nil)
end

function Tuner.setStance(plate, values)
    return apply(plate, 'stancer', 'install', values)
end

function Tuner.setColor(plate, hex)
    return apply(plate, 'rgb', 'install', { hex = hex })
end

function Tuner.setXenonColor(plate, color)
    return apply(plate, 'xenon', 'install', { color = color })
end
