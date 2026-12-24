-- State of the lab. There is always exactly one heist or none.
--
--   idle      nobody has a contract
--   contract  somebody bought the access and has Config.Contract.window minutes
--   breached  somebody is inside; the alarm level runs, the loot is open
--   cooldown  over, until cooldownUntil
--
-- Everything the clients need to know is in GlobalState.teHumaneLabs. The state of the
-- loot is in GlobalState.teHumaneLabsLoot on its own, because it changes often.

Heist = {}

local S = {
    phase         = 'idle',
    cooldownUntil = 0,
}
Heist.State = S

local function fresh()
    S.serial        = 0
    S.leader        = nil
    S.contractUntil = 0
    S.keycardSpot   = nil
    S.keycardTaken  = false
    S.method        = nil
    S.breachedAt    = 0
    S.doorsOpen     = false
    S.ventOpen      = false
    S.alarm         = 0
    S.stage         = 0
    S.camerasUntil  = 0
    S.camerasUsed   = false
    S.vaultTaken    = false
    S.crates        = {}
    S.lockers       = {}
    S.carried       = {}
    S.emptySince    = nil
end
fresh()

function Heist.Sync()
    GlobalState:set('teHumaneLabs', {
        phase    = S.phase,
        alarm    = math.floor(S.alarm),
        stage    = S.stage,
        doors    = S.doorsOpen,
        vent     = S.ventOpen,
        cameras  = S.camerasUntil <= os.time(),
        camsLeft = math.max(0, S.camerasUntil - os.time()),
        keycard  = (S.phase == 'contract' or S.phase == 'breached') and not S.keycardTaken and S.keycardSpot or nil,
    }, true)
end

function Heist.SyncLoot()
    GlobalState:set('teHumaneLabsLoot', {
        crates  = S.crates,
        lockers = S.lockers,
        vault   = S.phase == 'breached' and not S.vaultTaken,
    }, true)
end

local function stock()
    S.crates, S.lockers = {}, {}
    for i, crate in ipairs(Config.Crates.list) do S.crates[i] = crate.count end
    for i, locker in ipairs(Config.Lockers.list) do S.lockers[i] = locker.uses end
end

-- ----------------------------------------------------------------- Database

local function save()
    MySQL.update([[
        INSERT INTO `te_humanelabs_state` (`id`, `cooldown_until`, `last_leader`, `last_method`, `updated_at`)
        VALUES (1, ?, ?, ?, NOW())
        ON DUPLICATE KEY UPDATE `cooldown_until` = VALUES(`cooldown_until`), `last_leader` = VALUES(`last_leader`),
            `last_method` = VALUES(`last_method`), `updated_at` = NOW()
    ]], { S.cooldownUntil, S.leader, S.method })
end

CreateThread(function()
    -- A failed CREATE is printed with its table; the heist then stays unavailable (S.ready false).
    if not TESchema.new():runStatements({
        [[
        CREATE TABLE IF NOT EXISTS `te_humanelabs_state` (
            `id` TINYINT NOT NULL,
            `cooldown_until` BIGINT NOT NULL DEFAULT 0,
            `last_leader` VARCHAR(60) NULL,
            `last_method` VARCHAR(20) NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]],
        [[
        CREATE TABLE IF NOT EXISTS `te_humanelabs_cases` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `identifier` VARCHAR(60) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]],
    }) then return end

    S.cooldownUntil = tonumber(MySQL.scalar.await('SELECT `cooldown_until` FROM `te_humanelabs_state` WHERE `id` = 1')) or 0

    S.phase = S.cooldownUntil > os.time() and 'cooldown' or 'idle'
    S.ready = true
    Heist.Sync()
    Heist.SyncLoot()
end)

--- Only after loading from the database is it clear whether the lab is locked.
function Heist.Ready()
    return S.ready == true
end

-- ----------------------------------------------------------------- Queries

function Heist.Phase()
    if S.phase == 'cooldown' and S.cooldownUntil <= os.time() then
        S.phase = 'idle'
        Heist.Sync()
    end
    return S.phase
end

function Heist.Open()
    return S.phase == 'contract' or S.phase == 'breached'
end

function Heist.Breached()
    return S.phase == 'breached'
end

function Heist.CooldownText()
    return os.date(TE.locale('date_format') or '%Y-%m-%d %H:%M', S.cooldownUntil)
end

function Heist.PlayersInLab(extra)
    local out = {}
    local reach = Config.Lab.radius + (extra or 0)

    for _, src in ipairs(FW.GetPlayers()) do
        local ped = GetPlayerPed(src)
        if ped ~= 0 and #(GetEntityCoords(ped) - Config.Lab.center) <= reach then out[#out + 1] = src end
    end

    return out
end

function Heist.InLab(src)
    return Security.DistanceCheck(src, Config.Lab.center, Config.Lab.radius)
end

--- Missing units as text, or nil when every line is met.
function Heist.MissingUnits()
    local missing = {}

    for _, row in ipairs(Config.Contract.requirements) do
        if (row.min or 0) > 0 and #row.jobs > 0 then
            local have = #FW.OnDuty(row.jobs)
            if have < row.min then missing[#missing + 1] = ('%dx %s'):format(row.min - have, row.label) end
        end
    end

    return #missing > 0 and table.concat(missing, ', ') or nil
end

-- ----------------------------------------------------------------- Transitions

function Heist.StartContract(src)
    fresh()
    S.phase = 'contract'
    S.leader = FW.GetIdentifier(src)
    -- Id of this contract. It is on the keycard; a card from an earlier
    -- contract opens nothing any more. The time also survives a restart.
    S.serial = os.time()
    S.contractUntil = os.time() + Config.Contract.window * 60
    S.keycardSpot = math.random(#Config.Keycard.spots)
    stock()

    Heist.Sync()
    Heist.SyncLoot()
end

--- Somebody is inside. method: 'keycard' | 'vent' | 'drill'
function Heist.Breach(src, method)
    if S.phase ~= 'contract' and S.phase ~= 'breached' then return false end

    local first = S.phase == 'contract'
    if first then
        S.phase = 'breached'
        S.method = method
        S.breachedAt = os.time()
        S.cooldownUntil = os.time() + Config.Cooldown.hours * 3600
        save()

        Audit.Log('Breach', src, 'method', method, 'alarm', math.floor(S.alarm), 'lockedUntil', S.cooldownUntil)
    end

    Heist.Sync()
    Heist.SyncLoot()
    if first then Alarm.Recheck() end
    return true
end

function Heist.OpenDoors()
    if S.doorsOpen then return end
    S.doorsOpen = true
    Heist.Sync()
end

function Heist.End(reason)
    if S.phase ~= 'contract' and S.phase ~= 'breached' then return end

    local wasBreached = S.phase == 'breached'
    local leader = S.leader

    -- Carried crates lapse with the heist.
    for src in pairs(S.carried) do TriggerClientEvent('te_humanelabs:drop', src) end

    Guards.Stop()
    fresh()
    -- A lapsed contract locks nothing, only the break-in sets the lock.
    S.phase = wasBreached and 'cooldown' or 'idle'

    Heist.Sync()
    Heist.SyncLoot()
    TriggerClientEvent('te_humanelabs:ended', -1)

    Audit.Log(wasBreached and 'HeistEnded' or 'ContractLapsed', leader, 'reason', reason)
end

function Heist.ClearCooldown()
    S.cooldownUntil = 0
    if S.phase == 'cooldown' then S.phase = 'idle' end
    save()
    Heist.Sync()
end

-- The contract lapses, the heist ends when the lab is empty. Cameras come back on.
CreateThread(function()
    while true do
        Wait(5000)

        local now = os.time()

        if S.phase == 'contract' and now >= S.contractUntil then
            local src = S.leader and FW.GetSource(S.leader)
            Heist.End('lapsed')
            if src then Notify(src, TE.locale('contract_lapsed'), 'warn') end
        elseif S.phase == 'breached' then
            if #Heist.PlayersInLab(40.0) == 0 then
                S.emptySince = S.emptySince or now
                if now - S.emptySince >= Config.EmptyEnd then Heist.End('empty') end
            else
                S.emptySince = nil
            end

            if S.camerasUntil > 0 and S.camerasUntil <= now then
                S.camerasUntil = 0
                Heist.Sync()
            end
        end
    end
end)
