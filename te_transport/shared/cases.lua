-- Where every case of a tour is: in the trunk, in somebody's hands, handed over, or still at its station. Pure Lua:
-- the server decides with it (server/main.lua), the client uses the rules at the end for its target options.
-- A case never just disappears: hands that let go of it (death, disconnect, too far away) give it back to the place
-- it was taken from, so nothing is lost and nothing exists twice.

TransportCases = {}

---@class TransportCase
---@field holder number player who carries it
---@field from 'station'|'trunk'
---@field station string?
---@field counted boolean it is one of session.level (a case above the highest level is not)

--- Marks the station as visited; with a case it goes into the hands of `src` and raises the level by one, whichever
--- station it was. Above the highest level the value stays.
function TransportCases.collect(session, src, stationId, loaded, levels)
    session.visited[stationId] = true
    if not loaded then return false end
    local counted = levels[session.level + 1] ~= nil
    if counted then
        session.level = session.level + 1
        session.value = levels[session.level]
    end
    session.case = { holder = src, from = 'station', station = stationId, counted = counted }
    if session.waiting then session.waiting[stationId] = nil end
    return true
end

--- True when this station gave a case that came back: it is there for certain, no second roll.
function TransportCases.isWaiting(session, stationId)
    return session.waiting ~= nil and session.waiting[stationId] == true
end

--- Earned cases that lie in the trunk right now.
function TransportCases.inTrunk(session)
    local inHands = session.case and session.case.counted and 1 or 0
    return math.max(0, session.level - session.casesDelivered - inHands)
end

function TransportCases.isHolder(session, src)
    return session.case ~= nil and session.case.holder == src
end

function TransportCases.take(session, src)
    if session.case or TransportCases.inTrunk(session) < 1 then return false end
    session.case = { holder = src, from = 'trunk', counted = true }
    return true
end

function TransportCases.store(session, src)
    if not TransportCases.isHolder(session, src) then return false end
    session.case = nil
    return true
end

--- True when the bank takes cases one by one; a test run and a tour of empty stations have none.
function TransportCases.needsCases(session)
    return not session.testMode and session.level > 0
end

--- True when the crew was at every station of its route.
function TransportCases.allVisited(session)
    for _, id in ipairs(session.orderedStationIds or {}) do
        if not session.visited[id] then return false end
    end
    return true
end

--- Hands the case of `src` over. → true, is it the last one
function TransportCases.deliver(session, src)
    if not TransportCases.isHolder(session, src) then return false, false end
    session.case = nil
    session.casesDelivered = session.casesDelivered + 1
    return true, session.casesDelivered >= session.level
end

--- The hands let go: back to where the case came from. → 'trunk' | 'station', nil without a case
function TransportCases.giveBack(session, levels)
    local case = session.case
    if not case then return nil end
    session.case = nil
    if case.from ~= 'station' then return 'trunk' end
    session.visited[case.station] = nil
    session.waiting = session.waiting or {}
    session.waiting[case.station] = true
    if case.counted then
        session.level = session.level - 1
        session.value = levels[session.level]
    end
    return 'station'
end

--- Why the hands no longer hold the case, nil while they do. distance = metres to the van (nil: no position).
function TransportCases.problem(present, dead, distance, limit)
    if not present then return 'gone' end
    if dead then return 'death' end
    if distance and distance > limit then return 'range' end
    return nil
end

--- What a robbery finds: the share of the cases that were not handed over yet.
function TransportCases.lootValue(session)
    if session.delivered then return 0 end
    if session.level < 1 then return session.value end
    return math.floor(session.value * (session.level - session.casesDelivered) / session.level)
end

--- The state everybody near the van may see (state bag te_transport_tour).
function TransportCases.tour(session)
    return {
        driver = session.driver,
        point = session.deliveryPointId,
        level = session.level,
        trunk = TransportCases.inTrunk(session),
        test = session.testMode == true,
        delivered = session.delivered == true,
        robbed = session.robbery.doorOpen == true,
    }
end

-- ---- rules of the client ----

--- carried = { netId } of the local player's case or nil.
function TransportCases.mayStore(tour, carried, netId)
    return tour ~= nil and carried ~= nil and carried.netId == netId and not tour.robbed
end

function TransportCases.mayTake(tour, carried, isSecurity)
    return tour ~= nil and carried == nil and isSecurity == true
        and not tour.test and not tour.delivered and not tour.robbed and (tour.trunk or 0) > 0
end

function TransportCases.mayReturn(tour, serverId)
    return tour ~= nil and tour.driver == serverId and (tour.delivered == true or tour.robbed == true)
end

--- With a case in the hands: inside the van it goes into the trunk, any other vehicle is refused. The vehicles are
--- entity handles, 0 = none.
function TransportCases.enter(van, inside, entering)
    if inside ~= 0 then return inside == van and 'store' or 'leave' end
    if entering ~= 0 and entering ~= van then return 'refuse' end
    return nil
end

--- An amount as a player reads it, with the separators and the place of the currency sign of the language.
function TransportMoney(amount, lang)
    local digits = tostring(math.floor(tonumber(amount) or 0))
    local german = lang == 'de'
    digits = digits:reverse():gsub('(%d%d%d)', german and '%1.' or '%1,'):reverse():gsub('^[.,]', '')
    return german and digits .. ' $' or '$' .. digits
end
