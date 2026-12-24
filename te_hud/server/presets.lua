--- The presets and the default layout for every player: the presets te_hud ships, changed by config.lua (Presets,
--- Default) and by the block 'layouts' of the te_bridge config channel (panel or an admin in game). Data rules in
--- server/layouts.lua.
--- Clients get the merged state by event (no GlobalState: the list can be large), with a flag whether they may
--- change it.

local BLOCK = 'layouts'
local encode = json.encode

-- Log levels follow the te_bridge rule: warn only when an admin has to act (te_bridge prints it to the console),
-- info goes to the log script only. Without te_bridge a warning still reaches the console.
local function log(level, event, message)
    local ok = pcall(function() exports.te_bridge:log(event, level, nil, { message = message }) end)
    if not ok and (level == 'warn' or level == 'error') then print(('^3[te_hud] %s^7'):format(message)) end
end

local file, problems = Layouts.cleanSource(Config.Presets, Config.Default, encode)
for _, problem in ipairs(select(2, Layouts.merge(file, nil))) do problems[#problems + 1] = problem end
for _, problem in ipairs(problems) do
    log('warn', 'PresetConfigInvalid', ('config Presets/Default: %s'):format(problem))
end

local channel = nil      -- { presets, default } from the config channel, nil = nothing published
local revision = 0
local hasChannel = TE.onConfig ~= nil and TE.publishConfig ~= nil

local function store()
    return Layouts.store(Config.PresetStore, revision, hasChannel)
end

-- Id of the preset editor as an admin tool of te_bridge (area admin).
local TOOL = 'presets'

-- TE.admin.allowed also lets the staff right count that te_bridge accepts for the tool (PresetStaffRight while
-- te_staff runs).
local function isAdmin(src)
    if not Config.PresetAce or Config.PresetAce == '' then return false end
    if TE.admin then return TE.admin.allowed(src, TOOL, Config.PresetAce) end
    return TE.aceAllowed(src, Config.PresetAce)
end

if TE.admin and Config.PresetAce and Config.PresetAce ~= '' then
    local staffRight = Config.PresetStaffRight
    TE.admin.register({
        id = TOOL,
        label = { en = 'HUD presets', de = 'HUD-Vorlagen' },
        description = { en = 'Presets and the default layout for every player', de = 'Vorlagen und Standard-Layout für alle Spieler' },
        icon = 'desktop',
        ace = Config.PresetAce,
        staffRight = type(staffRight) == 'string' and staffRight ~= '' and staffRight or nil,
        open = { export = 'OpenSettings' },
    })
end

-- A layer as the channel stores it: only the difference to the layers below.
local function toChannelData(source)
    local presets = {}
    for i, entry in ipairs(source.presets) do
        presets[i] = { id = entry.id, label = entry.label, layout = entry.layout, hidden = entry.hidden or nil }
    end
    return { presets = presets, default = source.default or nil }
end

local function stateFor(src, merged)
    return {
        presets = merged.presets, default = merged.default,
        admin = isAdmin(src), store = store(),
    }
end

local function send(src)
    TriggerClientEvent('te_hud:presets', src, stateFor(src, (Layouts.merge(file, channel))))
end

local function broadcast()
    local merged = Layouts.merge(file, channel)
    for _, id in ipairs(GetPlayers()) do
        TriggerClientEvent('te_hud:presets', tonumber(id), stateFor(id, merged))
    end
end

RegisterNetEvent('te_hud:server:presets', function()
    send(source)
end)

if hasChannel then
    CreateThread(function()
        TE.publishFileConfig(BLOCK, toChannelData(file))
    end)
    TE.onConfig(BLOCK, function(data, rev)
        local left
        if data == nil then
            channel, revision = nil, 0
        else
            if type(data) ~= 'table' then return false, 'not a JSON object' end
            local clean, found = Layouts.cleanSource(data.presets, data.default, encode)
            for _, problem in ipairs(select(2, Layouts.merge(file, clean))) do found[#found + 1] = problem end
            if #found > 0 then
                log('warn', 'PresetChannelInvalid', ('config channel %s revision %s: %s'):format(BLOCK, tostring(rev),
                    table.concat(found, '; ')))
            end
            channel, revision, left = clean, tonumber(rev) or 0, found
        end
        broadcast()
        return true, left
    end)
end

-- ---------------------------------------------------------------------------
-- Admin actions from the layout editor
-- ---------------------------------------------------------------------------

local busy = {}
local OPS = { save = true, update = true, default = true, delete = true, reset = true }

local function reply(src, ok, message, extra)
    local result = { ok = ok, message = message }
    for k, v in pairs(extra or {}) do result[k] = v end
    TriggerClientEvent('te_hud:presetResult', src, result)
end

RegisterNetEvent('te_hud:server:preset', function(op, body)
    local src = source
    local now = GetGameTimer()
    if busy[src] and now - busy[src] < 2000 then return reply(src, false, 'busy') end
    busy[src] = now
    if not isAdmin(src) then return reply(src, false, 'notAllowed') end
    if type(body) ~= 'table' or not OPS[op] then return reply(src, false, 'invalid') end

    local args = { label = body.label, id = body.id, default = body.default }
    if type(body.layout) == 'string' then
        if #body.layout > Layouts.MAX_LAYOUT_BYTES then return reply(src, false, 'invalid') end
        local ok, decoded = pcall(json.decode, body.layout)
        if not ok then return reply(src, false, 'invalid') end
        args.layout = decoded
    end
    local author = ('%s (%d)'):format(GetPlayerName(src) or '?', src)

    CreateThread(function()
        if store() == 'channel' then
            local base = channel or { presets = {}, default = false }
            local nextState, code, id = Layouts.apply(base, op, args, encode, { file })
            if not nextState then return reply(src, false, code) end
            local published, problem = TE.publishConfig(BLOCK, toChannelData(nextState), author)
            if not published then
                log('warn', 'PresetPublishFailed', ('presets: config channel refused the change of %s: %s'):format(author,
                    tostring(problem)))
                return reply(src, false, 'failed')
            end
            log('info', 'PresetChanged', ('presets: %s by %s (config channel revision %d)'):format(code, author, published))
            reply(src, true, code, { id = id })
            return
        end

        local nextState, code, id = Layouts.apply(file, op, args, encode, {})
        if not nextState then return reply(src, false, code) end
        file = nextState
        broadcast()
        local snippet = Layouts.snippet(file)
        log('info', 'PresetChanged', ('presets: %s by %s (until the next restart, config.lua lines in the console)')
            :format(code, author))
        -- The lines are the answer the admin asked for, not a log entry: they belong in the console in full.
        print(('[te_hud] presets: %s by %s. Until the next restart only; to keep it, replace Presets and Default in'
            .. ' te_hud/config/config.lua with:\n%s'):format(code, author, snippet))
        reply(src, true, code, { id = id, snippet = snippet })
    end)
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)
