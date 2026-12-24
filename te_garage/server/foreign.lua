-- Other garage and key scripts on the same vehicles (TE.warnForeign: one console line each, nothing is stopped). Only
-- scripts whose source is public and shows the collision; README "Other garage and key scripts" says the same.

local KEYS = "It locks vehicles it gave no key for and switches their engine off, also those of te_garage and job "
    .. "vehicles of other scripts, and players get two lock keys."
local KEYS_ADVICE = "Remove it from server.cfg, te_garage brings keys, lock picking and hot-wiring itself."
local GARAGE = "Both write where a vehicle is parked into the same column, so a vehicle can be taken out twice or is "
    .. "missing in one of them."
local GARAGE_ADVICE = "Remove it from server.cfg."

if TE.warnForeign then
    TE.warnForeign({
        { resource = "qb-vehiclekeys", effect = KEYS, advice = KEYS_ADVICE },
        { resource = "qbx_vehiclekeys", effect = KEYS, advice = KEYS_ADVICE },
        { resource = "esx_vehiclelock", effect = "Its lock key opens and locks owned vehicles past te_garage, so doors and "
            .. "te_garage's lock state differ.", advice = KEYS_ADVICE },
        { resource = "qb-garages", effect = GARAGE, advice = GARAGE_ADVICE },
        { resource = "qbx_garages", effect = GARAGE, advice = GARAGE_ADVICE },
        { resource = "esx_garage", effect = GARAGE .. " Its database migration also turns vehicles te_garage impounded "
            .. "(stored = 2) into parked ones.", advice = GARAGE_ADVICE },
    })
end
