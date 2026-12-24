-- Real estate office: broker properties, close contracts, manage tenants.
--
-- A contract runs in two steps. The agent prepares it (prepare) and
-- sends it to the customer (offer); only the customer's signature (respond) charges and
-- creates the house. So nothing is ever paid without the customer having agreed.

local RES = GetCurrentResourceName()
local INT_MAX = 2147483647

-- houseId -> open transaction of an agent
local queue = {}

-- A sent contract can be signed this long; the price of a forgotten one should not stand for ever.
local OFFER_SECONDS = 600
local offers = 0

function Housing.IsAgent(src)
    local job = FW.GetJob(src)
    if not job or job.name ~= Config.Agents.job then return false end

    return (job.grade or 0) >= Config.Agents.minGrade
end

local function denyNonAgent(src)
    if Housing.IsAgent(src) then return false end

    Notify({ target = src, description = Lang.common.not_agent, type = 'error' })
    return true
end

--- Is the player at a counter? The menu only opens there, but an event can come from anywhere.
local function atAgency(src)
    for _, point in ipairs(Config.Agents.points) do
        if Security.DistanceCheck(src, vec3(point.x, point.y, point.z), Config.Marker.drawDistance) then
            return true
        end
    end

    return false
end

local function denyAway(src)
    if atAgency(src) then return false end

    Notify({ target = src, description = Lang.agent.not_at_agency, type = 'error' })
    return true
end

--- An amount of the contract as a whole number inside the operator's limits (Config.Agents.limits), or nil after
--- telling the agent.
local function amountWithin(src, value, kind)
    local limit = (Config.Agents.limits or {})[kind] or {}
    local low, high = math.max(1, tonumber(limit.min) or 1), math.min(INT_MAX, tonumber(limit.max) or INT_MAX)
    value = tonumber(value)

    if value and value >= low and value <= high then return math.floor(value) end

    Notify({ target = src, description = Lang.agent['limit_' .. kind]:format(Audit.Money(low), Audit.Money(high)), type = 'error' })
    return nil
end

--- The name of a shell as the operator calls it; nil for the interiors of the game, the page names those.
local function shellLabel(id)
    local shell = id and Config.Shells.find(id)
    return shell and shell.name or nil
end

TE.callback.register('agent:list', function(src)
    if not Housing.IsAgent(src) then
        return { success = false, msg = Lang.common.not_agent }
    end

    local now = os.time()
    local available, sold = {}, {}

    for houseId, data in pairs(AllHouses) do
        if not Houses[houseId] then
            available[#available + 1] = {
                id         = houseId,
                label      = Lang.agent.house_label:format(houseId),
                interiorId = data.interior_id or 'default',
                interiorLabel = shellLabel(data.interior_id),
                coords     = data.enter,
                risk       = Housing.NormalizeRisk(data.risk),
                image      = data.image,
                isShell    = data.shell_spawn ~= nil,
            }
        end
    end

    for houseId, house in pairs(Houses) do
        local catalog = AllHouses[houseId]
        local rented = house.type == 'rented'
        local cfg = Housing.WarehouseConfig(house.interiorId, houseId)

        sold[#sold + 1] = {
            id            = houseId,
            name          = house.ownerName or Lang.common.unknown,
            sellerName    = house.sellerName or Lang.common.unknown,
            label         = Lang.agent.house_label:format(houseId),
            interiorId    = (catalog and catalog.interior_id) or house.interiorId or 'default',
            interiorLabel = shellLabel((catalog and catalog.interior_id) or house.interiorId),
            coords        = catalog and catalog.enter,
            type          = house.type,
            date          = Housing.OwnerDate(house.keys),
            rent_date     = Housing.DateFormat(house.rent_date),
            nextDue       = rented and Housing.DateFormat(house.rent_date) or nil,
            isOverdue     = rented and house.rent_date ~= nil and house.rent_date <= now or false,
            rentEnd       = rented and Housing.DateFormat(house.rent_end) or nil,
            remainingDays = rented and house.rent_end and math.max(0, math.ceil((house.rent_end - now) / 86400)) or 0,
            alarm         = house.alarm,
            alarmMax      = Housing.AlarmMax(),
            slots         = house.slots,
            warehouseType = Housing.WarehouseType(house.interiorId, houseId),
            maxSlots      = cfg and cfg.slotsMax or house.slots,
            risk          = Housing.NormalizeRisk(catalog and catalog.risk),
            isShell       = (catalog and catalog.shell_spawn ~= nil) or false,
        }
    end

    return { success = true, availableList = available, soldList = sold }
end)

RegisterNetEvent('te_housing:agent:prepare', function(targetId, house, contractType)
    local src = source
    if denyNonAgent(src) or denyAway(src) then return end

    targetId = tonumber(targetId)
    if not targetId or not FW.GetIdentifier(targetId) then
        return Notify({ target = src, description = Lang.common.player_offline, type = 'error' })
    end

    if type(house) ~= 'table' or not house.id then
        return Notify({ target = src, description = Lang.creator.invalid_data, type = 'error' })
    end

    if contractType ~= 'rented' and contractType ~= 'bought' then
        return Notify({ target = src, description = Lang.agent.invalid_type, type = 'error' })
    end

    local houseId = tostring(house.id)
    if not Housing.Exists(houseId) then
        return Notify({ target = src, description = Lang.agent.house_free, type = 'error' })
    end

    if Houses[houseId] then
        return Notify({ target = src, description = Lang.agent.house_sold, type = 'error' })
    end

    local date = Housing.Today()

    queue[houseId] = {
        buyer = FW.GetIdentifier(targetId),
        type  = contractType,
        date  = date,
    }

    TriggerClientEvent('te_housing:contract:show', src, {
        contractType = 'agent',
        buyer        = FW.GetName(targetId),
        seller       = FW.GetName(src),
        houseId      = houseId,
        date         = date,
    })

    Audit.Log('ContractOffered', src, houseId,
        'Customer', FW.GetName(targetId),
        'Customer identifier', Audit.Code(FW.GetIdentifier(targetId)),
        'Contract type', contractType == 'rented' and 'Rent' or 'Purchase')
end)

RegisterNetEvent('te_housing:agent:offer', function(contract)
    local src = source
    if denyNonAgent(src) or denyAway(src) then return end

    if type(contract) ~= 'table' then return end

    local houseId = contract.houseid and tostring(contract.houseid)
    if not houseId or not Housing.Exists(houseId) then
        return Notify({ target = src, description = Lang.agent.house_free, type = 'error' })
    end

    local pending = queue[houseId]
    if not pending then
        return Notify({ target = src, description = Lang.agent.no_pending, type = 'error' })
    end

    -- For a purchase kaution is the whole price. A rent has no meaning there, so what the client sends for it is
    -- ignored instead of being charged on top.
    local rented = pending.type == 'rented'
    local kaution = amountWithin(src, contract.kaution, rented and 'deposit' or 'price')
    if not kaution then return end

    local rentPrice, duration = 0, 0

    if rented then
        rentPrice = amountWithin(src, contract.rentprice, 'rent')
        if not rentPrice then return end

        duration = tonumber(contract.duration) or 0
        if not (duration >= 1) then
            return Notify({ target = src, description = Lang.agent.invalid_days, type = 'error' })
        end
        duration = math.floor(math.min(duration, Config.Rent.maxDuration))
    end

    local buyer = FW.GetSource(pending.buyer)
    if not buyer then
        return Notify({ target = src, description = Lang.agent.buyer_gone, type = 'error' })
    end

    if Money.Balance(buyer) < kaution + rentPrice then
        return Notify({ target = src, description = Lang.contract.no_money_agent, type = 'error' })
    end

    local owned = Housing.CountOwned(pending.buyer)
    if owned >= Config.MaxHouses then
        return Notify({
            target = src,
            description = Lang.agent.buyer_max:format(owned, Config.MaxHouses),
            type = 'error',
        })
    end

    offers = offers + 1

    pending.contract = {
        id              = offers,
        expires         = os.time() + OFFER_SECONDS,
        agentSource     = src,
        agentName       = FW.GetName(src) or Lang.common.unknown,
        agentIdentifier = FW.GetIdentifier(src),
        kaution         = kaution,
        rentPrice       = rentPrice,
        duration        = duration,
        type            = pending.type,
    }

    TriggerClientEvent('te_housing:contract:offer', buyer, {
        id        = pending.contract.id,
        houseId   = houseId,
        total     = kaution + rentPrice,
        agentName = pending.contract.agentName,
        kaution   = kaution,
        rentPrice = rentPrice,
        duration  = duration,
        type      = pending.type,
    })

    Notify({ target = src, description = Lang.contract.offer_sent, type = 'info' })

    Audit.Log('ContractSent', src, houseId,
        'Customer', FW.GetName(buyer),
        'Customer identifier', Audit.Code(pending.buyer),
        'Contract type', pending.type == 'rented' and 'Rent' or 'Purchase',
        pending.type == 'rented' and 'Deposit' or 'Price', Audit.Money(kaution),
        'Rent', pending.type == 'rented' and Audit.Money(rentPrice) or nil,
        'Term', pending.type == 'rented' and (duration .. ' days') or nil)
end)

-- offerId is the contract the customer has seen: an answer to an earlier one never signs a later one with other amounts.
RegisterNetEvent('te_housing:contract:respond', function(houseId, accepted, offerId)
    local src = source
    if type(houseId) ~= 'string' then return end

    local pending = queue[houseId]
    if not pending or not pending.contract then
        return Notify({ target = src, description = Lang.contract.offer_gone, type = 'error' })
    end

    if FW.GetIdentifier(src) ~= pending.buyer then return end

    local contract = pending.contract
    local agent = contract.agentSource

    if contract.id ~= offerId then
        -- closing the replaced offer counts as a refusal of that one only
        if accepted then Notify({ target = src, description = Lang.contract.offer_gone, type = 'error' }) end
        return
    end

    -- Taken out before anything waits: signing twice in the same moment must not charge twice.
    pending.contract = nil

    if contract.expires < os.time() then
        return Notify({ target = src, description = Lang.contract.offer_gone, type = 'error' })
    end

    if not accepted then
        Notify({ target = src, description = Lang.contract.declined_buyer, type = 'info' })

        if FW.GetIdentifier(agent) then
            Notify({
                target = agent,
                description = Lang.contract.declined_agent:format(houseId),
                type = 'error',
            })
        end

        Audit.Log('ContractDeclined', src, houseId,
            'Agent', contract.agentName,
            'Contract type', contract.type == 'rented' and 'Rent' or 'Purchase')
        return
    end

    local house = Housing.Exists(houseId)
    if not house then
        queue[houseId] = nil
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if Houses[houseId] then
        queue[houseId] = nil
        return Notify({ target = src, description = Lang.contract.offer_gone, type = 'error' })
    end

    -- Several offers can be open at once, so the limit counts again when one is signed.
    local owned = Housing.CountOwned(pending.buyer)
    if owned >= Config.MaxHouses then
        return Notify({
            target = src,
            description = Lang.agent.buyer_max:format(owned, Config.MaxHouses),
            type = 'error',
        })
    end

    local total = contract.kaution + contract.rentPrice
    local provisionPct = 0
    if contract.type ~= 'rented' then provisionPct = Economy.Price(Economy.Keys.provision) end
    if not provisionPct then
        if FW.GetIdentifier(agent) then
            Notify({ target = agent, description = Lang.common.price_unavailable, type = 'error' })
        end
        return Notify({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end
    -- Commission and what a resale pays back never add up to more than the price: buying and selling in a circle would
    -- create money.
    local sellPct = math.min(math.max(Economy.Price(Economy.Keys.sell) or 0, 0), 100)
    provisionPct = math.min(math.max(provisionPct, 0), 100 - sellPct)
    local provision = math.floor(total * (provisionPct / 100))

    local function paymentFailed(stage)
        local accounts = Money.Breakdown(src)

        Audit.Log('ContractPaymentFailed', src, houseId,
            'Step', stage,
            'Agent', contract.agentName,
            'Contract type', contract.type == 'rented' and 'Rent' or 'Purchase',
            'Due', Audit.Money(total),
            'Account in the game', accounts.live and Audit.Money(accounts.live) or nil,
            'Bank account', accounts.cached and Audit.Money(accounts.cached) or nil)

        if FW.GetIdentifier(agent) then
            Notify({ target = agent, description = Lang.contract.no_money_agent, type = 'error' })
        end
    end

    if Money.Balance(src) < total then
        paymentFailed('Pre-check')
        return Notify({ target = src, description = Lang.contract.no_money, type = 'error' })
    end

    local reason = contract.type == 'rented' and Lang.booking.rent_deposit or Lang.booking.house_buy
    if not Money.Remove(src, total, reason:format(houseId)) then
        paymentFailed('Charge')
        return Notify({ target = src, description = Lang.contract.pay_failed, type = 'error' })
    end

    local rented = contract.type == 'rented'
    local days = math.min(math.max(contract.duration, 1), Config.Rent.maxDuration)
    local nextRent = rented and (os.time() + Config.Rent.interval) or nil
    local rentEnd = rented and (os.time() + days * 86400) or nil

    local created = Housing.Create(house, pending.buyer, FW.GetName(src), contract.agentName,
        contract.type, nextRent, contract.kaution, contract.rentPrice, rentEnd)

    if not created then
        Money.Add(src, total, Lang.booking.house_refund:format(houseId))
        Log.Error(RES, 'could not create house %s after payment, refunded the buyer', houseId)
        return Notify({ target = src, description = Lang.contract.create_failed, type = 'error' })
    end

    if rented then
        Money.AddJob(Config.Agents.job, contract.kaution, Lang.booking.deposit:format(houseId))
        if contract.rentPrice > 0 then
            Money.AddJob(Config.Agents.job, contract.rentPrice, Lang.booking.first_rent:format(houseId))
        end
    else
        Money.AddJob(Config.Agents.job, provision, Lang.booking.commission:format(houseId))
    end

    DB.Async([[
        INSERT INTO `te_housing_agent_deals`
        (`agent_identifier`, `agent_name`, `house_id`, `deal_type`, `amount`, `provision`, `created_at`)
        VALUES (@agent, @name, @house, @type, @amount, @provision, @at)
    ]], {
        ['@agent']     = contract.agentIdentifier,
        ['@name']      = contract.agentName,
        ['@house']     = houseId,
        ['@type']      = contract.type,
        ['@amount']    = total,
        ['@provision'] = rented and total or provision,
        ['@at']        = os.time(),
    })

    if queue[houseId] == pending then queue[houseId] = nil end

    local buyerName = FW.GetName(src) or Lang.common.unknown
    local price = Audit.Money(contract.kaution)

    if FW.GetIdentifier(agent) then
        Notify({
            target = agent,
            description = rented
                and Lang.contract.done_seller_rent:format(buyerName, price, Audit.Money(contract.rentPrice), days)
                or Lang.contract.done_seller_buy:format(buyerName, price, Audit.Money(provision)),
            type = 'success',
        })
    end

    Notify({
        target = src,
        description = rented
            and Lang.contract.done_buyer_rent:format(contract.agentName, price, Audit.Money(contract.rentPrice), days)
            or Lang.contract.done_buyer_buy:format(contract.agentName, price, Audit.Money(provision)),
        type = 'success',
    })

    Audit.Log('ContractAccepted', src, houseId,
        'Contract type', rented and 'Rent' or 'Purchase',
        'Customer', buyerName,
        'Customer identifier', Audit.Code(pending.buyer),
        'Agent', contract.agentName,
        rented and 'Deposit' or 'Price', Audit.Money(contract.kaution),
        'Rent', rented and Audit.Money(contract.rentPrice) or nil,
        'Term', rented and (days .. ' days') or nil,
        'Paid', Audit.Money(total),
        'Commission', Audit.Money(provision))
end)

--- Ends the tenancy of a house from outside: pays the deposit of a rental back and tells the resident. The object stays.
--- Returns whether it happened.
function Housing.Evict(src, houseId, reason)
    local house = Houses[houseId]
    if not house then return false end

    local owner = house.owner
    local contractType = house.type
    local kaution = math.floor(house.kaution or 0)

    if not Housing.Delete(houseId, reason) then return false end

    local refunded = false
    if contractType == 'rented' and kaution > 0 then
        refunded = Money.PayFromJob(Config.Agents.job, owner, kaution, Lang.booking.deposit_refund:format(houseId))
        if not refunded then
            Log.Error(RES, 'deposit of %d$ for %s (house %s) could not be paid back', kaution, tostring(owner), houseId)
        end
    end

    local tenant = FW.GetSource(owner)
    if tenant then
        Notify({
            target = tenant,
            description = refunded and Lang.agent.evicted_refund:format(houseId, Audit.Money(kaution))
                or Lang.agent.evicted_tenant:format(houseId),
            type = 'error',
        })
    end

    Audit.Log('TenantKicked', src, houseId,
        'Residents', Housing.NameOf(owner),
        'Identifier', Audit.Code(owner),
        'Deposit refunded', refunded and Audit.Money(kaution) or 'no')

    return true
end

RegisterNetEvent('te_housing:agent:evict', function(houseId)
    local src = source
    if denyNonAgent(src) or denyAway(src) then return end
    if type(houseId) ~= 'string' then return end

    if not Houses[houseId] then
        return Notify({ target = src, description = Lang.agent.house_free, type = 'error' })
    end

    if not Housing.Evict(src, houseId, 'evicted') then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Notify({ target = src, description = Lang.agent.evicted, type = 'success' })
end)

RegisterNetEvent('te_housing:agent:extend', function(houseId, days)
    local src = source
    if denyNonAgent(src) or denyAway(src) then return end
    if type(houseId) ~= 'string' then return end

    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if house.type ~= 'rented' then
        return Notify({ target = src, description = Lang.agent.extend_only_rent, type = 'error' })
    end

    days = math.floor(tonumber(days) or 0)
    if days < 1 then
        return Notify({ target = src, description = Lang.agent.invalid_days, type = 'error' })
    end
    days = math.min(days, Config.Rent.maxDuration)

    local now = os.time()
    local newEnd = math.max(house.rent_end or now, now) + days * 86400

    if not Housing.Set(houseId, 'rent_end', newEnd) then
        Log.Error(RES, 'could not extend the rental of house %s', houseId)
        return Notify({ target = src, description = Lang.agent.extend_failed, type = 'error' })
    end

    house.rent_end = newEnd
    Housing.Sync()

    local remaining = math.max(0, math.ceil((newEnd - now) / 86400))
    Notify({
        target = src,
        description = Lang.agent.extend_done:format(days, remaining),
        type = 'success',
    })

    Audit.Log('ContractExtended', src, houseId,
        'At', days .. ' days',
        'Still running', remaining .. ' days',
        'Ends on', Audit.When(newEnd))
end)

RegisterNetEvent('te_housing:agent:removeObject', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end

    -- From the agent menu, so from minGrade on - not only with the tools.
    if not Housing.IsAdmin(src) and not Housing.IsAgent(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end
    if not Housing.IsAdmin(src) and denyAway(src) then return end

    if not AllHouses[houseId] then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if Houses[houseId] then
        return Notify({ target = src, description = Lang.agent.object_taken, type = 'error' })
    end

    if not Housing.RemoveObject(houseId) then
        return Notify({ target = src, description = Lang.agent.object_failed, type = 'error' })
    end

    Notify({ target = src, description = Lang.agent.object_removed:format(houseId), type = 'success' })

    Audit.Log('ObjectRemoved', src, houseId)
end)

--- Does the stash content fit into the limits of the new interior? Checked is the highest
--- occupied slot, not the number of items: a piece in slot 30 would no longer be
--- reachable after shrinking to 20 slots.
local function stashFits(houseId, cfg, slots)
    local lastSlot = 0

    for _, entry in ipairs(Housing.StashItems(houseId)) do
        if (entry.slot or 0) > lastSlot then lastSlot = entry.slot end
    end

    return Housing.StashWeight(houseId) <= Housing.MaxStorage(houseId, cfg.storage)
        and lastSlot <= math.min(slots, cfg.slotsMax)
end

--- Whoever stands in the house would stand in the old interior after the switch. The server
--- takes the bucket, the client does the teleport to the door. The stash closes as well, otherwise
--- the owner could still put something in while it is checked whether the content fits.
--- gone = true: because the house is removed, not rebuilt.
function Housing.SendOutside(houseId, gone)
    Housing.CloseStashes(houseId)

    for identifier, inside in pairs(PlayerInHouse) do
        if inside == houseId then
            local target = FW.GetSource(identifier)
            if target then
                Housing.SetInside(target, nil)
                TriggerClientEvent('te_housing:house:kick', target, houseId, gone == true)
            end
        end
    end
end

RegisterNetEvent('te_housing:agent:interior', function(houseId, interiorId)
    local src = source
    if denyNonAgent(src) then return end
    if type(houseId) ~= 'string' or type(interiorId) ~= 'string' then return end
    if denyAway(src) then return end
    if not Security.Cooldown('te_housing:interior', 3000, src) then return end

    local catalog = AllHouses[houseId]
    if not catalog then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    -- An apartment from Config.Interiors or a shell from Config.Shells. The shell
    -- stands below the entrance of the house, its points follow from that.
    local shell = Config.Shells.find(interiorId)
    local cfg = Config.Interiors[interiorId]

    if shell and not cfg then
        if not catalog.enter then
            return Notify({ target = src, description = Lang.agent.no_interior, type = 'error' })
        end

        cfg = Housing.ShellPlan(shell, catalog.enter)
    end

    if not cfg then
        return Notify({ target = src, description = Lang.agent.no_interior, type = 'error' })
    end

    if catalog.interior_id == interiorId then
        return Notify({ target = src, description = Lang.agent.interior_same, type = 'info' })
    end

    local previous = catalog.interior_id or 'default'
    local house = Houses[houseId]

    -- During a burglary the real items lie in the temporary robbery stash. A
    -- shrunken stash would be too small for what is moved back afterwards.
    if house and house.robbing then
        return Notify({ target = src, description = Lang.agent.interior_rob, type = 'error' })
    end

    local warehouse = house and Housing.WarehouseConfig(interiorId, houseId)
    if house and not warehouse then
        return Notify({ target = src, description = Lang.warehouse.no_data, type = 'error' })
    end

    Housing.SendOutside(houseId)

    if house and not stashFits(houseId, warehouse, house.slots) then
        return Notify({ target = src, description = Lang.agent.interior_full, type = 'error' })
    end

    local fields = Housing.InteriorPoints(cfg)
    fields.interior_id = interiorId
    -- From shell to apartment the model disappears, the other way round it is added.
    fields.shell_spawn = cfg.spawn and json.encode(cfg.spawn) or Housing.NULL
    fields.shell_rot = cfg.spawn and json.encode({ x = 0.0, y = 0.0, z = 0.0 }) or Housing.NULL
    -- If the config lists nothing to maintain for the new interior, the object counts
    -- as open again: if the points are added to the config later, the start fills them in.
    fields.points_checked = Housing.InteriorHasCare(cfg) and 1 or 0

    local statements = { Housing.CatalogUpdate(houseId, fields) }
    if not statements[1] then
        return Notify({ target = src, description = Lang.agent.interior_failed, type = 'error' })
    end

    -- Plant and damage spots change with the interior: the old damages lie at
    -- spots that no longer exist, and the plant is a different one. Both start
    -- anew. The power credit carries over; only a meter that did not exist before
    -- gets its starting credit.
    local upkeep = house and Upkeep.Renewed(house.upkeep, {
        plant  = true,
        damage = true,
        power  = cfg.power ~= nil and catalog.power == nil,
    })

    if upkeep then
        statements[#statements + 1] = Upkeep.Statement(houseId, upkeep)
    end

    -- The upgrade is only capped, never raised: switching there and back would
    -- otherwise be a free upgrade, and a slot costs the tenant money.
    local slots = house and math.min(house.slots, warehouse.slotsMax)

    if house then
        statements[#statements + 1] = {
            query = 'UPDATE `te_housing_owned_houses` SET `interiorId` = @interior, `slots` = @slots WHERE `house_id` = @house_id',
            values = { ['@interior'] = interiorId, ['@slots'] = slots, ['@house_id'] = houseId },
        }
    end

    -- Catalogue and allocated house both store the interior; if they diverge,
    -- the tenant stands in different rooms than their stash.
    if not DB.Transaction(statements) then
        Log.Error(RES, 'could not switch house %s from interior %s to %s', houseId, previous, interiorId)
        return Notify({ target = src, description = Lang.agent.interior_failed, type = 'error' })
    end

    Housing.ApplyCatalog(houseId, fields)

    if house then
        house.interiorId = interiorId
        house.slots = slots
        house.upkeep = upkeep

        Housing.SetStashSlots(houseId, slots)
        Housing.RegisterStash(houseId, slots, interiorId)
        Housing.Sync()
    end

    Housing.SyncCatalog()

    -- In the new interior no spot is right any more: what stood inside goes into storage,
    -- and stash and wardrobe have to be set anew.
    Props.StoreArea(houseId, 1)
    Spots.Reset(houseId)

    Notify({
        target = src,
        description = Lang.agent.interior_done:format(houseId, interiorId),
        type = 'success',
    })

    Audit.Log('InteriorChanged', src, houseId,
        'From', previous,
        'Open', interiorId,
        'Occupied', house and true or false)
end)

TE.callback.register('agent:dashboard', function(src)
    if not Housing.IsAgent(src) then
        return { success = false, msg = Lang.common.not_agent }
    end

    local identifier = FW.GetIdentifier(src)

    local mine = DB.Single([[
        SELECT COUNT(*) AS cnt, COALESCE(SUM(`provision`), 0) AS total
        FROM `te_housing_agent_deals` WHERE `agent_identifier` = @id
    ]], { ['@id'] = identifier })

    local recent = DB.Query([[
        SELECT `house_id`, `deal_type`, `amount`, `provision`, `created_at`
        FROM `te_housing_agent_deals` WHERE `agent_identifier` = @id ORDER BY `id` DESC LIMIT 10
    ]], { ['@id'] = identifier })

    local deals = {}
    for _, row in ipairs(recent) do
        deals[#deals + 1] = {
            label     = Lang.agent.house_label:format(row.house_id),
            type      = row.deal_type,
            amount    = tonumber(row.amount) or 0,
            provision = tonumber(row.provision) or 0,
            date      = row.created_at and Housing.DateFormat(row.created_at) or '-',
        }
    end

    -- A contract only counts as overdue once the rent check should have seen it
    -- once. Otherwise every contract would show red between two runs.
    local grace = Config.Rent.cronInterval + 30
    local now = os.time()
    local active, overdue, income = 0, 0, 0

    for _, house in pairs(Houses) do
        if house.type == 'rented' then
            active = active + 1
            income = income + (house.rent_price or 0)
            if house.rent_date and (now - house.rent_date) > grace then
                overdue = overdue + 1
            end
        end
    end

    return {
        success        = true,
        myProvision    = (mine and tonumber(mine.total)) or 0,
        myDealCount    = (mine and tonumber(mine.cnt)) or 0,
        recentDeals    = deals,
        activeRentals  = active,
        overdueRentals = overdue,
        cycleIncome    = income,
    }
end)

RegisterNetEvent('te_housing:agent:viewing', function(targetId, houseId, minutes, join)
    local src = source
    join = join == true
    if denyNonAgent(src) then return end
    if type(houseId) ~= 'string' then return end

    if denyAway(src) then return end

    if not Housing.Exists(houseId) then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if Houses[houseId] then
        return Notify({ target = src, description = Lang.agent.viewing_taken, type = 'error' })
    end

    targetId = tonumber(targetId)
    local targetIdentifier = targetId and FW.GetIdentifier(targetId)
    if not targetIdentifier then
        return Notify({ target = src, description = Lang.common.player_offline, type = 'error' })
    end

    if not Security.DistanceCheck(targetId, GetEntityCoords(GetPlayerPed(src)), Config.Marker.drawDistance) then
        return Notify({ target = src, description = Lang.agent.viewing_far, type = 'error' })
    end

    if PlayerInHouse[targetIdentifier] then
        return Notify({ target = src, description = Lang.agent.viewing_inside, type = 'error' })
    end

    if ActiveViewings[targetId] then
        return Notify({ target = src, description = Lang.agent.viewing_running, type = 'error' })
    end

    local mins = math.min(math.max(math.floor(tonumber(minutes) or 0), 1), Config.Viewing.maxMinutes)

    local viewing = { houseId = houseId }
    ActiveViewings[targetId] = viewing
    TriggerClientEvent('te_housing:viewing:start', targetId, houseId)

    if join then
        ActiveViewings[src] = viewing
        TriggerClientEvent('te_housing:viewing:start', src, houseId)
    end

    local started = join and Lang.agent.viewing_started or Lang.agent.viewing_started_solo
    Notify({
        target = src,
        description = started:format(FW.GetName(targetId) or '?', houseId, mins),
        type = 'success',
    })
    Notify({
        target = targetId,
        description = Lang.agent.viewing_invited:format(houseId, mins),
        type = 'info',
    })

    Audit.Log('ViewingStarted', src, houseId,
        'Customer', FW.GetName(targetId),
        'Duration', mins .. ' minutes',
        'Agent comes along', join and true or false)

    SetTimeout(mins * 60 * 1000, function()
        for _, id in ipairs({ targetId, src }) do
            if ActiveViewings[id] == viewing then
                ActiveViewings[id] = nil

                -- Whoever signed during the viewing stays in their house
                local identifier = FW.GetIdentifier(id)
                if identifier and not Housing.HasAccess(houseId, identifier) then
                    TriggerClientEvent('te_housing:viewing:end', id, houseId)
                    Notify({
                        target = id,
                        description = Lang.agent.viewing_over:format(houseId),
                        type = 'info',
                    })
                end
            end
        end
    end)
end)
