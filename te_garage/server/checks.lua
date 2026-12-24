-- Server-side decisions for requests a client can send at will: where a
-- player must stand, who may report a failed take-out, which key requests
-- go through and which state bag writes are kept. No natives here, so the
-- rules can be tested on their own (src/test/lua/garage_checks_test.lua);
-- the callers in spawn.lua, main.lua, impound.lua and keys.lua read the
-- game state and pass plain values in.

GarageChecks = {}

local function xyz(p)
    if type(p) ~= 'table' and type(p) ~= 'userdata' and type(p) ~= 'vector3' and type(p) ~= 'vector4' then
        return nil
    end
    local x, y, z = tonumber(p.x), tonumber(p.y), tonumber(p.z)
    if not x or not y or not z then return nil end
    return x, y, z
end

--- Every point a player can legitimately use a garage from: the marker,
--- the NPC (own position or an override), the hall gate and each spawn
--- point (storing there is allowed with ParkAtSpawnPoints, and taking out
--- happens there).
function GarageChecks.points(garage, pedOverride)
    local out = {}
    if type(garage) ~= 'table' then return out end
    local function add(p)
        local x, y, z = xyz(p)
        if x then out[#out + 1] = { x = x, y = y, z = z } end
    end
    add(garage.coords)
    add(garage.ped)
    add(garage.gate)
    add(pedOverride)
    for _, s in ipairs(garage.spawn or {}) do add(s) end
    return out
end

function GarageChecks.near(points, pos, radius)
    local px, py, pz = xyz(pos)
    radius = tonumber(radius)
    if not px or not radius then return false end
    for _, p in ipairs(points or {}) do
        local dx, dy, dz = p.x - px, p.y - py, p.z - pz
        if dx * dx + dy * dy + dz * dz <= radius * radius then return true end
    end
    return false
end

--- May this player put a freshly taken-out vehicle back ('ownership' or
--- 'arrival' report)? Only the player who took it out, only while it is
--- not prepared yet, and only within the preparation budget plus a margin.
--- Anyone else would be deleting a vehicle that is in use.
function GarageChecks.problemReport(rec, src, now, windowMs)
    if type(rec) ~= 'table' then return false, 'not_tracked' end
    if rec.src ~= src then return false, 'not_spawner' end
    if rec.prepared then return false, 'prepared' end
    if not rec.unparkedAt then return false, 'not_unparked' end
    if (now or 0) - rec.unparkedAt > (windowMs or 0) then return false, 'too_late' end
    return true
end

--- What keys:apiGive does. The export is for vehicles another resource put
--- into the world without securing them; every vehicle te_garage or a
--- server script already looks after keeps its keys.
---   tracked  - taken out by te_garage
---   inDb     - the plate is in the vehicle table
---   managed  - the server set keys on it (te_garage or secureVehicle)
---   foreign  - managed only through this export earlier
---   holdsKey - the sender already has one of its keys
function GarageChecks.apiGive(s)
    if s.tracked then return 'refuse_tracked' end
    if s.inDb then return 'refuse_db' end
    if s.managed and s.holdsKey then return 'has_key' end
    if s.managed and not s.foreign then return 'refuse_secured' end
    return 'give'
end

--- Same keys table? The server compares what is in the state bag with what
--- it set itself.
function GarageChecks.sameKeys(a, b)
    if a == nil or b == nil then return a == b end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k, v in pairs(b) do if a[k] ~= v then return false end end
    return true
end

--- A 'keys' value that appeared in the state bag. 'keep' when it is what
--- the server set, otherwise 'revert' to the server's copy.
function GarageChecks.keysWrite(shadow, value)
    if GarageChecks.sameKeys(shadow, value) then return 'keep' end
    return 'revert'
end

--- A 'locked' value that appeared in the state bag. Locking is always fine
--- (other resources lock their vehicles through the bag, and a lock gains
--- nobody anything); unlocking a vehicle the server holds locked only
--- happens through te_garage itself.
function GarageChecks.lockWrite(shadow, value)
    if value == true then return 'accept' end
    if shadow == true then return 'revert' end
    return 'accept'
end

local function clamp(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

--- Condition written when storing. What the server reads from the entity
--- wins over what the client sends; the client's value only fills a gap
--- (no entity found, no fuel script that keeps the value in the state bag).
function GarageChecks.parkCondition(server, client)
    server, client = server or {}, client or {}
    local engine = clamp(server.engine, 0, 1000) or clamp(client.engine, 0, 1000) or 1000.0
    local body = clamp(server.body, 0, 1000) or clamp(client.body, 0, 1000) or 1000.0
    local fuel = clamp(server.fuel, 0, 100) or clamp(client.fuel, 0, 100) or 100
    return { engine = engine, body = body, fuel = math.floor(fuel + 0.5) }
end

--- Is a player of one of `jobs` close by? `nearby` lists the other players
--- within the radius as { job = name }. The sender's own job never counts,
--- so officers can still store their own cars next to colleagues.
function GarageChecks.chased(myJob, nearby, jobs)
    if type(jobs) ~= 'table' or next(jobs) == nil then return false end
    local wanted = {}
    for _, j in ipairs(jobs) do wanted[j] = true end
    if myJob and wanted[myJob] then return false end
    for _, p in ipairs(nearby or {}) do
        if p.job and wanted[p.job] then return true end
    end
    return false
end

--- Lock picking and hot-wiring: the result only counts after the minigame
--- could have been played at all.
function GarageChecks.crackInTime(startedAt, now, minMs)
    if not startedAt then return false end
    return (now or 0) - startedAt >= (minMs or 0)
end

local function plateKey(p)
    if type(p) ~= 'string' then return nil end
    p = p:gsub('^%s+', ''):gsub('%s+$', ''):lower()
    return p ~= '' and p or nil
end

--- Does the plate a client sends belong to the vehicle of its netId?
---   entityPlate - plate te_garage tracks for that entity (nil if untracked)
---   plateEntity - entity te_garage tracks for that plate (nil if untracked)
---   serverPlate - plate text the server sees on the entity
--- The tracking wins: right after taking out the server still sees the
--- random spawn plate. Untracked on both sides, the plate text decides.
function GarageChecks.plateBinding(s)
    local plate = plateKey(s.plate)
    if not plate or not s.entity then return false, 'no_vehicle' end
    if s.entityPlate then
        if plateKey(s.entityPlate) == plate then return true end
        return false, 'entity_has_other_plate'
    end
    if s.plateEntity and s.plateEntity ~= s.entity then return false, 'plate_on_other_entity' end
    if plateKey(s.serverPlate) == plate then return true end
    return false, 'plate_text_differs'
end

--- Impound release: what the late answer of the DELETE may still do.
--- Once the deadline settled the release (and refunded), nothing.
function GarageChecks.releaseAnswer(paid, settled, affected, recordless)
    if settled then return { ignore = true, refund = false, charged = false } end
    if paid and not ((affected or 0) > 0 or recordless) then
        return { refund = true, charged = false }
    end
    return { refund = false, charged = paid }
end

--- Impound release: the deadline passed. Refund only what is still held.
function GarageChecks.releaseDeadline(paid, settled)
    return paid and not settled
end
