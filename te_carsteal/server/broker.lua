-- The broker: where he stands today and what the order book shows.

local place = math.random(#Config.Broker.places)
GlobalState.teCarstealBroker = place

local function brokerCoords()
    local p = Config.Broker.places[place]
    return vec3(p.x, p.y, p.z)
end

local function atBroker(src)
    return Security.DistanceCheck(src, brokerCoords(), 6.0)
end

local function book(src)
    local identifier = FW.GetIdentifier(src)
    local offers, expires = Offers.View(identifier)
    local order = ActiveOrders[src]

    return {
        ok         = true,
        reputation = Reputation.Summary(identifier),
        tiers      = Config.Reputation.tiers,
        offers     = offers,
        refreshIn  = math.max(0, expires - os.time()),
        police     = #FW.GetPolice(),
        order      = order and { label = order.label, stage = order.stage, left = math.max(0, order.endsAt - os.time()) } or nil,
        place      = Config.Broker.places[place].label,
    }
end

TE.callback.register('te_carsteal:broker:open', function(src)
    if not FW.GetIdentifier(src) then return { ok = false, reason = 'failed' } end
    if not atBroker(src) then return { ok = false, reason = 'too_far' } end

    return book(src)
end)

TE.callback.register('te_carsteal:broker:take', function(src, offerId, zones)
    if not Security.Cooldown('broker:take', 2000, src) then return { ok = false, reason = 'busy' } end
    if not atBroker(src) then return { ok = false, reason = 'too_far' } end

    local ok, reason = Orders.Take(src, tostring(offerId or ''), zones)
    if not ok then return { ok = false, reason = reason } end

    return book(src)
end)

TE.callback.register('te_carsteal:broker:cancel', function(src)
    if not Security.Cooldown('broker:cancel', 2000, src) then return { ok = false, reason = 'busy' } end
    if not atBroker(src) then return { ok = false, reason = 'too_far' } end

    Orders.Cancel(src)
    return book(src)
end)
