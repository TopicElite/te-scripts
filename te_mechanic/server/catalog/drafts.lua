Drafts = {}

local MAX_PER_PLAYER = 10
local CODE_LENGTH = 8
local CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'

local function randomCode()
    local characters = {}

    for index = 1, CODE_LENGTH do
        local position = math.random(#CODE_ALPHABET)
        characters[index] = CODE_ALPHABET:sub(position, position)
    end

    return table.concat(characters)
end

local function uniqueCode()
    for _ = 1, 10 do
        local code = randomCode()
        local taken = MySQL.single.await('SELECT 1 AS ok FROM te_mechanic_drafts WHERE code = ?', { code })
        if not taken then return code end
    end
    return nil
end

-- Drafts written before the catalog knew about variants hold a plain list of
-- service ids. Those stay readable: a missing value simply means "no choice was
-- made", which is what the old catalog offered anyway.
local function decodeDraft(encoded)
    local ok, stored = pcall(json.decode, encoded)
    if not ok or type(stored) ~= 'table' then return nil end

    if stored.services then
        return stored.services, stored.values or {}
    end
    return stored, {}
end

function Drafts.list(identifier)
    local rows = MySQL.query.await([[
        SELECT id, code, label, services, created_at
        FROM te_mechanic_drafts WHERE owner = ? ORDER BY created_at DESC
    ]], { identifier }) or {}

    local drafts = {}

    for _, row in ipairs(rows) do
        local services, values = decodeDraft(row.services)
        if services then
            drafts[#drafts + 1] = {
                id       = row.id,
                code     = row.code,
                label    = row.label,
                services = services,
                values   = values,
            }
        end
    end

    return drafts
end

function Drafts.save(identifier, label, services, values)
    local existing = MySQL.scalar.await(
        'SELECT COUNT(*) FROM te_mechanic_drafts WHERE owner = ?', { identifier }) or 0

    if existing >= MAX_PER_PLAYER then
        MySQL.update([[
            DELETE FROM te_mechanic_drafts WHERE owner = ?
            ORDER BY created_at ASC LIMIT 1
        ]], { identifier })
    end

    local code = uniqueCode()
    if not code then return nil end

    local payload = json.encode({ services = services, values = values or {} })

    local id = MySQL.insert.await([[
        INSERT INTO te_mechanic_drafts (owner, code, label, services) VALUES (?, ?, ?, ?)
    ]], { identifier, code, label, payload })

    return id and { id = id, code = code, label = label } or nil
end

function Drafts.byCode(code)
    local row = MySQL.single.await(
        'SELECT services FROM te_mechanic_drafts WHERE code = ?', { code })
    if not row then return nil end

    return decodeDraft(row.services)
end

--- Gives one of your own drafts a new name. Returns whether such a draft
--- existed - other people's and deleted ones do not count.
function Drafts.rename(identifier, draftId, label)
    local changed = MySQL.update.await(
        'UPDATE te_mechanic_drafts SET label = ? WHERE id = ? AND owner = ?',
        { label, draftId, identifier })

    return (changed or 0) > 0
end

function Drafts.remove(identifier, draftId)
    MySQL.update('DELETE FROM te_mechanic_drafts WHERE id = ? AND owner = ?', { draftId, identifier })
end
