Restock = {}

-- Restock storage.
--
-- A tool for testing: it puts the same amount of EVERY part from
-- Config.Parts into EVERY storage allowed to carry it ('kind' on the
-- part). Wax and sealant get their tiers separately, otherwise the storage
-- would hold the same item three times without difference.
--
-- Deliberately through ox_inventory and not the database: a stash that is open
-- lives in the resource's memory - a row written directly to the table would
-- be gone the next time it closes.
--
-- The command only exists with 'Config.Debug'. In live operation the workshop
-- buys its parts (server/storage/supply.lua).

local DEFAULT_COUNT = 400

--- Every row that belongs in the storage: part, count, and for tiered parts the
--- tier as metadata.
local function entries()
    local list = {}

    for item, part in pairs(Config.Parts) do
        if type(part.tiers) == 'table' and part.tiers[1] then
            for _, tier in ipairs(part.tiers) do
                list[#list + 1] = {
                    item = item,
                    tier = tier.tier,
                    label = ('%s (%s)'):format(part.label or item, tier.label or tier.tier),
                    part = part,
                }
            end
        else
            list[#list + 1] = { item = item, label = part.label or item, part = part }
        end
    end

    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

--- @return number filled, number failed
function Restock.fill(count, onlyWorkshop)
    count = math.max(1, math.floor(tonumber(count) or DEFAULT_COUNT))

    local rows = entries()
    local filled, failed = 0, 0

    for workshopId in pairs(Config.Workshops) do
        if not onlyWorkshop or onlyWorkshop == workshopId then
            for _, row in ipairs(rows) do
                -- A part ox_inventory does not know is no reason to abort - the others
                -- should still go in.
                --
                -- Parts with kind = 'illegal' (nitrous bottle) only where illegal work is
                -- done. Not a failure, just skipped.
                if not Stash.carries(workshopId, row.part) then
                    Log.debug('Restock: %s does not belong in the storage of %s', row.label, workshopId)
                elseif not Inventory.itemExists(row.item) then
                    Log.warn('Restock: item %s does not exist in ox_inventory', row.item)
                    failed = failed + 1
                elseif Inventory.stock(workshopId, row.item, count,
                    row.tier and { tier = row.tier } or nil)
                then
                    filled = filled + 1
                else
                    Log.debug('Restock: %s x%d did not fit into the storage of %s',
                        row.label, count, workshopId)
                    failed = failed + 1
                end
            end
        end
    end

    Log.debug('Storage restocked: %d items of %d each, %d failed',
        filled, count, failed)

    return filled, failed
end

if Config.Debug then
    -- restricted: console and ACE command.mechanic_stock (fills the storage of every workshop)
    Command('mechanic_stock', { restricted = true }, function(source, args)
        local count = tonumber(args[1]) or DEFAULT_COUNT
        local workshop = args[2]

        if workshop and not Config.Workshops[workshop] then
            print(('[te_mechanic] Workshop %s does not exist'):format(workshop))
            return
        end

        local filled, failed = Restock.fill(count, workshop)

        print(('[te_mechanic] Stocked %d entries of %d each%s, %d failed')
            :format(filled, math.floor(count),
                workshop and (' at ' .. workshop) or ' in all storages', failed))
    end)
end
