-- House upkeep: house plant, prepaid power and defects.
--
-- The state of a house is a small table of points in time and is kept as JSON in
-- the column upkeep of the assigned house:
--
--   plant    when it was last watered
--   power    until when the power is paid
--   auto     whether the standing order runs
--   defects  open defects as a list of { i = spot, t = since when }
--   next     when the next defect is due
--
-- None of it is updated on a timer. How thirsty the plant is, whether there is power
-- and how bad a defect has become follows from the time when looking it up.
-- It is only written when a player does something, when a defect is due on entering
-- and when the standing order charges.
--
-- Only someone with a key who stands in the house gets to see the state. It therefore
-- does not go to everyone with the general house state, but on request.

Upkeep = {}

local RES = GetCurrentResourceName()
local DAY = 86400
local HOUR = 3600

-- No house evaluates more defect spots than this, no matter how many the catalog lists.
local MAX_SPOTS = 12

-- Consumption of the old upkeep, only still needed to take over its state:
-- points out of 100 that plant and tank lost per day.
local OLD_PLANT_PER_DAY = 25
local OLD_TANK_PER_DAY = 20

local cfg = Config.Upkeep

local function pricedPack(index)
    local pack = cfg.power.packages[index]
    if not pack then return nil end
    return { days = pack.days, price = Economy.Price(Economy.PowerKey(pack.days)) }
end

local function pricedPackages()
    local list = {}
    for index in ipairs(cfg.power.packages) do list[index] = pricedPack(index) end
    return list
end

local function craftsmanPrices()
    return Economy.Price(Economy.Keys.craftsmanMinor), Economy.Price(Economy.Keys.craftsmanMajor)
end

-- House numbers whose state was created on load and still has to be written.
local unsaved = {}

-- src -> { houseId, index, id }: who is working on which defect right now. Which spot
-- it is comes from here and not from the client's message.
local fixing = {}

-- Refunds that did not go through (bank down and recipient not online). They
-- stay queued and are retried on the standing order's interval.
local stuck = {}

local function cash(amount)
    return Audit.Money(amount)
end

--- A duration in words: "2 days 5 hours", "7 hours" or "less than 1 hour".
--- Written out because the text stands in the middle of sentences and an abbreviation at
--- the end of a sentence would add a second period.
local function span(seconds)
    seconds = math.max(0, math.floor(seconds))

    local L = Lang.upkeep
    local days = seconds // DAY
    local hours = (seconds % DAY) // HOUR
    local dayPart = (days == 1 and L.span_day or L.span_days):format(days)
    local hourPart = (hours == 1 and L.span_hour or L.span_hours):format(hours)

    if days > 0 and hours > 0 then return ('%s %s'):format(dayPart, hourPart) end
    if days > 0 then return dayPart end
    if hours > 0 then return hourPart end

    return L.span_under_hour
end

--- How long ago something was: "3 days ago", "5 hours ago" or "just now".
local function ago(seconds)
    seconds = math.max(0, math.floor(seconds))

    local L = Lang.upkeep
    local days = seconds // DAY
    local hours = seconds // HOUR

    if days >= 1 then return days == 1 and L.ago_day or L.ago_days:format(days) end
    if hours >= 1 then return hours == 1 and L.ago_hour or L.ago_hours:format(hours) end

    return L.ago_now
end

--- When the next defect is due. A neglected house breaks down faster.
local function rollNext(now, neglected)
    local d = cfg.defects
    local days = d.everyMin + math.random() * math.max(0, d.everyMax - d.everyMin)

    if neglected then days = days * d.neglect / 100 end

    return now + math.floor(days * DAY)
end

--- The state of a house that is being assigned right now.
function Upkeep.Fresh(now)
    now = now or os.time()

    return {
        plant   = now,
        power   = now + cfg.power.startDays * DAY,
        auto    = false,
        defects = {},
        next    = rollNext(now, false),
    }
end

--- What is in the column, brought into the shape used for calculating here. If a value
--- is missing or nonsense, the one of a fresh house takes its place.
local function tidy(raw, now)
    local base = Upkeep.Fresh(now)
    local defects = {}
    local seen = {}

    for _, entry in ipairs(type(raw.defects) == 'table' and raw.defects or {}) do
        local index = type(entry) == 'table' and math.tointeger(tonumber(entry.i))

        if index and index >= 1 and index <= MAX_SPOTS and not seen[index] then
            seen[index] = true
            defects[#defects + 1] = { i = index, t = math.tointeger(tonumber(entry.t)) or now }
        end
    end

    return {
        plant   = math.tointeger(tonumber(raw.plant)) or base.plant,
        power   = math.tointeger(tonumber(raw.power)) or base.power,
        auto    = raw.auto == true,
        defects = defects,
        next    = math.tointeger(tonumber(raw.next)) or base.next,
    }
end

--- Takes over the state of the old upkeep from its columns (care_*), so that nobody loses
--- anything in the switch: a half-dried plant stays one, a running power subscription
--- becomes a standing order and its paid period becomes credit, open damage
--- becomes defects. Whoever would have less power left than the starting credit
--- gets the starting credit - the switch should not leave any house dark.
local function adopt(row, now)
    local state = Upkeep.Fresh(now)

    local plant = tonumber(row.care_plant)
    if plant then
        plant = math.max(0, math.min(100, plant))
        state.plant = now - math.floor((100 - plant) / OLD_PLANT_PER_DAY * DAY)
    end

    local subscribed = row.care_sub == 1 or row.care_sub == true
    local paidUntil = tonumber(row.care_sub_paid) or 0
    local left = 0

    if subscribed and paidUntil > now then
        left = paidUntil - now
    else
        local tank = tonumber(row.care_power)
        local since = tonumber(row.care_power_at) or 0

        if tank then
            if subscribed and paidUntil > since then since = paidUntil end
            if since > 0 then
                tank = tank - math.floor((now - since) / (DAY / OLD_TANK_PER_DAY))
            end

            left = math.floor(math.max(0, math.min(100, tank)) / OLD_TANK_PER_DAY * DAY)
        end
    end

    state.power = now + math.max(left, cfg.power.startDays * DAY)
    state.auto = subscribed

    local mask = math.tointeger(tonumber(row.care_damage)) or 0
    local index = 1

    while mask > 0 and index <= MAX_SPOTS do
        if mask & 1 == 1 then
            state.defects[#state.defects + 1] = { i = index, t = now }
        end

        mask = mask >> 1
        index = index + 1
    end

    return state
end

--- The state from a row of te_housing_owned_houses. If there is none yet,
--- it is built from the columns of the old upkeep and queued for writing.
function Upkeep.FromRow(row)
    local now = os.time()
    local raw = Housing.Decode(row.upkeep)

    if raw then return tidy(raw, now) end

    unsaved[tostring(row.house_id)] = true
    return adopt(row, now)
end

--- The state as text, as it is stored in the column upkeep. retryAt stays out: when
--- the standing order tries again only holds until the next restart.
local function encode(state)
    return json.encode({
        plant   = state.plant,
        power   = state.power,
        auto    = state.auto,
        defects = state.defects,
        next    = state.next,
    })
end

Upkeep.Encode = encode

--- The UPDATE for the state of a house, without sending it - so it can sit in a
--- transaction next to other queries.
function Upkeep.Statement(houseId, state)
    return {
        query  = 'UPDATE `te_housing_owned_houses` SET `upkeep` = @upkeep WHERE `house_id` = @house_id',
        values = { ['@upkeep'] = encode(state), ['@house_id'] = houseId },
    }
end

--- Writes the state. Returns the number of changed rows: where money was moved,
--- it has to be greater than zero.
local function write(houseId, state)
    local statement = Upkeep.Statement(houseId, state)

    return DB.Update(statement.query, statement.values)
end

--- Writes what was newly created on load. Runs once during startup, after the houses
--- are loaded. Returns how many houses were taken over and which ones could not
--- be written.
function Upkeep.SaveAdopted()
    local ids = {}
    for houseId in pairs(unsaved) do ids[#ids + 1] = houseId end
    table.sort(ids)

    local saved, failed = 0, {}

    -- In blocks, so that a large number of houses does not hang on the database
    -- as one transaction.
    for from = 1, #ids, 50 do
        local last = math.min(from + 49, #ids)
        local statements = {}

        for i = from, last do
            local house = Houses[ids[i]]
            if house then statements[#statements + 1] = Upkeep.Statement(ids[i], house.upkeep) end
        end

        if #statements == 0 or DB.Transaction(statements) then
            for i = from, last do unsaved[ids[i]] = nil end
            saved = saved + #statements
        else
            for i = from, last do failed[#failed + 1] = ids[i] end
        end
    end

    return saved, failed
end

--- The old upkeep kept paid but not yet delivered refills in
--- te_housing_orders. Whoever has one open gets the credit the delivery
--- would have brought instead - a full tank, so 100 points at the old consumption.
--- The row is removed afterwards; the table itself stays.
---
--- An order for a house that nobody owns any more stays where it is
--- and is named in the console: the money then has to be returned by hand.
function Upkeep.AdoptOrders()
    if not DB.TableExists('te_housing_orders') then return 0 end

    local credit = math.floor(100 / OLD_TANK_PER_DAY * DAY)
    local adopted = 0

    for _, row in ipairs(DB.Query('SELECT `house_id`, `identifier`, `price` FROM `te_housing_orders`')) do
        local houseId = tostring(row.house_id)
        local house = Houses[houseId]

        if house then
            local before = house.upkeep.power
            house.upkeep.power = math.max(before, os.time()) + credit

            if DB.Transaction({
                Upkeep.Statement(houseId, house.upkeep),
                { query = 'DELETE FROM `te_housing_orders` WHERE `house_id` = @house_id', values = { ['@house_id'] = houseId } },
            }) then
                adopted = adopted + 1
            else
                house.upkeep.power = before
                Log.Error(RES, 'could not turn the open order of house %s into power credit, it is tried again at the next start', houseId)
            end
        else
            Log.Warn(RES, 'house %s has an open order of %s$ paid by %s but no owner any more, refund it by hand',
                houseId, tostring(row.price), tostring(row.identifier))
        end
    end

    return adopted
end

--- A copy of the state in which whatever the house just got starts anew:
--- parts = { plant = true, power = true, damage = true }. The caller writes it
--- (Upkeep.Statement) and attaches it to the house afterwards.
function Upkeep.Renewed(state, parts, now)
    now = now or os.time()

    local copy = { plant = state.plant, power = state.power, auto = state.auto, next = state.next, defects = {} }

    for i, defect in ipairs(state.defects) do
        copy.defects[i] = { i = defect.i, t = defect.t }
    end

    if parts.plant then copy.plant = now end
    if parts.power then copy.power = now + cfg.power.startDays * DAY end

    if parts.damage then
        copy.defects = {}
        copy.next = rollNext(now, false)
    end

    return copy
end

-- ------------------------------------------------------------------ Looking up

--- How a plant is doing that was last watered this many seconds ago.
function Upkeep.PlantStage(seconds)
    local days = seconds / DAY
    local p = cfg.plant

    if days >= p.deadAfter then return 'dead' end
    if days >= p.wiltedAfter then return 'wilted' end
    if days >= p.thirstyAfter then return 'thirsty' end

    return 'fresh'
end

local STAGE_RANK = { fresh = 0, thirsty = 1, wilted = 2, dead = 3 }

--- The plants of a house in one figure: what gets tended is the catalog plants the residents
--- have placed in the house (server/furniture/props.lua). Returns how many there
--- are, how the worst one is doing, how many are in each state and when the
--- one forgotten the longest last got water.
local function plants(houseId, now)
    local count, worst, oldest = 0, 'fresh', now
    local stages = { fresh = 0, thirsty = 0, wilted = 0, dead = 0 }

    for _, item in ipairs(Props.Plants(houseId)) do
        local stage = Upkeep.PlantStage(now - item.watered)

        count = count + 1
        stages[stage] = stages[stage] + 1

        if STAGE_RANK[stage] > STAGE_RANK[worst] then worst = stage end
        if item.watered < oldest then oldest = item.watered end
    end

    return count, worst, stages, oldest
end

local function isMajor(defect, now)
    return now - defect.t >= cfg.defects.worseAfter * DAY
end

--- How many defect spots this object has.
local function spotCount(catalog)
    if not catalog or type(catalog.damage) ~= 'table' then return 0 end

    return math.min(#catalog.damage, MAX_SPOTS)
end

--- The open defects that also exist on this object. After a change of the
--- interior the state may list spots that the new one does not have.
local function openDefects(state, catalog)
    local count = spotCount(catalog)
    local list = {}

    for _, defect in ipairs(state.defects) do
        if defect.i <= count then list[#list + 1] = defect end
    end

    return list
end

--- Does the house have power? Objects without a meter point are on the grid.
function Upkeep.HasPower(houseId)
    local catalog = AllHouses[houseId]
    if not catalog or not catalog.power then return true end

    local house = Houses[houseId]
    if not house then return true end

    return os.time() < house.upkeep.power
end

--- The condition of the house, 100 to 0.
function Upkeep.Condition(houseId)
    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    if not house or not catalog then return 100 end

    local state = house.upkeep
    local now = os.time()
    local c = cfg.condition
    local value = 100

    local count, worst = plants(houseId, now)

    if count > 0 then
        value = value - (c[worst] or 0)
    end

    for _, defect in ipairs(openDefects(state, catalog)) do
        value = value - (isMajor(defect, now) and c.major or c.minor)
    end

    if catalog.power and now >= state.power then
        value = value - c.noPower
    end

    return math.max(0, math.min(100, value))
end

--- What the client needs for the points in the interior.
local function view(houseId)
    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    if not house or not catalog then return nil end

    local state = house.upkeep
    local now = os.time()
    local out = {}

    if catalog.power then
        local left = state.power - now

        out.power = {
            on   = left > 0,
            text = left > 0 and span(left) or nil,
            auto = state.auto,
        }
    end

    if spotCount(catalog) > 0 then
        out.defects = {}

        for _, defect in ipairs(openDefects(state, catalog)) do
            out.defects[#out.defects + 1] = { i = defect.i, major = isMajor(defect, now) }
        end
    end

    return out
end

--- Whoever has a key and stands in the house may tend to it. The points lie
--- in the interior; measured against the front door anyone in front of it would be in reach.
local function mayTend(src, houseId)
    local identifier = FW.GetIdentifier(src)
    if not identifier or PlayerInHouse[identifier] ~= houseId then return false end

    return Housing.HasAccess(houseId, identifier)
end

--- Sends the state to everyone with a key who is in the house right now.
local function push(houseId)
    local shown = view(houseId)
    if not shown then return end

    for identifier, inside in pairs(PlayerInHouse) do
        if inside == houseId and Housing.HasAccess(houseId, identifier) then
            local target = FW.GetSource(identifier)
            if target then TriggerClientEvent('te_housing:upkeep:view', target, houseId, shown) end
        end
    end
end

--- Returns money. If that fails, the amount stays queued instead of disappearing.
local function refund(target, amount, reason, houseId)
    if Money.Add(target, amount, reason) then return end

    local identifier = type(target) == 'number' and FW.GetIdentifier(target) or target

    stuck[#stuck + 1] = { identifier = identifier, amount = amount, reason = reason }

    Log.Error(RES, 'could not refund %d$ to %s (%s), it stays queued until the next restart', amount,
        tostring(identifier), reason)
    Audit.Log('RefundStuck', identifier, houseId, 'Amount', cash(amount), 'For', reason)
end

--- Refusal in a callback: the player gets the message, the caller a false -
--- the page in the house menu then does not reload.
local function refuse(data)
    Notify(data)
    return false
end

--- Tries every queued refund once more and keeps whatever failed again.
local function retryRefunds()
    if #stuck == 0 then return end

    local open = {}

    for _, entry in ipairs(stuck) do
        if Money.Add(entry.identifier, entry.amount, entry.reason) then
            Log.Info(RES, 'refunded %d$ to %s after all (%s)', entry.amount, tostring(entry.identifier), entry.reason)
        else
            open[#open + 1] = entry
        end
    end

    stuck = open
end

-- ------------------------------------------------------------------- Visit

--- Whoever goes in with a key finds what became due in the meantime:
--- at most one new defect per visit, no matter how long nobody was there. Plus exactly
--- one hint about the most urgent thing.
function Upkeep.Visit(houseId, src)
    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    if not house or not catalog then return end

    local state = house.upkeep
    local now = os.time()
    local _, stage = plants(houseId, now)
    local powered = Upkeep.HasPower(houseId)
    local appeared = false

    if spotCount(catalog) > 0 and now >= state.next then
        local taken = {}
        for _, defect in ipairs(state.defects) do taken[defect.i] = true end

        local free = {}
        for index = 1, spotCount(catalog) do
            if not taken[index] then free[#free + 1] = index end
        end

        if #free > 0 then
            state.defects[#state.defects + 1] = { i = free[math.random(#free)], t = now }
            appeared = true
        end

        state.next = rollNext(now, stage == 'dead' or not powered)

        write(houseId, state)
        if appeared then push(houseId) end
    end

    local L = Lang.upkeep
    local hint

    if not powered then
        hint = L.hint_no_power
    elseif appeared then
        hint = L.hint_new_defect
    elseif catalog.power and state.power - now < cfg.power.warnHours * HOUR and not state.auto then
        hint = L.hint_power_low:format(span(state.power - now))
    elseif stage == 'dead' then
        hint = L.hint_plant_dead
    elseif stage == 'wilted' then
        hint = L.hint_plant_wilted
    elseif stage == 'thirsty' then
        hint = L.hint_plant_thirsty
    end

    if hint then Notify({ target = src, description = hint, type = 'info' }) end
end

TE.callback.register('upkeep:view', function(src, houseId)
    if type(houseId) ~= 'string' or not mayTend(src, houseId) then return false end

    return view(houseId) or false
end)

-- The "Upkeep" page in the house menu: the same state, plus the prices.
TE.callback.register('upkeep:page', function(src, houseId)
    houseId = houseId and tostring(houseId)

    local house = houseId and Houses[houseId]
    local catalog = houseId and AllHouses[houseId]
    if not house or not catalog then
        return { success = false, message = Lang.common.no_house }
    end

    local identifier = FW.GetIdentifier(src)
    if not Housing.HasAccess(houseId, identifier) then
        return { success = false, message = Lang.common.no_access }
    end

    local state = house.upkeep
    local now = os.time()
    local page = {
        success   = true,
        owner     = house.owner == identifier,
        condition = Upkeep.Condition(houseId),
    }

    local count, worst, stages, oldest = plants(houseId, now)

    if count > 0 then
        local L = Lang.upkeep
        local parts = {}

        if stages.thirsty > 0 then parts[#parts + 1] = L.plants_thirsty:format(stages.thirsty) end
        if stages.wilted > 0 then parts[#parts + 1] = L.plants_wilted:format(stages.wilted) end
        if stages.dead > 0 then parts[#parts + 1] = L.plants_dead:format(stages.dead) end

        local plantUnit = Economy.Price(Economy.Keys.plant)

        page.plant = {
            stage = worst,
            count = count,
            dead  = stages.dead,
            text  = #parts > 0 and table.concat(parts, ', ') or L.plants_fine,
            since = ago(now - oldest),
            price = plantUnit and math.floor(plantUnit * stages.dead) or nil,
        }
    end

    if spotCount(catalog) > 0 then
        local minor, major = 0, 0

        for _, defect in ipairs(openDefects(state, catalog)) do
            if isMajor(defect, now) then major = major + 1 else minor = minor + 1 end
        end

        local craftsmanMinor, craftsmanMajor = craftsmanPrices()

        page.defects = {
            spots = spotCount(catalog),
            minor = minor,
            major = major,
            price = craftsmanMinor and craftsmanMajor and (minor * craftsmanMinor + major * craftsmanMajor) or nil,
        }
    end

    if catalog.power then
        local left = state.power - now
        local standing = pricedPack(cfg.power.standing.package) or pricedPack(#cfg.power.packages)

        page.power = {
            on       = left > 0,
            left     = left > 0 and span(left) or nil,
            ends     = left > 0 and state.power or nil,
            auto     = state.auto,
            packages = pricedPackages(),
            maxDays  = cfg.power.maxDays,
            standing = { days = standing.days, price = standing.price, under = cfg.power.standing.underHours },
            storage  = cfg.power.locksStorage,
        }
    end

    return page
end)

-- ------------------------------------------------------------------ Plant

-- Watering and repairing are events: an action in the interior comes before them, and
-- what comes out of it is shown by the state that push() sends out. Everything that costs
-- money is a callback - meter and house menu wait for the answer and refresh afterwards.
--
-- Watering happens at the single plant: id is the piece of furniture.
RegisterNetEvent('te_housing:upkeep:water', function(houseId, id)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:upkeep', 1500, src) then return end

    if not Houses[houseId] then return end

    if not mayTend(src, houseId) then
        return Notify({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    local item = Props.Plant(houseId, id)
    if not item then return end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or #(GetEntityCoords(ped) - vec3(item.x, item.y, item.z)) > cfg.plant.reach then
        return Notify({ target = src, description = Lang.upkeep.plant_far, type = 'error' })
    end

    local stage = Upkeep.PlantStage(os.time() - item.watered)

    if stage == 'fresh' then
        return Notify({ target = src, description = Lang.upkeep.plant_fine, type = 'info' })
    end

    if stage == 'dead' then
        return Notify({ target = src, description = Lang.upkeep.plant_gone, type = 'error' })
    end

    if not Props.Water(houseId, { item.id }) then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Notify({ target = src, description = Lang.upkeep.watered, type = 'success' })
    Housing.Log(houseId, 'upkeep_water', src)
end)

-- Replaces what has died: all dead plants of the house at once, or -
-- with id - only the one the player is standing at.
TE.callback.register('upkeep:plant', function(src, houseId, seen, id)
    if type(houseId) ~= 'string' then return false end
    if not Security.Cooldown('te_housing:upkeep:pay', 2500, src) then return false end

    local house = Houses[houseId]
    if not house then return false end

    if not mayTend(src, houseId) then
        return refuse({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    local now = os.time()
    local dead = {}

    for _, item in ipairs(Props.Plants(houseId)) do
        if (id == nil or item.id == id) and Upkeep.PlantStage(now - item.watered) == 'dead' then
            dead[#dead + 1] = item.id
        end
    end

    if #dead == 0 then
        return refuse({ target = src, description = Lang.upkeep.plant_alive, type = 'info' })
    end

    local unit = Economy.Price(Economy.Keys.plant)
    if not unit then
        return refuse({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end

    local price = math.floor(unit * #dead)
    if not Money.Agreed(src, price, seen) then return false end

    local reason = Lang.booking.plants:format(houseId)
    local missing = price - Money.Balance(src)

    if missing > 0 then
        return refuse({ target = src, description = Lang.upkeep.money_missing:format(cash(missing)), type = 'error' })
    end

    if not Money.Remove(src, price, reason) then
        return refuse({ target = src, description = Lang.upkeep.pay_failed, type = 'error' })
    end

    -- The booking waited. Meanwhile the house may have been sold and assigned anew under
    -- the same number; then a different table hangs behind the number.
    if Houses[houseId] ~= house then
        refund(src, price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if not Props.Water(houseId, dead) then
        refund(src, price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Notify({ target = src, description = Lang.upkeep.plant_bought:format(cash(price), #dead), type = 'success' })
    Housing.Log(houseId, 'upkeep_plant', src)
    Housing.PaymentSlip(src, 'success', houseId, price, Lang.payment.plants)
    Audit.Log('PlantBought', src, houseId, 'Count', #dead, 'Price', cash(price))

    return true
end)

-- ------------------------------------------------------------------- Defects

local function findDefect(state, index)
    for position, defect in ipairs(state.defects) do
        if defect.i == index then return position, defect end
    end

    return nil
end

RegisterNetEvent('te_housing:upkeep:fix', function(houseId, index)
    local src = source
    index = math.tointeger(index)
    if type(houseId) ~= 'string' or not index then return end
    if not Security.Cooldown('te_housing:upkeep', 1500, src) then return end

    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    if not house or index < 1 or index > spotCount(catalog) then return end

    local _, defect = findDefect(house.upkeep, index)
    if not defect then return end

    if not mayTend(src, houseId) then
        return Notify({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    -- The spot comes from the catalog, never from the call.
    local point = catalog.damage[index]
    local grade = isMajor(defect, os.time()) and 'major' or 'minor'

    local round = Games.Deal(src, {
        game    = 'parts',
        purpose = 'fix',
        setup   = cfg.defects.game[grade],
        spot    = vec3(point.x, point.y, point.z),
        reach   = Config.Marker.drawDistance,
        tries   = { n = 6, perMs = 120000 },
    })

    if not round then
        return Notify({ target = src, description = Lang.upkeep.fix_often, type = 'error' })
    end

    fixing[src] = { houseId = houseId, index = index, id = round.id }

    TriggerClientEvent('te_housing:upkeep:fixRound', src, houseId, index, round)
end)

RegisterNetEvent('te_housing:upkeep:fixDone', function(id, result)
    local src = source
    local job = fixing[src]
    fixing[src] = nil

    if type(id) ~= 'string' or not job or job.id ~= id then return end

    local ok, why = Games.Settle(src, id, result)

    if not ok then
        -- Losing is normal and not logged. Anything else means the message did not match
        -- what the server dealt out.
        if why ~= 'lost' then
            local report = Games.Suspicious(why) and Log.Warn or Log.Debug
            report(RES, 'repair of player %d at house %s was not accepted: %s', src, job.houseId, why)
        end

        return Notify({ target = src, description = Lang.upkeep.fix_failed, type = 'error' })
    end

    -- The whole game lies between dealing and settling. Meanwhile someone else may
    -- have fixed the spot, and the house may have been vacated.
    local house = Houses[job.houseId]
    if not house then return end

    local position = findDefect(house.upkeep, job.index)
    if not position then
        return Notify({ target = src, description = Lang.upkeep.fix_gone, type = 'info' })
    end

    if not mayTend(src, job.houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    table.remove(house.upkeep.defects, position)
    write(job.houseId, house.upkeep)
    push(job.houseId)

    Notify({ target = src, description = Lang.upkeep.fixed, type = 'success' })
    Housing.Log(job.houseId, 'upkeep_fix', src)
end)

-- The craftsman fixes everything that is open in one go, for money.
TE.callback.register('upkeep:craftsman', function(src, houseId, seen)
    if type(houseId) ~= 'string' then return false end
    if not Security.Cooldown('te_housing:upkeep:pay', 2500, src) then return false end

    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    if not house or not catalog then return false end

    if not mayTend(src, houseId) then
        return refuse({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    local state = house.upkeep
    local now = os.time()
    local price = 0
    local booked = {}
    local craftsmanMinor, craftsmanMajor = craftsmanPrices()

    if not craftsmanMinor or not craftsmanMajor then
        return refuse({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end

    for _, defect in ipairs(openDefects(state, catalog)) do
        price = price + (isMajor(defect, now) and craftsmanMajor or craftsmanMinor)
        booked[defect.i] = true
    end
    price = math.floor(price)

    if price <= 0 then
        return refuse({ target = src, description = Lang.upkeep.craftsman_none, type = 'info' })
    end
    if not Money.Agreed(src, price, seen) then return false end

    local reason = Lang.booking.craftsman:format(houseId)
    local missing = price - Money.Balance(src)

    if missing > 0 then
        return refuse({ target = src, description = Lang.upkeep.money_missing:format(cash(missing)), type = 'error' })
    end

    if not Money.Remove(src, price, reason) then
        return refuse({ target = src, description = Lang.upkeep.pay_failed, type = 'error' })
    end

    if Houses[houseId] ~= house then
        refund(src, price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    -- What was paid for gets fixed. A defect that came up during the booking
    -- stays open.
    local before = state.defects
    local kept, count = {}, 0

    for _, defect in ipairs(before) do
        if booked[defect.i] then
            count = count + 1
        else
            kept[#kept + 1] = defect
        end
    end

    -- If someone fixed everything themselves in the meantime, there is nothing left to pay.
    if count == 0 then
        refund(src, price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.upkeep.craftsman_none, type = 'info' })
    end

    state.defects = kept

    if write(houseId, state) <= 0 then
        state.defects = before
        refund(src, price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    push(houseId)

    Notify({ target = src, description = Lang.upkeep.craftsman_done:format(cash(price)), type = 'success' })
    Housing.Log(houseId, 'upkeep_craftsman', src)
    Housing.PaymentSlip(src, 'success', houseId, price, Lang.payment.craftsman)
    Audit.Log('CraftsmanPaid', src, houseId, 'Defects', count, 'Price', cash(price))

    return true
end)

-- --------------------------------------------------------------------- Power

TE.callback.register('upkeep:charge', function(src, houseId, choice, seen)
    choice = math.tointeger(choice)
    if type(houseId) ~= 'string' or not choice then return false end
    if not Security.Cooldown('te_housing:upkeep:pay', 2500, src) then return false end

    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    local pack = pricedPack(choice)
    if not house or not catalog or not catalog.power or not pack then return false end

    if not mayTend(src, houseId) then
        return refuse({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    if not pack.price then
        return refuse({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end
    pack.price = math.floor(pack.price)
    if not Money.Agreed(src, pack.price, seen) then return false end

    local state = house.upkeep
    local now = os.time()

    if math.max(state.power, now) + pack.days * DAY > now + cfg.power.maxDays * DAY then
        return refuse({ target = src, description = Lang.upkeep.power_full:format(cfg.power.maxDays), type = 'info' })
    end

    local reason = Lang.booking.power:format(houseId, pack.days)
    local missing = pack.price - Money.Balance(src)

    if missing > 0 then
        return refuse({ target = src, description = Lang.upkeep.money_missing:format(cash(missing)), type = 'error' })
    end

    if not Money.Remove(src, pack.price, reason) then
        return refuse({ target = src, description = Lang.upkeep.pay_failed, type = 'error' })
    end

    if Houses[houseId] ~= house then
        refund(src, pack.price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    -- Added on top of what is left; if the power was already off, it counts from now.
    local before = state.power
    state.power = math.max(state.power, os.time()) + pack.days * DAY

    if write(houseId, state) <= 0 then
        state.power = before
        refund(src, pack.price, Lang.booking.refund:format(reason), houseId)
        return refuse({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    push(houseId)

    local ends = Housing.DateTimeFormat(state.power)

    TriggerClientEvent('te_housing:upkeep:charged', src, pack.days, state.power)
    Housing.Log(houseId, 'upkeep_power', src)
    Housing.PaymentSlip(src, 'success', houseId, pack.price, Lang.payment.power)
    Audit.Log('PowerCharged', src, houseId, 'Package', pack.days .. ' days', 'Price', cash(pack.price),
        'Credit until', ends)

    return true
end)

-- Only the owner sets up the standing order: it is charged to them, and a
-- key holder should not bind them to a recurring payment.
TE.callback.register('upkeep:standing', function(src, houseId, on)
    if type(houseId) ~= 'string' or type(on) ~= 'boolean' then return false end
    if not Security.Cooldown('te_housing:upkeep', 1500, src) then return false end

    local house = Houses[houseId]
    local catalog = AllHouses[houseId]
    if not house or not catalog or not catalog.power then return false end

    if house.owner ~= FW.GetIdentifier(src) then
        return refuse({ target = src, description = Lang.upkeep.standing_owner, type = 'error' })
    end

    local state = house.upkeep
    if state.auto == on then return true end

    state.auto = on
    state.retryAt = nil

    if write(houseId, state) <= 0 then
        state.auto = not on
        return refuse({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    push(houseId)

    Notify({
        target = src,
        description = on and Lang.upkeep.standing_on or Lang.upkeep.standing_off,
        type = on and 'success' or 'info',
    })
    Housing.Log(houseId, on and 'upkeep_auto_on' or 'upkeep_auto_off', src)
    Audit.Log('PowerStanding', src, houseId, 'Standing order', on and 'set up' or 'ended')

    return true
end)

--- A due charge of the standing order. If the money is not enough, the order stays
--- and tries again later - otherwise every interval would notify the owner.
local function standingCharge(houseId)
    local house = Houses[houseId]
    if not house then return end

    local state = house.upkeep
    local s = cfg.power.standing
    local pack = pricedPack(s.package) or pricedPack(#cfg.power.packages)
    local owner = house.owner
    local reason = Lang.booking.power_standing:format(houseId, pack.days)

    if not pack.price then
        state.retryAt = os.time() + s.retryHours * HOUR
        return Log.Warn(RES, 'standing order of house %s skipped, no price for %s', houseId, Economy.PowerKey(pack.days))
    end
    pack.price = math.floor(pack.price)

    -- The identifier, never a server id: the owner is often not online here,
    -- and the money module finds them itself if they are.
    local paid = Money.Balance(owner) >= pack.price and Money.Remove(owner, pack.price, reason)

    -- Both waited; the house may belong to someone else by now.
    if Houses[houseId] ~= house or not state.auto then
        if paid then refund(owner, pack.price, Lang.booking.refund:format(reason), houseId) end
        return
    end

    local online = FW.GetSource(owner)

    if not paid then
        state.retryAt = os.time() + s.retryHours * HOUR

        if online then
            Notify({
                target = online,
                description = Lang.upkeep.standing_failed:format(houseId, cash(pack.price), s.retryHours),
                type = 'error',
            })
        end

        return Audit.Log('PowerStandingFailed', online or owner, houseId, 'Amount', cash(pack.price),
            'Next attempt', Audit.When(state.retryAt))
    end

    local before = state.power
    state.power = math.max(state.power, os.time()) + pack.days * DAY

    if write(houseId, state) <= 0 then
        state.power = before
        refund(owner, pack.price, Lang.booking.refund:format(reason), houseId)
        return Log.Error(RES, 'could not book the standing order of house %s, refunded the owner', houseId)
    end

    push(houseId)

    if online then
        Notify({
            target = online,
            description = Lang.upkeep.standing_paid:format(houseId, cash(pack.price), pack.days),
            type = 'info',
        })
    end

    Housing.Log(houseId, 'upkeep_auto', nil)
    -- Only if the owner is around right now: the list lives in their UI.
    if online then Housing.PaymentSlip(online, 'success', houseId, pack.price, Lang.payment.power_auto) end
    Audit.Log('PowerStandingPaid', online or owner, houseId, 'Amount', cash(pack.price),
        'Credit until', Audit.When(state.power))
end

CreateThread(function()
    while not HousingReady do Wait(500) end

    local s = cfg.power.standing

    while true do
        Wait(s.every * 1000)

        retryRefunds()

        -- Collect first, then book: the booking waits for the bank, and a house that is
        -- assigned meanwhile breaks a pairs() over Houses.
        local now = os.time()
        local due = {}

        for houseId, house in pairs(Houses) do
            local state = house.upkeep
            local catalog = AllHouses[houseId]

            if state.auto and catalog and catalog.power
                and state.power - now < s.underHours * HOUR
                and (state.retryAt or 0) <= now then
                due[#due + 1] = houseId
            end
        end

        for _, houseId in ipairs(due) do
            -- An error in one booking must not end the loop that all other
            -- standing orders depend on.
            local ok, err = pcall(standingCharge, houseId)
            if not ok then
                Log.Error(RES, 'the standing order of house %s failed: %s', houseId, tostring(err))
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    fixing[source] = nil
end)
