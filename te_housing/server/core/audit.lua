-- Events of housing for the server's log (te_bridge area log): who did what with which house.
--
--   Audit.Log('KeyGiven', src, houseId, 'Recipient', name, 'Right', keyType)
--
--   event    name of the event (list below); Config.Audit.muted silences single events
--   actor    who it was: a server id, the character id of someone not online, or nil when the server acted
--   houseId  house number or nil
--   ...      field name and value in turns; a value nil leaves the field out
--
-- The event goes to the log provider of te_bridge with the category (options.category) for routing; without a log
-- script nothing happens.

Audit = {}

local bridge = exports.te_bridge

-- event -> category (lifecycle, management, contract, contractfail, rent, rentfail, storage, settings, posts, bell,
-- robbery, authority, props)
local CATEGORY = {
    HouseCreated = 'lifecycle',
    HouseDeleted = 'lifecycle',
    ObjectRemoved = 'lifecycle',
    InteriorChanged = 'lifecycle',
    PointsRetrofitted = 'lifecycle',
    ShellPoints = 'lifecycle',
    PlotSet = 'lifecycle',
    PlotCleared = 'lifecycle',
    PropsGranted = 'lifecycle',
    PropBought = 'props',
    PropSold = 'props',
    PropStaff = 'props',
    LockToggled = 'management',
    KeyGiven = 'management',
    KeyUpdated = 'management',
    KeyRemoved = 'management',
    ContractOffered = 'contract',
    ContractSent = 'contract',
    ContractAccepted = 'contract',
    ContractExtended = 'contract',
    ContractExpired = 'contract',
    ViewingStarted = 'contract',
    ContractDeclined = 'contractfail',
    ContractPaymentFailed = 'contractfail',
    ContractCancelled = 'contractfail',
    ContractAutoCancelled = 'contractfail',
    TenantKicked = 'contractfail',
    HouseSold = 'contractfail',
    RentPaid = 'rent',
    RentOverdue = 'rentfail',
    WarehouseUpgraded = 'storage',
    SecondWarehouse = 'storage',
    SpotSet = 'storage',
    BellSign = 'settings',
    AlarmUpgrade = 'settings',
    PowerCharged = 'settings',
    PowerStanding = 'settings',
    PowerStandingPaid = 'settings',
    PowerStandingFailed = 'settings',
    CraftsmanPaid = 'settings',
    PlantBought = 'settings',
    RefundStuck = 'settings',
    PostCreated = 'posts',
    PostDeleted = 'posts',
    BellRung = 'bell',
    BellAccepted = 'bell',
    RobberyDoorFailed = 'robbery',
    RobberyStarted = 'robbery',
    RobberyAlarm = 'robbery',
    RobberyStash = 'robbery',
    RobberySpotLooted = 'robbery',
    RobberySpotFailed = 'robbery',
    RobberyFinished = 'robbery',
    RobberyLockLifted = 'robbery',
    AuthorityEntry = 'authority',
    StaffEntry = 'authority',}

local WARN = { contractfail = true, rentfail = true, robbery = true }

--- An amount as the game shows it everywhere.
function Audit.Money(amount) return TE.money(amount) end

--- Identifiers as code, so a log that renders markdown does not read them as formatting.
function Audit.Code(text)
    if text == nil then return nil end
    return '`' .. tostring(text):gsub('`', "'") .. '`'
end

--- A point in time as the game shows it.
function Audit.When(timestamp)
    timestamp = tonumber(timestamp)
    if not timestamp then return nil end
    return os.date('%Y-%m-%d %H:%M', timestamp)
end

local function show(value)
    if value == true then return 'yes' end
    if value == false then return 'no' end
    return tostring(value)
end

local function muted(event)
    for _, name in ipairs(Config.Audit and Config.Audit.muted or {}) do
        if name == event then return true end
    end
    return false
end

function Audit.Log(event, actor, houseId, ...)
    if muted(event) then return end

    local data = { house = houseId and tostring(houseId) or nil, fields = {} }
    local count = select('#', ...)
    for i = 1, count, 2 do
        local name, value = select(i, ...)
        if name ~= nil and value ~= nil then
            data.fields[#data.fields + 1] = { name = tostring(name), value = show(value) }
        end
    end

    local who = actor
    if type(actor) == 'string' then
        who = { identifier = actor, name = FW.GetOfflineName(actor) }
    end

    local category = CATEGORY[event] or 'lifecycle'
    local ok, err = pcall(function()
        bridge:log(event, WARN[category] and 'warn' or 'info', who, data, { category = category })
    end)
    if not ok then Log.Debug('te_housing:audit', 'log failed: %s', tostring(err)) end
end
