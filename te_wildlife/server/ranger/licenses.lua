-- Who holds a license and who needs one (Config.LicenseRule). Licenses come from a license script through
-- te_bridge (area licenses); the hunting license can be an item in the inventory as well.

Licenses = {}

local bridge = exports.te_bridge
local rule = Config.LicenseRule

local source = rule.source
if source ~= 'license' and source ~= 'item' and source ~= 'any' then
    Log.Warn('te_wildlife:license', "LicenseRule.source = '%s' is unknown (license, item, any), using any", tostring(source))
    source = 'any'
end

for what, value in pairs(rule.needs) do
    if value ~= 'always' and value ~= 'never' and value ~= 'script' then
        Log.Warn('te_wildlife:license', "LicenseRule.needs.%s = '%s' is unknown (always, never, script), using always",
            tostring(what), tostring(value))
    end
end

--- Name of a type in the license script.
local function scriptName(licenseType)
    return licenseType == 'hunting' and rule.name or licenseType
end

function Licenses.Label(licenseType)
    local cfg = Config.Licenses[licenseType]
    return cfg and cfg.label or licenseType
end

--- true when te_bridge runs and no script of the server knows licenses at all. A te_bridge that is just
--- restarting answers nil as well and must not open the dealer.
function Licenses.NoScript()
    local provider = bridge:getIntegration('licenses')
    return provider == nil and TE.bridgeReady()
end

--- Character a license item was issued to; nil when nothing on it says so.
local function issuedTo(piece)
    local metadata = type(piece.metadata) == 'table' and piece.metadata or {}
    return metadata.owner or metadata.citizenid
end

--- 'own', 'foreign' (only somebody else's in the inventory) or nil.
local function carriedItem(src, identifier)
    local found
    for _, piece in ipairs(Inv.Pieces(src, rule.item)) do
        local owner = issuedTo(piece)
        if rule.borrowed or owner == nil or owner == identifier then return 'own' end
        found = 'foreign'
    end
    return found
end

--- who = server id or character id. → holds, foreign (an item of somebody else was found)
local function holds(who, licenseType)
    local src = type(who) == 'number' and who or FW.GetSource(who)
    local identifier = type(who) == 'number' and FW.GetIdentifier(who) or who
    if not identifier or not Config.Licenses[licenseType] then return false, false end

    local item
    if licenseType == 'hunting' and source ~= 'license' and src then
        item = carriedItem(src, identifier)
        if item == 'own' then return true, false end
    end
    if licenseType == 'hunting' and source == 'item' then return false, item == 'foreign' end
    return bridge:hasLicense(identifier, scriptName(licenseType)) == true, item == 'foreign'
end

function Licenses.Has(who, licenseType)
    return (holds(who, licenseType))
end

--- What a player without the license could get, for the interface.
function Licenses.Hint(licenseType)
    if licenseType ~= 'hunting' or source == 'license' then return TE.locale('license_from_script') end
    if source == 'item' or Licenses.NoScript() then return TE.locale('license_from_item', Inv.Label(rule.item)) end
    return TE.locale('license_from_any', Inv.Label(rule.item))
end

--- true, or false with the reason and its arguments for the player.
function Licenses.Check(src, licenseType)
    local held, foreign = holds(src, licenseType)
    if held then return true end
    if foreign then return false, 'shop_license_foreign', { Inv.Label(rule.item) } end

    local label = Licenses.Label(licenseType)
    if licenseType == 'hunting' and source ~= 'license' then
        if source == 'item' or Licenses.NoScript() then return false, 'shop_license_item', { Inv.Label(rule.item) } end
        return false, 'shop_license_any', { label, Inv.Label(rule.item) }
    end
    if Licenses.NoScript() then return false, 'shop_no_license_script', { label } end
    return false, 'shop_license', { label }
end

local function needed(value)
    if not rule.required then return false end
    if value == 'script' then return not Licenses.NoScript() end
    return value ~= 'never'
end

--- Does this part of the dealer ('buy', 'sell', 'weapons') need the hunting license?
function Licenses.NeededAtDealer(what)
    local old = Config.Shop.withoutLicenseScript
    if rule.required and (old == 'everybody' or old == 'nobody') and Licenses.NoScript() then return old == 'nobody' end
    return needed(rule.needs[what])
end

--- May the player hunt? Otherwise killing an animal is poaching.
function Licenses.MayHunt(src)
    if not Config.Hunting.requireLicense or not needed(rule.needs.hunting) then return true end
    return Licenses.Has(src, 'hunting')
end

--- Issues the hunting license to a player who is online → 'issued', 'already', or false and why.
--- With source = 'any' the license script gets it; the item is for servers without one.
function Licenses.Issue(src)
    local identifier = FW.GetIdentifier(src)
    if not identifier then return false, 'offline' end
    if Licenses.Has(src, 'hunting') then return 'already' end

    if source ~= 'item' then
        local ok, why = bridge:grantLicense(src, rule.name)
        if ok then return 'issued' end
        if source == 'license' or why ~= 'unsupported' then return false, why or 'refused' end
    end

    if not Inv.Exists(rule.item) then return false, 'no_item' end
    if not Inv.CanCarry(src, rule.item, 1) then return false, 'no_space' end
    local name = FW.GetName(src)
    local metadata = { owner = identifier, registered = name, description = name }
    if not Inv.Add(src, rule.item, 1, metadata) then return false, 'refused' end
    return 'issued'
end

--- Takes the hunting license away: in the license script and the player's own items → 'revoked', 'none', or false
--- and why.
function Licenses.Withdraw(src)
    local identifier = FW.GetIdentifier(src)
    if not identifier then return false, 'offline' end
    local done = false

    if source ~= 'item' and bridge:hasLicense(identifier, rule.name) == true then
        local ok, why = bridge:revokeLicense(src, rule.name)
        if not ok then return false, why or 'refused' end
        done = true
    end

    if source ~= 'license' then
        for _, piece in ipairs(Inv.Pieces(src, rule.item)) do
            local owner = issuedTo(piece)
            if owner == nil or owner == identifier then
                if not Inv.Remove(src, rule.item, piece.count, piece.metadata, piece.slot) then return false, 'refused' end
                done = true
            end
        end
    end
    return done and 'revoked' or 'none'
end

--- Licenses of a player for the NUI, one line per type of Config.Licenses.
function Licenses.Describe(src)
    local identifier = FW.GetIdentifier(src)
    local held = {}
    for _, l in ipairs(identifier and bridge:getLicenses(identifier) or {}) do held[l.type] = l end

    local out = {}
    for licenseType in pairs(Config.Licenses) do
        local l = held[scriptName(licenseType)]
        out[#out + 1] = {
            type      = licenseType,
            label     = Licenses.Label(licenseType),
            has       = Licenses.Has(src, licenseType),
            hint      = Licenses.Hint(licenseType),
            issuedBy  = l and l.issuedByName or nil,
            issuedAt  = l and l.issuedAt or nil,
            expiresAt = l and l.expiresAt or nil,
            soon      = l and l.soon or false,
        }
    end

    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

--- All holders of valid licenses, for the register in the ranger station. Items are not in it: nobody keeps a list.
function Licenses.Register()
    local people, order = {}, {}

    for licenseType in pairs(Config.Licenses) do
        for _, h in ipairs(bridge:getLicenseHolders(scriptName(licenseType)) or {}) do
            local person = people[h.identifier]
            if not person then
                person = { identifier = h.identifier, name = h.name or TE.locale('unknown'), licenses = {} }
                people[h.identifier] = person
                order[#order + 1] = person
            end
            person.licenses[licenseType] = { expires = h.expiresAt, soon = h.soon }
        end
    end

    table.sort(order, function(a, b) return a.name < b.name end)
    return order
end
