-- te_mechanic's database times (server/core/db.lua): a stamp written with Db.stamp and read back with Db.toEpoch
-- is the same Unix time, whatever zone the database runs in, as text or as oxmysql's millisecond number.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_time_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local dbOffset
MySQL = { scalar = { await = function() return dbOffset end } } -- luacheck: ignore 111
json, VehicleDb = {}, {} -- luacheck: ignore 111

local now = 1798000000

for _, offset in ipairs({ 0, 3600, -18000 }) do
    dbOffset = offset
    dofile("te_mechanic/server/core/db.lua")

    local stamp = Db.stamp(now)
    check(stamp == os.date("!%Y-%m-%d %H:%M:%S", now + offset), "stamp is the database clock, offset " .. offset)
    check(Db.toEpoch(stamp) == now, "text reads back, offset " .. offset)

    local y, m, d, hh, mm, ss = stamp:match("(%d+)-(%d+)-(%d+) (%d+):(%d+):(%d+)")
    local asOxmysql = os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d),
        hour = tonumber(hh), min = tonumber(mm), sec = tonumber(ss) }) * 1000
    check(Db.toEpoch(asOxmysql) == now, "oxmysql number reads back, offset " .. offset)
    check(Db.toEpoch(os.date("!%Y-%m-%dT%H:%M:%S.000Z", now)) == now, "ISO text with Z is UTC, offset " .. offset)
end
check(Db.toEpoch("nonsense") == nil and Db.toEpoch(nil) == nil, "unreadable values give nil")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
