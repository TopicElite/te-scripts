-- Key system: shared helpers.
--
-- A vehicle carries two kinds of key IDs:
--   "char:<identifier>"  → personal key of one player
--   "job:<jobname>"      → every player with this job may drive
--
-- They are stored as a state bag on the vehicle entity:
--   Entity(veh).state.keys = { ["char:abc123"] = true, ["job:police"] = true }
--
-- Ephemeral: state bags only live as long as the vehicle exists. After a
-- despawn (store/impound/restart) all keys are gone. On the next spawn the
-- owner key is set again automatically. Keys handed to others have to be
-- given again – intended.

Keys = {}

function Keys.PersonalId(identifier)
    if not identifier or identifier == '' then return nil end
    return 'char:' .. identifier
end

function Keys.JobId(jobName)
    if not jobName or jobName == '' then return nil end
    return 'job:' .. jobName
end

--- Returns the list of key IDs a player "has":
--- his personal key and the key of his current job.
function Keys.PlayerKeyIds(identifier, jobName)
    local out = {}
    local p = Keys.PersonalId(identifier)
    local j = Keys.JobId(jobName)
    if p then out[#out+1] = p end
    if j then out[#out+1] = j end
    return out
end

--- Checks whether the key table (from the state bag) contains one of the player keys.
function Keys.TableHasAny(keyTable, playerKeyIds)
    if type(keyTable) ~= 'table' then return false end
    for _, id in ipairs(playerKeyIds) do
        if keyTable[id] then return true end
    end
    return false
end

--- Initial key table for a freshly spawned vehicle, derived from the
--- owner string:
---
---   "char1:abc"  → { ['char:char1:abc'] = true }
---                  Private vehicle: only the owner has a key,
---                  passengers need /givekey.
---
---   "job:police" → { ['job:police'] = true }
---                  Fleet vehicle: everyone with the job can drive without
---                  keys being handed out. Losing the job automatically
---                  means losing access.
function Keys.InitialForOwner(ownerStr)
    local out = {}
    if type(ownerStr) ~= 'string' or ownerStr == '' then return out end

    local fleetJob = ownerStr:match('^job:(.+)$')
    if fleetJob then
        out[Keys.JobId(fleetJob)] = true
    else
        out[Keys.PersonalId(ownerStr)] = true
    end
    return out
end
