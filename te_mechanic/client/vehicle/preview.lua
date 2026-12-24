Preview = {}

-- The draft is shown on the customer's own machine only. Nobody else sees it
-- until the order is finished, which also saves the network traffic of pushing
-- every click to everyone nearby.

local vehicle = nil
local applied = {}
local before = {}

local function fingerprint(value)
    if type(value) ~= 'table' then return tostring(value) end

    local ok, encoded = pcall(json.encode, value)
    return ok and encoded or tostring(value)
end

-- A repair cannot be undone: SetVehicleFixed has no way back to the dents. So
-- it stays out of the preview - the customer sees it once it is paid and
-- done.
local function previewable(service)
    if not service then return false end

    -- Only what a FOREIGN resource actually fits stays out. Checking just
    -- the 'service.bridge' field, without asking whether the bridge is still
    -- used at all, excluded nine services from the preview once te_mechanic
    -- did tuning itself, among them xenon and neon colour.
    if Bridge.handles(service) then return false end

    -- 'repairs' AND 'restores'. 'repairs' alone only covers the complete
    -- overhaul ('prep'). Every SINGLE repair - door, window, engine, dents -
    -- carries 'restores', and would otherwise run in the preview: pointing at
    -- "replace door" in the catalogue applied 'SetVehicleFixed' to the
    -- vehicle without ordering anything and without a way back. Exactly what
    -- the comment above wants to rule out.
    if service.repairs or service.restores then return false end

    -- Not a removal from the tuning state either: Install.apply turns neon or
    -- xenon off, and there is no captured state the preview could return to
    -- on deselecting - the light would stay off although nothing was ordered.
    if service.tuning and service.tuning.remove then return false end

    return true
end

function Preview.start(entity)
    if vehicle then Preview.stop() end

    vehicle = entity
    applied = {}
    before = {}
end

--- Reverts exactly the service that dropped out of the selection.
---
--- Resetting the whole vehicle from a snapshot made the wheels flash briefly
--- in stock form and size and the fuel level jump: setting vehicle properties
--- sets EVERYTHING, including wheel type and fuel. Now the preview remembers
--- per service what the slot looked like before and restores only that.
local function revert(serviceId)
    local service = Pricing.findService(serviceId)
    local captured = before[serviceId]

    if service and captured then
        -- Once per revert, not per browse: on deselecting the question is
        -- WHICH state was restored - for rims, which wheel mod and which rim
        -- type.
        Log.debug('Preview reverted: %s (state %s)',
            tostring(service.label), Install.describeValue(captured))

        Install.revert(vehicle, service, captured)
    end

    applied[serviceId] = nil
    before[serviceId] = nil
end

function Preview.apply(selection)
    if not vehicle or not DoesEntityExist(vehicle) then return end

    selection = selection or {}

    for serviceId in pairs(applied) do
        if selection[serviceId] == nil then revert(serviceId) end
    end

    for serviceId, value in pairs(selection) do
        local service = Pricing.findService(serviceId)

        if previewable(service) and applied[serviceId] ~= fingerprint(value) then
            -- Only on the FIRST touch: after that the vehicle already shows
            -- what the preview put on it, and that is not a state anyone
            -- wants to return to.
            if before[serviceId] == nil then
                -- 'captureSlot' as fallback: 'captureFor' answers "is this
                -- service fitted", and for chameleon on a normally painted car
                -- that is no. The preview still has to be able to restore -
                -- to the paint that was on before.
                before[serviceId] = Variants.captureFor(vehicle, service)
                    or Variants.captureSlot(vehicle, service)
                    or false

                -- Only on the first touch, so at most once per service and
                -- catalogue visit: the counterpart of "Preview reverted"
                -- further up.
                Log.debug('Preview saved: %s (state %s)',
                    tostring(service.label),
                    before[serviceId] and Install.describeValue(before[serviceId]) or 'none')
            end

            Install.apply(vehicle, service, value)
            applied[serviceId] = fingerprint(value)
        end
    end
end

--- Everything back to the state in which the vehicle came into the workshop.
function Preview.reset()
    if not vehicle or not DoesEntityExist(vehicle) then return end

    for serviceId in pairs(applied) do
        revert(serviceId)
    end

    applied = {}
    before = {}
end

--- Forget the preview without reverting it.
---
--- Needed for the admin install: what is on the vehicle STAYS there - from
--- now on it is no longer a draft but fitted. Without this Preview.stop()
--- would clear everything that was just fitted when the catalogue closes.
function Preview.forget()
    applied = {}
    before = {}
end

function Preview.stop()
    Preview.reset()
    vehicle = nil
end
