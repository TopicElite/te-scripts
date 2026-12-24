-- Species protection. Default from Config.Animals, changes of the rangers lie in the
-- KVP of the resource and survive restarts.

Protection = {}

local KVP = 'protection'

-- species -> { protected = bool, by = name, at = os.time() }
local state = {}

local function save()
    SetResourceKvp(KVP, json.encode(state))
end

local function restore()
    local raw = GetResourceKvpString(KVP)
    local saved = raw and json.decode(raw) or {}

    for id, species in pairs(Config.Animals) do
        local entry = type(saved[id]) == 'table' and saved[id] or nil

        if entry and type(entry.protected) == 'boolean' then
            state[id] = entry
        else
            state[id] = { protected = species.protected == true }
        end
    end
end

function Protection.IsProtected(speciesId)
    local entry = state[speciesId]
    return entry and entry.protected == true or false
end

function Protection.Get(speciesId)
    return state[speciesId]
end

function Protection.Set(src, speciesId, protected)
    local species = Config.Animals[speciesId]
    if not species then return false end

    state[speciesId] = { protected = protected == true, by = FW.GetName(src), at = os.time() }
    save()

    Log.Event('ProtectionChanged', 'info', src, { animal = species.label, species = speciesId, protected = protected == true })
    return true
end

restore()
