-- Other workshop scripts next to te_mechanic (TE.warnForeign: one console line each, nothing is stopped). They do not
-- break the start, unlike the ones in conflicts() (server/core/bootstrap.lua), which write te_mechanic's own tables.

local PROPS = "It saves tuning and repairs into the same column of the vehicle table, the last one to write wins, and it "
    .. "repairs without te_mechanic's wear, orders and prices."
local ADVICE = "Remove it from server.cfg, or make sure both are never used on the same vehicles."

if TE.warnForeign then
    TE.warnForeign({
        { resource = "qb-mechanicjob", effect = PROPS, advice = ADVICE },
        { resource = "qbx_mechanicjob", effect = PROPS, advice = ADVICE },
        { resource = "esx_mechanicjob", effect = "Its workshop and its usable item fixkit repair vehicles without "
            .. "te_mechanic's wear, orders and prices.", advice = ADVICE },
    })
end
