-- Money flow statistics from te_bridge's area "banking": every booking (event te_bridge:transaction) is summed
-- up in memory and written once a minute into te_economy_flow_hourly (per hour, resource, reason, account,
-- direction, staff) and te_economy_char_daily (per day, character, account). Without a source of bookings in
-- te_bridge (setting integrations.banking) the tables stay empty. Times are server local time.

if not Config.flowEnabled then return end

local FLUSH_MS = 60000

local hourly, daily = {}, {}

AddEventHandler('te_bridge:transaction', function(entry)
    if type(entry) ~= 'table' or not tonumber(entry.amount) then return end
    local at = tonumber(entry.at) or os.time()
    local amount = math.floor(tonumber(entry.amount))
    local staff = entry.staff and 1 or 0

    local hour = os.date('%Y-%m-%d %H:00:00', at)
    local hk = table.concat({ hour, entry.resource, entry.reason, entry.account, entry.direction, staff }, '\0')
    local h = hourly[hk]
    if not h then
        h = { hour, entry.resource, entry.reason, entry.account, entry.direction, staff, 0, 0 }
        hourly[hk] = h
    end
    h[7] = h[7] + amount
    h[8] = h[8] + 1

    if type(entry.character) == 'string' and entry.character ~= '' then
        local day = os.date('%Y-%m-%d', at)
        local dk = table.concat({ day, entry.character, entry.account }, '\0')
        local d = daily[dk]
        if not d then
            d = { day = day, identifier = entry.character:sub(1, 64), account = entry.account, inSum = 0, outSum = 0, count = 0 }
            daily[dk] = d
        end
        if entry.direction == 'in' then d.inSum = d.inSum + amount else d.outSum = d.outSum + amount end
        d.count = d.count + 1
        d.job = type(entry.job) == 'string' and entry.job:sub(1, 64) or d.job
        d.staff = math.max(d.staff or 0, staff)
    end
end)

local function flush()
    local h, d = hourly, daily
    hourly, daily = {}, {}

    for _, row in pairs(h) do
        MySQL.insert.await([[
            INSERT INTO te_economy_flow_hourly (hour, resource, reason, account, direction, is_staff, amount_sum, tx_count)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE amount_sum = amount_sum + VALUES(amount_sum), tx_count = tx_count + VALUES(tx_count)
        ]], row)
    end
    for _, row in pairs(d) do
        MySQL.insert.await([[
            INSERT INTO te_economy_char_daily (day, identifier, account, in_sum, out_sum, tx_count, job, is_staff)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE in_sum = in_sum + VALUES(in_sum), out_sum = out_sum + VALUES(out_sum),
                tx_count = tx_count + VALUES(tx_count), job = COALESCE(VALUES(job), job),
                is_staff = GREATEST(is_staff, VALUES(is_staff))
        ]], { row.day, row.identifier, row.account, row.inSum, row.outSum, row.count, row.job, row.staff or 0 })
    end
end

CreateThread(function()
    TeEconomy.AwaitSchema()
    while true do
        Wait(FLUSH_MS)
        local ok, err = pcall(flush)
        if not ok then print(('^1[te_economy] writing the money flow failed: %s^0'):format(tostring(err))) end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then pcall(flush) end
end)
