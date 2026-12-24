Safe = {}

local RESOURCE = 'te_mechanic'

--- Every failed call into ANOTHER resource goes through here.
---
--- This is the most important single point in the resource: the hardest
--- failures are not in its own logic but at the boundaries - an export that no longer
--- exists, a resource that is restarting, a contract that changed. All three
--- look the same from inside: the call returns 'nil' and nobody learns why.
---
--- 'Log' instead of 'print', so it ends up in the log and not in a console
--- that is gone after the next restart.
function Safe.Log(resource, call, err)
    if Log and Log.warn then
        return Log.warn('Call to %s:%s failed: %s',
            tostring(resource), tostring(call), tostring(err))
    end

    print(('[%s] foreign call failed: %s:%s -> %s'):format(RESOURCE, resource, call, tostring(err)))
end

--- Marks a resource as optional for one call: `Safe.ExportVoid(Safe.Optional('te_hud'), 'SetMech', fields)`.
--- A stopped optional resource is the normal case on a server without it, so that is only a debug line; an error
--- inside a running one still warns.
function Safe.Optional(resource)
    return { name = resource, optional = true }
end

local function unpackTarget(target)
    if type(target) == 'table' then return target.name, target.optional == true end
    return target, false
end

local function isRunning(resource)
    return GetResourceState(resource) == 'started'
end

local function notStarted(resource, optional, call)
    if optional then
        if Log and Log.debug then Log.debug('%s is not running, %s skipped', tostring(resource), tostring(call)) end
        return
    end
    Safe.Log(resource, call, 'resource not started')
end

function Safe.IsAvailable(resource)
    return isRunning((unpackTarget(resource)))
end

function Safe.Export(target, method, ...)
    local resource, optional = unpackTarget(target)
    if not isRunning(resource) then
        notStarted(resource, optional, method)
        return nil
    end

    local ok, result = pcall(function(...)
        return exports[resource][method](exports[resource], ...)
    end, ...)

    if not ok then
        Safe.Log(resource, method, result)
        return nil
    end

    return result
end

--- For exports that return TRUE on success and FALSE on failure.
---
--- The right path for everything that can go wrong without throwing an error -
--- ox_inventory is built exactly like that: 'RemoveItem' returns
--- 'false, "not_enough_items"' on an empty stash and throws nothing.
---
--- 'ExportVoid' throws the return value away. Used here, every booking would
--- report success even when nothing was booked: a step would start with an
--- empty stash and hand back real parts on reset, as often as wanted.
function Safe.ExportOk(target, method, ...)
    local resource, optional = unpackTarget(target)
    if not isRunning(resource) then
        notStarted(resource, optional, method)
        return false
    end

    local ok, result = pcall(function(...)
        return exports[resource][method](exports[resource], ...)
    end, ...)

    if not ok then
        Safe.Log(resource, method, result)
        return false
    end

    if result == false then
        Safe.Log(resource, method, 'call refused')
        return false
    end

    return true
end

--- For exports that return nothing on success. A nil result cannot tell success
--- from failure there, so only an actual error counts as a failure.
---
--- NOTE: only use this when the export REALLY returns nothing. If it returns
--- 'false' on failure, 'Safe.ExportOk' is the right path - otherwise every
--- failed booking reports success.
function Safe.ExportVoid(target, method, ...)
    local resource, optional = unpackTarget(target)
    if not isRunning(resource) then
        notStarted(resource, optional, method)
        return false
    end

    local ok, err = pcall(function(...)
        exports[resource][method](exports[resource], ...)
    end, ...)

    if not ok then
        Safe.Log(resource, method, err)
        return false
    end

    return true
end

function Safe.Event(resource, eventName, ...)
    if not isRunning(resource) then
        Safe.Log(resource, eventName, 'resource not started')
        return false
    end

    local ok, err = pcall(TriggerEvent, eventName, ...)
    if not ok then
        Safe.Log(resource, eventName, err)
        return false
    end

    return true
end

function Safe.ClientEvent(resource, eventName, target, ...)
    if not isRunning(resource) then
        Safe.Log(resource, eventName, 'resource not started')
        return false
    end

    local ok, err = pcall(TriggerClientEvent, eventName, target, ...)
    if not ok then
        Safe.Log(resource, eventName, err)
        return false
    end

    return true
end

function Safe.Call(fn, ...)
    local ok, result = pcall(fn, ...)

    if not ok then
        if Log and Log.error then
            Log.error('Internal call failed: %s', tostring(result))
        else
            print(('[%s] internal call failed: %s'):format(RESOURCE, tostring(result)))
        end

        return nil
    end

    return result
end
