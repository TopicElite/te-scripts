-- Entry points of the players: opening at a branch or an ATM (both checked on the server), the one callback the bank
-- window uses for every action, the login steps and the console command.

local bridge = exports.te_bridge

local function near(src, coords, reach)
    local here = Bank.coords(src)
    return here ~= nil and coords ~= nil and Bank.distance(here, coords) <= reach
end

local function toVector(c)
    if type(c) ~= "table" and type(c) ~= "vector3" then return nil end
    local x, y, z = tonumber(c.x), tonumber(c.y), tonumber(c.z)
    return x and y and z and vector3(x, y, z) or nil
end

-- Client export OpenBank: the same check as a branch (the nearest one in reach), or a release the server gave first
-- through AllowClientOpen (a phone app, a script's own counter). A release is used once and expires.
local released = {}

function Bank.releaseClientOpen(src, seconds)
    released[src] = os.time() + math.max(1, math.min(300, math.tointeger(tonumber(seconds)) or 30))
end

AddEventHandler("playerDropped", function() released[source] = nil end)

TE.callback.register("te_banking:openClient", function(src)
    if not Bank.ready or not Bank.characterId(src) then return false end
    if released[src] and released[src] >= os.time() then
        released[src] = nil
        Actions.open(src, "remote", nil)
        return true
    end
    released[src] = nil
    for _, branch in ipairs(Settings.get().branches) do
        local coords = toVector(branch.coords)
        if near(src, coords, branch.radius + 3.0) then
            Actions.open(src, "branch", coords)
            return true
        end
    end
    return false
end)

TE.callback.register("te_banking:openBranch", function(src, id)
    if not Bank.ready or not Bank.characterId(src) then return false end
    for _, branch in ipairs(Settings.get().branches) do
        if branch.id == id then
            local coords = toVector(branch.coords)
            if not near(src, coords, branch.radius + 3.0) then
                Log.suspicious("OpenTooFar", src, { branch = id })
                return false
            end
            Actions.open(src, "branch", coords)
            return true
        end
    end
    return false
end)

local ATM_LOCATION_REACH = 3.0

local function knownAtm(coords, locations)
    if type(locations) ~= "table" or #locations == 0 then return true end
    for _, place in ipairs(locations) do
        local at = toVector(place)
        if at and Bank.distance(at, coords) <= ATM_LOCATION_REACH then return true end
    end
    return false
end

--- The checks of both ATM callbacks: place, account, card. Returns the account and the place or nil + why.
local function atAtm(src, coords)
    coords = toVector(coords)
    local atm = Settings.get().atm
    if not Bank.ready or not coords or not near(src, coords, (tonumber(atm.range) or 1.5) + 2.0) then return nil, "too_far" end
    if not knownAtm(coords, atm.locations) then
        Log.suspicious("AtmUnknown", src, { x = coords.x, y = coords.y, z = coords.z })
        return nil, "too_far"
    end
    local account = Accounts.ensurePersonal(Bank.characterId(src), Bank.characterName(src))
    if not account then return nil, "no_account" end
    if atm.cardRequired then
        local ok, count = pcall(function() return bridge:getItemCount(src, atm.cardItem) end)
        if not ok or (tonumber(count) or 0) < 1 then return nil, "no_card" end
    end
    return account, coords
end

--- What an ATM asks before it opens: card, PIN, lock.
TE.callback.register("te_banking:atm", function(src, coords)
    local account, place = atAtm(src, coords)
    if not account then return { ok = false, error = place } end
    if not Settings.get().atm.pinRequired then
        Actions.open(src, "atm", place)
        return { ok = true, open = true }
    end
    return { ok = true, open = false, lockedMinutes = Pin.lockedMinutes(account) }
end)

TE.callback.register("te_banking:atmPin", function(src, coords, pin)
    local account, place = atAtm(src, coords)
    if not account then return { ok = false, error = place } end
    if not Bank.cooldown(src) then return { ok = false, error = "cooldown" } end
    local state = Pin.check(src, account, type(pin) == "string" and pin or "")
    if state == "ok" or state == "default" or state == nil then
        Actions.open(src, "atm", place)
        return { ok = true }
    end
    if state == "locked" then return { ok = false, error = "pin_locked", lockedMinutes = Pin.lockedMinutes(account) } end
    return { ok = false, error = "pin_wrong" }
end)

TE.callback.register("te_banking:action", function(src, name, payload)
    if type(name) ~= "string" then return { ok = false, error = "unknown" } end
    return Actions.run(src, name, payload, false)
end)

RegisterNetEvent("te_banking:server:close", function() Actions.close(source) end)

-- Login: credits waiting for the character first, then queued garnishments (they read the new balance), then the
-- first PIN, shown this one time: afterwards only its hash is left (a forgotten PIN is set anew at a branch).
AddEventHandler("te_banking:characterReady", function(src, characterId, account)
    if not characterId then return end
    Ledger.applyQueue(src, characterId)
    Garnish.applyQueue(src, characterId)
    if account and account.pin_first then
        SetTimeout(15000, function()
            if Bank.characterId(src) ~= characterId then return end
            Bank.notify(src, "notify_first_pin", "info", tostring(account.pin_first))
            Db.update("UPDATE te_banking_accounts SET pin_first = NULL WHERE id = ?", { account.id })
        end)
    end
end)

AddEventHandler("te_bridge:characterUnloaded", function(src) Actions.close(src) end)

TE.command("te_banking", { restricted = true }, function(src, args)
    if src ~= 0 then return end
    if args[1] == "collect" then
        local ok, why = Invoices.collect(args[2])
        Log.info("collect %s: %s", tostring(args[2]), ok and "paid" or tostring(why))
    elseif args[1] == "testlog" then
        exports.te_bridge:log("TestEntry", "info", nil, { message = "te_banking test entry" },
            { category = "banking", test = true })
        Log.info("test log entry sent")
    else
        Log.info("usage: te_banking collect <invoice id> | testlog")
    end
end)
