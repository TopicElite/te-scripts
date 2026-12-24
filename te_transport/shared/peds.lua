-- Which bank employee takes the cargo at a delivery point: te_banking's teller when it stands at the point (the
-- options go onto that ped through te_bridge), otherwise an own ped of te_transport. Two peds on top of each
-- other at the same counter looked broken. Pure Lua, no natives: src/test/lua/te_transport_peds_test.lua.

TransportPeds = {}

-- metres between a delivery point and a teller that still count as the same counter
TransportPeds.SHARE_DISTANCE = 3.0

local function distance(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- The teller entity for each point: { [point id] = entity }; a point without a teller within maxDistance is
--- missing (own ped). tellers = te_banking's list { [branch id] = { entity, x, y, z } }, nil or empty when
--- te_banking does not run or has no tellers. A teller serves the closest point only.
function TransportPeds.plan(points, tellers, maxDistance)
    maxDistance = maxDistance or TransportPeds.SHARE_DISTANCE
    local best = {}   -- [point id] = { entity, d }
    for _, teller in pairs(type(tellers) == "table" and tellers or {}) do
        if type(teller) == "table" and tonumber(teller.entity) and tonumber(teller.x) and tonumber(teller.y)
            and tonumber(teller.z) then
            local closest, closestD = nil, nil
            for _, point in ipairs(points or {}) do
                local d = distance(point.coords, teller)
                if d <= maxDistance and (not closestD or d < closestD) then closest, closestD = point, d end
            end
            if closest and (not best[closest.id] or closestD < best[closest.id].d) then
                best[closest.id] = { entity = teller.entity, d = closestD }
            end
        end
    end
    local plan = {}
    for id, entry in pairs(best) do plan[id] = entry.entity end
    return plan
end

--- The steps from the current state to the plan, in an order that never leaves two peds at one point and never
--- leaves options behind: first the options move away from tellers that are no longer used, own peds go before
--- the options move onto a teller, own peds come only where no teller serves.
--- state = { own = { [point id] = ped }, shared = { [point id] = entity } }
--- → { { kind = "unshare"|"deleteOwn"|"share"|"spawn", id, entity? } }
function TransportPeds.steps(points, plan, state)
    local own, shared = state.own or {}, state.shared or {}
    local out = {}
    for _, point in ipairs(points or {}) do
        local id, wanted = point.id, plan[point.id]
        if shared[id] and shared[id] ~= wanted then out[#out + 1] = { kind = "unshare", id = id, entity = shared[id] } end
        if wanted then
            if own[id] then out[#out + 1] = { kind = "deleteOwn", id = id, entity = own[id] } end
            if shared[id] ~= wanted then out[#out + 1] = { kind = "share", id = id, entity = wanted } end
        elseif not own[id] then
            out[#out + 1] = { kind = "spawn", id = id }
        end
    end
    return out
end
