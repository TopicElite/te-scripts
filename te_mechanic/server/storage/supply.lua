Supply = {}

-- Orders are placed per storage entry, not per item: wax and sealant come in
-- tiers that sit side by side in the same slot. The key carries the tier
-- (Const.PartKey), the price then comes from the tier.
local function resolve(key)
    local item, tier = Const.SplitPartKey(key)
    local part = Config.Parts[item]
    if not part then return nil end

    if not tier then
        return part, item, nil, part.label, part.buyPrice
    end

    local entry = Const.TierOf(item, tier)
    if not entry then return nil end

    return part, item, tier, entry.label, entry.buyPrice or part.buyPrice
end

local function unitPrice(base, count)
    if count >= Config.Supply.bulkFrom then
        return math.floor(base * (1 - Config.Supply.bulkDiscountPercent / 100))
    end
    return base
end

function Supply.quote(items)
    local total, lines = 0, {}
    local longestDelivery = 0

    for key, count in pairs(items) do
        local part, item, tier, label, base = resolve(key)
        if not part or count <= 0 then return nil end

        local price = unitPrice(base, count)

        total = total + price * count
        longestDelivery = math.max(longestDelivery, part.deliveryMin)
        lines[#lines + 1] = {
            item = key, name = item, tier = tier,
            label = label, count = count, price = price,
        }
    end

    if #lines == 0 then return nil end
    return total, lines, longestDelivery
end

function Supply.place(source, workshopId, items)
    local total, lines, deliveryMin = Supply.quote(items)
    if not total then return nil, 'general.internal_error' end

    if Banking.workshopBalance(workshopId) < total then
        return nil, 'billing.nothing_to_bill'
    end
    if not Banking.takeFromWorkshop(workshopId, total, Banking.reason('supply', Billing.workshopLabel(workshopId))) then
        return nil, 'billing.invoice_failed'
    end

    local xPlayer = TE.getPlayer(source)
    local readyAt = Db.stamp(os.time() + deliveryMin * 60)

    local id = MySQL.insert.await([[
        INSERT INTO te_mechanic_supply (workshop, items, cost, ordered_by, ready_at)
        VALUES (?, ?, ?, ?, ?)
    ]], { workshopId, json.encode(items), total, xPlayer and xPlayer.identifier or nil, readyAt })

    if not id then
        Banking.addToWorkshop(workshopId, total, Banking.reason('supply_refund', Billing.workshopLabel(workshopId)))
        return nil, 'general.internal_error'
    end

    return { id = id, cost = total, lines = lines, deliveryMin = deliveryMin }
end

function Supply.pending(workshopId)
    local rows = MySQL.query.await([[
        SELECT id, items, cost, ordered_at, ready_at,
               ready_at <= NOW() AS ready
        FROM te_mechanic_supply
        WHERE workshop = ? AND picked_up = 0
        ORDER BY ready_at ASC
    ]], { workshopId }) or {}

    for _, row in ipairs(rows) do
        local ok, decoded = pcall(json.decode, row.items)
        row.items = ok and decoded or {}

        -- Send it resolved: the order holds the storage entry
        -- ('car_wax#wax_3d'), the slip should show the name.
        row.lines = {}

        for key, count in pairs(row.items) do
            local _, _, _, label = resolve(key)
            row.lines[#row.lines + 1] = { item = key, label = label or key, count = count }
        end

        table.sort(row.lines, function(a, b) return a.label < b.label end)
    end

    return rows
end

function Supply.collect(source, workshopId, supplyId)
    local row = MySQL.single.await([[
        SELECT * FROM te_mechanic_supply
        WHERE id = ? AND workshop = ? AND picked_up = 0 AND ready_at <= NOW()
    ]], { supplyId, workshopId })

    if not row then return nil, 'storage.order_pending' end

    local ok, items = pcall(json.decode, row.items)
    if not ok then return nil, 'general.internal_error' end

    -- Booked into the stash before the order is marked collected. If the
    -- inventory call fails the order stays open and can be collected again.
    for key, count in pairs(items) do
        local part, item, tier, label = resolve(key)

        if part then
            local delivered = true

            if tier then
                -- One by one: ox_inventory only creates a stack with metadata if every
                -- piece brings it.
                for _ = 1, count do
                    delivered = Inventory.returnTieredPart(workshopId, part.area, item,
                        { tier = tier, label = label }, tier) and delivered
                end
            else
                delivered = Inventory.returnPart(workshopId, part.area, item, count)
            end

            if not delivered then return nil, 'general.internal_error' end
        end
    end

    MySQL.update('UPDATE te_mechanic_supply SET picked_up = 1 WHERE id = ?', { supplyId })
    return items
end
