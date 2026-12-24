-- The order book of the broker. Every character sees its own offers; they stay until
-- Config.Offers.refresh is up or one is taken.

Offers = {}

-- identifier -> { expires, list = { { id, model, label, tier, pay, paint, tracker } } }
local books = {}

local serial = 0

local function pick(pool)
    return pool[math.random(#pool)]
end

--- An offer from the tier the reputation allows. The own tier comes twice as often as the ones below,
--- so the book grows with the reputation.
local function draw(maxTier, taken)
    local pool = {}

    for _, v in ipairs(Config.Vehicles) do
        if v.tier <= maxTier and not taken[v.model] then
            pool[#pool + 1] = v
            if v.tier == maxTier then pool[#pool + 1] = v end
        end
    end

    if #pool == 0 then return nil end

    local v = pick(pool)
    local paint = pick(Config.Paints)
    local tracker = math.random() < (Config.Tracker.chance[v.tier] or 0.5)
    serial = serial + 1

    return {
        id      = ('%x%x'):format(serial, math.random(0x1000, 0xFFFF)),
        model   = v.model,
        label   = v.label,
        tier    = v.tier,
        pay     = v.pay,
        paint   = paint.id,
        colour  = paint.label,
        tracker = tracker,
        -- The broker does not know for sure: a quarter of the vehicles without a tracker counts as suspect
        -- anyway.
        rumour  = tracker or math.random() < 0.25,
    }
end

local function fill(identifier, maxTier)
    local list, taken = {}, {}

    for _ = 1, Config.Offers.count do
        local offer = draw(maxTier, taken)
        if not offer then break end

        taken[offer.model] = true
        list[#list + 1] = offer
    end

    books[identifier] = { expires = os.time() + Config.Offers.refresh, list = list }
    return books[identifier]
end

function Offers.For(identifier)
    local tier = Orders.Tier(Reputation.Get(identifier).points)
    local book = books[identifier]

    if not book or book.expires <= os.time() then book = fill(identifier, tier) end

    return book
end

function Offers.Take(identifier, id)
    local book = books[identifier]
    if not book or book.expires <= os.time() then return nil end

    for i, offer in ipairs(book.list) do
        if offer.id == id then
            table.remove(book.list, i)
            -- After taking one there is a fresh book once he comes back.
            books[identifier] = nil
            return offer
        end
    end
end

--- What the UI shows. Whether there really is a tracker is not in it.
function Offers.View(identifier)
    local book = Offers.For(identifier)
    local out = {}

    for _, offer in ipairs(book.list) do
        out[#out + 1] = {
            id      = offer.id,
            label   = offer.label,
            tier    = offer.tier,
            pay     = offer.pay,
            colour  = offer.colour,
            rumour  = offer.rumour,
            police  = Config.Police.minimum[offer.tier] or 0,
        }
    end

    return out, book.expires
end
