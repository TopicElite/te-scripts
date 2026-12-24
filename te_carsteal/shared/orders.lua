-- Lookups in the config, the same on both sides.

Orders = {}

--- Index and entry of the reputation tier for a reputation.
function Orders.Tier(reputation)
    local tiers = Config.Reputation.tiers
    local index = 1

    for i, tier in ipairs(tiers) do
        if reputation >= tier.from then index = i end
    end

    return index, tiers[index]
end

--- Reputation from which the next tier counts, or nil on the highest.
function Orders.NextTier(reputation)
    local index = Orders.Tier(reputation)
    local nextTier = Config.Reputation.tiers[index + 1]

    return nextTier and nextTier.from or nil
end

function Orders.Vehicle(model)
    for _, v in ipairs(Config.Vehicles) do
        if v.model == model then return v end
    end
end

function Orders.Paint(id)
    for _, p in ipairs(Config.Paints) do
        if p.id == id then return p end
    end
end

function Orders.IsPoliceJob(job)
    for _, name in ipairs(Config.Police.jobs) do
        if name == job then return true end
    end

    return false
end

--- Plate with the last characters hidden: 41KXR293 -> 41KX****
function Orders.MaskPlate(plate)
    return plate:sub(1, 4) .. ('·'):rep(#plate - 4)
end
