-- Fence in the woods: buys everything from everybody and pays in dirty money. For goods of
-- protected species he pays Config.Fence.poachingMarkup more.
-- Counterpart of the game dealer, who only buys with a hunting license and only released species.

local FENCE_RANGE = 5.0

local function atFence(src)
    return Security.DistanceCheck(src, Config.Fence.ped.coords.xyz, FENCE_RANGE)
end

--- Price per piece: base price, with a markup for goods of protected species (poaching).
local function price(item)
    local base = Config.Fence.buys[item]
    if not base then return nil end

    if IsPoachedGoods(item) then return math.floor(base * (Config.Fence.poachingMarkup or 1.5)) end
    return base
end

local function sellable(src)
    local list = {}

    for item in pairs(Config.Fence.buys) do
        local count = Inv.Count(src, item)
        if count > 0 then
            list[#list + 1] = {
                item = item, label = Inv.Label(item), price = price(item), count = count,
                poached = IsPoachedGoods(item),
            }
        end
    end

    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

local function fenceItems()
    local list = {}
    for item in pairs(Config.Fence.buys) do list[#list + 1] = item end
    return list
end

local function fenceData(src)
    local account = Config.Fence.account

    return {
        ok        = true,
        fence     = true,
        canSell   = true,
        sellable  = sellable(src),
        payments  = { { account = account, balance = FW.GetMoney(src, account) } },
        images    = Inv.Images(fenceItems()),
    }
end

TE.callback.register('te_wildlife:fence:open', function(src)
    if not atFence(src) then return { ok = false, reason = 'shop_too_far' } end
    -- Jobs of Config.Ranger.jobs, whatever grade and whether on duty, do no business with the fence.
    if FW.IsRanger(src) then return { ok = false, reason = 'fence_ranger' } end
    return fenceData(src)
end)

--- items = { [item] = amount }
TE.callback.register('te_wildlife:fence:sell', function(src, wanted)
    if not atFence(src) then return { ok = false, reason = 'shop_too_far' } end
    if FW.IsRanger(src) then return { ok = false, reason = 'fence_ranger' } end
    if not Security.Cooldown('fence:sell', 1500, src) then return { ok = false, reason = 'busy' } end
    if type(wanted) ~= 'table' then return { ok = false, reason = 'failed' } end

    -- Check everything first, then take, like at the game dealer.
    local order = {}
    for item, amount in pairs(wanted) do
        local each = price(item)
        amount = math.floor(tonumber(amount) or 0)

        if each and amount > 0 then
            if Inv.Count(src, item) < amount then return { ok = false, reason = 'shop_changed' } end
            order[#order + 1] = { item = item, amount = amount, price = each }
        end
    end

    local total, lines = 0, {}
    for _, o in ipairs(order) do
        if Inv.Remove(src, o.item, o.amount) then
            o.removed = true
            total = total + o.price * o.amount
            lines[#lines + 1] = ('%dx %s'):format(o.amount, Inv.Label(o.item))
        end
    end

    if total <= 0 then return { ok = false, reason = 'shop_nothing' } end

    -- A framework without dirty money (QBCore, Qbox) books nothing on that account: then the goods go back.
    if not FW.AddMoney(src, Config.Fence.account, total, TE.locale('booking_game')) then
        for _, o in ipairs(order) do if o.removed then Inv.Add(src, o.item, o.amount) end end
        Log.Warn('te_wildlife:fence', 'nothing could be paid into the account %s, set Fence.account to one of your framework', Config.Fence.account)
        return { ok = false, reason = 'fence_no_account' }
    end

    Log.Event('FenceSold', 'info', src, { items = table.concat(lines, ', '), total = total })

    local data = fenceData(src)
    data.message = TE.locale('shop_sold', TE.money(total))
    return data
end)

CreateThread(function()
    Wait(2000)

    local missing = {}
    for item in pairs(Config.Fence.buys) do
        if not Inv.Exists(item) then missing[#missing + 1] = item end
    end

    if #missing > 0 then
        table.sort(missing)
        Log.Warn('te_wildlife:fence', 'items missing in the inventory: %s', table.concat(missing, ', '))
    end
end)
