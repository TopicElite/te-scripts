-- Interaction points and options through te_bridge (area `target`: a target script, else help text + E).
-- The options keep the ox_target style the rest of the resource was written for: onSelect gets
-- { entity = … }, canInteract (entity, distance).

Target = {}

local bridge = exports.te_bridge
local points, groups = {}, {}

function Target.isAvailable()
    return GetResourceState('te_bridge') == 'started'
end

--- The options as te_bridge takes them; the callbacks get the arguments of the old style.
local function wrap(options)
    local list = {}
    for i, o in ipairs(options or {}) do
        local onSelect, canInteract = o.onSelect, o.canInteract
        list[i] = {
            name = o.name, icon = o.icon, label = o.label, distance = o.distance, bones = o.bones,
            canInteract = canInteract and function(entity, distance) return canInteract(entity, distance) end or nil,
            onSelect = function(entity) if onSelect then onSelect({ entity = entity }) end end,
        }
    end
    return list
end

function Target.addSphere(name, coords, radius, options)
    if not Target.isAvailable() then return nil end
    for _, o in ipairs(options) do o.distance = o.distance or radius end
    if not bridge:addTargetPoint(name, coords, wrap(options)) then return nil end
    points[name] = true
    return name
end

function Target.addBox(name, coords, size, heading, options)
    local reach = size and math.max(size.x or 1.0, size.y or 1.0) or 2.0
    return Target.addSphere(name, coords, reach, options)
end

function Target.addModel(models, options)
    if not Target.isAvailable() then return false end
    local key = 'models:' .. tostring(#groups + 1)
    groups[#groups + 1] = { kind = 'models', key = key }
    return bridge:addTargetModels(key, models, wrap(options)) ~= false
end

--- Options on every vehicle. Used for the things a mechanic does AT a car
--- wherever it stands, rather than at a fixed point in the workshop.
function Target.addVehicleOptions(options)
    if not Target.isAvailable() then return false end
    local key = 'vehicles:' .. tostring(#groups + 1)
    groups[#groups + 1] = { kind = 'vehicles', key = key }
    return bridge:addTargetVehicles(key, wrap(options)) ~= false
end

--- Options on one entity of this resource (a prop, a ped).
function Target.addEntity(entity, options)
    if not Target.isAvailable() then return false end
    return bridge:addTargetEntity(entity, wrap(options)) ~= false
end

function Target.removeEntity(entity)
    if Target.isAvailable() then bridge:removeTargetEntity(entity) end
end

function Target.remove(name)
    if not points[name] then return end
    bridge:removeTargetPoint(name)
    points[name] = nil
end

function Target.removeAll()
    for name in pairs(points) do Target.remove(name) end
    for _, g in ipairs(groups) do
        if g.kind == 'models' then bridge:removeTargetModels(g.key) else bridge:removeTargetVehicles(g.key) end
    end
    groups = {}
end
