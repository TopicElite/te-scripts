-- Vehicle catalogue from te_coinshop_categories/te_coinshop_items (edited in the panel), reloaded when a
-- fingerprint of both tables changes.

Catalog = { categories = {}, items = {}, byId = {}, version = 0 }

local NEW_DAYS = math.max(0, math.floor(tonumber(Config.newDays) or 7))

local function finalPrice(price, discount)
    if discount <= 0 then return price end
    return math.max(0, math.floor(price * (100 - discount) / 100 + 0.5))
end

function Catalog.Load()
    local cats = MySQL.query.await([[
        SELECT `id`, `label` FROM `te_coinshop_categories`
        WHERE `enabled` = 1 AND (`publish_at` IS NULL OR `publish_at` <= NOW())
        ORDER BY `sort`, `id`
    ]]) or {}
    local rows = MySQL.query.await(([[
        SELECT i.`id`, i.`category_id`, i.`model`, i.`label`, i.`vtype`, i.`price`, i.`stock`, i.`image`, i.`storage`, i.`testdrive`,
            CASE WHEN i.`discount` > 0 AND (i.`discount_until` IS NULL OR i.`discount_until` > NOW()) THEN LEAST(i.`discount`, 100) ELSE 0 END AS `discount`,
            CASE WHEN i.`discount` > 0 AND i.`discount_until` > NOW() THEN UNIX_TIMESTAMP(i.`discount_until`) ELSE NULL END AS `discount_until`,
            CASE WHEN i.`publish_at` IS NOT NULL AND i.`publish_at` > NOW() - INTERVAL %d DAY THEN 1 ELSE 0 END AS `is_new`
        FROM `te_coinshop_items` i
        WHERE i.`enabled` = 1 AND (i.`publish_at` IS NULL OR i.`publish_at` <= NOW())
        ORDER BY i.`sort`, i.`id`
    ]]):format(NEW_DAYS)) or {}

    local known = {}
    local categories = {}
    for _, c in ipairs(cats) do
        known[c.id] = true
        categories[#categories + 1] = { id = c.id, label = c.label }
    end

    local items, byId = {}, {}
    for _, r in ipairs(rows) do
        if known[r.category_id] then
            local discount = tonumber(r.discount) or 0
            local item = {
                id = r.id,
                category = r.category_id,
                model = r.model,
                label = r.label,
                vtype = r.vtype,
                price = r.price,
                discount = discount,
                discountUntil = r.discount_until,
                final = finalPrice(r.price, discount),
                stock = r.stock,
                image = r.image,
                storage = r.storage,
                testdrive = r.testdrive == 1 or r.testdrive == true,
                isNew = r.is_new == 1,
            }
            items[#items + 1] = item
            byId[item.id] = item
        end
    end

    Catalog.categories = categories
    Catalog.items = items
    Catalog.byId = byId
    Catalog.version = Catalog.version + 1
end

function Catalog.Fresh(id)
    local r = MySQL.single.await([[
        SELECT i.`id`, i.`model`, i.`label`, i.`vtype`, i.`price`, i.`stock`,
            CASE WHEN i.`discount` > 0 AND (i.`discount_until` IS NULL OR i.`discount_until` > NOW()) THEN LEAST(i.`discount`, 100) ELSE 0 END AS `discount`
        FROM `te_coinshop_items` i
        JOIN `te_coinshop_categories` c ON c.`id` = i.`category_id`
        WHERE i.`id` = ? AND i.`enabled` = 1 AND (i.`publish_at` IS NULL OR i.`publish_at` <= NOW())
            AND c.`enabled` = 1 AND (c.`publish_at` IS NULL OR c.`publish_at` <= NOW())
    ]], { id })
    if not r then return nil end
    r.discount = tonumber(r.discount) or 0
    r.final = finalPrice(r.price, r.discount)
    return r
end

function Catalog.Payload()
    return { categories = Catalog.categories, items = Catalog.items, version = Catalog.version }
end

local fingerprint

local function currentFingerprint()
    local r = MySQL.single.await([[
        SELECT
            (SELECT CONCAT(COUNT(*), '/', COALESCE(MAX(`updated_at`), '')) FROM `te_coinshop_items`
                WHERE `enabled` = 1 AND (`publish_at` IS NULL OR `publish_at` <= NOW())
                    AND (`discount_until` IS NULL OR `discount_until` > NOW())) AS i,
            (SELECT CONCAT(COUNT(*), '/', COALESCE(MAX(`updated_at`), '')) FROM `te_coinshop_items`) AS a,
            (SELECT CONCAT(COUNT(*), '/', COALESCE(MAX(`updated_at`), '')) FROM `te_coinshop_categories`
                WHERE `enabled` = 1 AND (`publish_at` IS NULL OR `publish_at` <= NOW())) AS c,
            (SELECT COALESCE(MAX(`updated_at`), '') FROM `te_coinshop_categories`) AS d
    ]])
    return r and (tostring(r.i) .. '|' .. tostring(r.a) .. '|' .. tostring(r.c) .. '|' .. tostring(r.d)) or ''
end

function Catalog.Refresh(force)
    local fp = currentFingerprint()
    if not force and fp == fingerprint then return false end
    fingerprint = fp
    Catalog.Load()
    TriggerClientEvent('te_coinshop:stale', -1)
    return true
end

AddEventHandler('te_coinshop:ready', function()
    fingerprint = currentFingerprint()
    Catalog.Load()
    CreateThread(function()
        while true do
            Wait(Config.catalogRefresh * 1000)
            Catalog.Refresh(false)
        end
    end)
end)
