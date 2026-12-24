-- Deletes money flow rows (server/flow.lua) older than Config.flowKeepDays.
local KEEP_DAYS = Config.flowKeepDays or 30

local function Cleanup()
    local tables = MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.tables
        WHERE table_schema = DATABASE() AND table_name IN ('te_economy_flow_hourly', 'te_economy_char_daily')
    ]])
    if tables ~= 2 then
        print('^3[te_economy] te_economy_flow_hourly/te_economy_char_daily are missing, see sql/te_economy.sql^0')
        return
    end
    local flow = MySQL.update.await('DELETE FROM te_economy_flow_hourly WHERE hour < ?', {
        os.date('%Y-%m-%d %H:00:00', os.time() - KEEP_DAYS * 86400)
    })
    local char = MySQL.update.await('DELETE FROM te_economy_char_daily WHERE day < ?', {
        os.date('%Y-%m-%d', os.time() - KEEP_DAYS * 86400)
    })
    if (flow or 0) > 0 or (char or 0) > 0 then
        print(('[te_economy] cleaned up: %d hourly rows, %d daily rows'):format(flow or 0, char or 0))
    end
end

CreateThread(function()
    if KEEP_DAYS <= 0 then return end
    Wait(60000)
    while true do
        Cleanup()
        Wait(24 * 3600 * 1000)
    end
end)
