-- Loot: carry crates from the stacks and load them, search lockers, cold room.

local S = Heist.State

local function crateAt(index)
    return Config.Crates.list[tonumber(index) or -1]
end

-- ---------------------------------------------------------------- Crates

TE.callback.register('te_humanelabs:crate:begin', function(src, index)
    index = tonumber(index)
    if not Security.Cooldown('crate', 1500, src) then return { ok = false, reason = 'busy' } end
    if not Heist.Breached() then return { ok = false, reason = 'not_ready' } end
    if S.carried[src] then return { ok = false, reason = 'carrying' } end

    local crate = crateAt(index)
    if not crate or (S.crates[index] or 0) <= 0 then return { ok = false, reason = 'crate_empty' } end
    if not Security.DistanceCheck(src, crate.coords.xyz, 3.5) then return { ok = false, reason = 'too_far' } end

    Timed.Begin(src, 'crate' .. index)
    return { ok = true, ms = Config.Crates.take }
end)

TE.callback.register('te_humanelabs:crate:finish', function(src, index)
    index = tonumber(index)
    if not Timed.Done(src, 'crate' .. tostring(index), Config.Crates.take) then return { ok = false, reason = 'failed' } end
    if not Heist.Breached() or S.carried[src] then return { ok = false, reason = 'failed' } end

    local crate = crateAt(index)
    if not crate or (S.crates[index] or 0) <= 0 then return { ok = false, reason = 'crate_empty' } end
    if not Security.DistanceCheck(src, crate.coords.xyz, 4.0) then return { ok = false, reason = 'too_far' } end

    -- Take it off the stack before the crate is loaded: so nobody gets the same last one.
    S.crates[index] = S.crates[index] - 1
    S.carried[src] = { goods = crate.goods, from = index }
    Heist.SyncLoot()
    Alarm.Add(Config.Crates.alarm, true)

    return { ok = true, goods = crate.goods, label = Config.Goods[crate.goods].label }
end)

local function giveBack(src)
    local carried = S.carried[src]
    if not carried then return end

    S.carried[src] = nil
    if Heist.Breached() then
        S.crates[carried.from] = (S.crates[carried.from] or 0) + 1
        Heist.SyncLoot()
    end
end

-- Crate put down (stumbled, died, cancelled): it goes back onto the stack.
RegisterNetEvent('te_humanelabs:crate:drop', function() giveBack(source) end)
AddEventHandler('playerDropped', function() giveBack(source) end)

TE.callback.register('te_humanelabs:crate:load', function(src, netId)
    if not Security.Cooldown('load', 1500, src) then return { ok = false, reason = 'busy' } end

    -- Take the crate out at once: the first access to a trunk may wait, and a crate:drop
    -- in that time would otherwise put it back AND into the trunk.
    local carried = S.carried[src]
    if not carried then return { ok = false, reason = 'failed' } end
    S.carried[src] = nil

    local function keep(reason)
        if Heist.Breached() and GetPlayerName(src) and not S.carried[src] then
            S.carried[src] = carried
        else
            S.crates[carried.from] = (S.crates[carried.from] or 0) + 1
            Heist.SyncLoot()
        end
        return { ok = false, reason = reason }
    end

    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return keep('failed') end

    -- The target script measures the distance from the rear, the server from the middle of the vehicle.
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > 7.0 then return keep('too_far') end

    local trunk = Inv.Trunk(veh)
    if not trunk then return keep('load_no_trunk') end
    if not Inv.TrunkAdd(trunk, carried.goods, 1) then return keep('load_full') end

    return { ok = true, message = TE.locale('load_done', Config.Goods[carried.goods].label) }
end)

-- ---------------------------------------------------------------- Lockers

TE.callback.register('te_humanelabs:locker:begin', function(src, index)
    if not Security.Cooldown('locker', 1500, src) then return { ok = false, reason = 'busy' } end
    if not Heist.Breached() then return { ok = false, reason = 'not_ready' } end

    index = tonumber(index)
    local locker = Config.Lockers.list[index or -1]
    if not locker or (S.lockers[index] or 0) <= 0 then return { ok = false, reason = 'locker_empty' } end
    if not Security.DistanceCheck(src, locker.coords, 3.0) then return { ok = false, reason = 'too_far' } end

    Timed.Begin(src, 'locker' .. index)
    return { ok = true, ms = Config.Lockers.search }
end)

TE.callback.register('te_humanelabs:locker:finish', function(src, index)
    index = tonumber(index)
    if not Timed.Done(src, 'locker' .. tostring(index), Config.Lockers.search) then return { ok = false, reason = 'failed' } end
    if not Heist.Breached() then return { ok = false, reason = 'not_ready' } end

    local locker = Config.Lockers.list[index or -1]
    if not locker or (S.lockers[index] or 0) <= 0 then return { ok = false, reason = 'locker_empty' } end
    if not Security.DistanceCheck(src, locker.coords, 4.0) then return { ok = false, reason = 'too_far' } end

    local item = locker.goods[math.random(#locker.goods)]
    local amount = math.random(Config.Lockers.amount[1], Config.Lockers.amount[2])
    if not Inv.CanCarry(src, item, amount) then return { ok = false, reason = 'inventory_full' } end

    S.lockers[index] = S.lockers[index] - 1
    if not Inv.Add(src, item, amount) then
        S.lockers[index] = (S.lockers[index] or 0) + 1
        return { ok = false, reason = 'inventory_full' }
    end
    Heist.SyncLoot()
    Alarm.Add(Config.Lockers.alarm, true)

    return { ok = true, message = TE.locale('locker_found', amount, Config.Goods[item].label) }
end)

-- ---------------------------------------------------------------- Cold room

local function vaultSetup()
    local g = Config.Vault.game
    return { cols = g.cols, rows = g.rows, seconds = g.seconds }
end

TE.callback.register('te_humanelabs:vault:begin', function(src)
    if not Security.Cooldown('vault', 2000, src) then return { ok = false, reason = 'busy' } end
    if not Heist.Breached() then return { ok = false, reason = 'not_ready' } end
    if S.vaultTaken then return { ok = false, reason = 'vault_taken' } end
    if not Security.DistanceCheck(src, Config.Vault.spot, 3.0) then return { ok = false, reason = 'too_far' } end
    if not Inv.CanCarry(src, Config.Vault.reward, 1) then return { ok = false, reason = 'inventory_full' } end

    local round = Games.Deal(src, {
        game = 'circuit', purpose = 'vault', setup = vaultSetup(),
        spot = Config.Vault.spot, reach = 5.0, tries = { n = 4, perMs = 600000 },
    })
    if not round then return { ok = false, reason = 'busy' } end

    return { ok = true, round = round }
end)

TE.callback.register('te_humanelabs:vault:finish', function(src, id, result)
    if not Heist.Breached() or S.vaultTaken then Games.Void(src) return { ok = false, reason = 'vault_taken' } end
    if not Games.Settle(src, 'vault', id, result) then return { ok = false, reason = 'vault_failed' } end

    -- Taken before the item is given: giving may wait, and there is only one case.
    S.vaultTaken = true
    if not Inv.Add(src, Config.Vault.reward, 1) then
        S.vaultTaken = false
        return { ok = false, reason = 'inventory_full' }
    end
    Heist.SyncLoot()
    Alarm.Add(Config.Vault.alarm)

    local identifier = FW.GetIdentifier(src)
    if identifier then MySQL.insert('INSERT INTO `te_humanelabs_cases` (`identifier`) VALUES (?)', { identifier }) end
    Audit.Log('CaseTaken', src)

    return { ok = true, message = TE.locale('vault_done') }
end)
