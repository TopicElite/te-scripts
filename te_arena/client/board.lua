local dui = nil
local ready = false
local TXD, TXN = 'te_arena_board', 'board'
local txd, created = nil, 0
local ORIG_TXD, ORIG_TXN = Config.Assets.boardDictionary, Config.Assets.boardTexture

local function send(payload)
    if dui and ready then SendDuiMessage(dui, json.encode(payload)) end
end

local function pushLobby()
    if Arena.lobby then send({ type = 'lobby', lobby = Arena.lobby }) end
end

-- What the page needs whatever happens next. IsDuiAvailable only says that the browser exists: a message sent before
-- the page listens is lost and nothing reports it, so this goes out several times (the page takes it as often as it comes).
local function greet()
    send({ type = 'theme', theme = TE.uiTheme and TE.uiTheme() or nil })
    send({ type = 'locale', texts = NuiTexts() })
    pushLobby()
end

local GREET_AFTER_MS = { 0, 300, 1000, 3000, 8000 }

local function createBoard()
    if dui then return end
    dui = CreateDui(('nui://%s/html/board.html'):format(GetCurrentResourceName()), 2048, 512)
    CreateThread(function()
        local tries = 0
        while dui and not IsDuiAvailable(dui) and tries < 200 do
            tries = tries + 1
            Wait(50)
        end
        if not dui then return end
        txd = txd or CreateRuntimeTxd(TXD)
        created = created + 1
        TXN = ('board%d'):format(created)
        CreateRuntimeTextureFromDuiHandle(txd, TXN, GetDuiHandle(dui))
        AddReplaceTexture(ORIG_TXD, ORIG_TXN, TXD, TXN)
        ready = true
        local own = dui
        for _, ms in ipairs(GREET_AFTER_MS) do
            SetTimeout(ms, function() if dui == own then greet() end end)
        end
    end)
end

-- The board follows the in-game UI theme of te_bridge (accent, font, logo) like the other NUI pages.
if TE.onUiTheme then
    TE.onUiTheme(function(theme) send({ type = 'theme', theme = theme }) end)
end

local function reapply()
    if not dui or not ready then return end
    RemoveReplaceTexture(ORIG_TXD, ORIG_TXN)
    AddReplaceTexture(ORIG_TXD, ORIG_TXN, TXD, TXN)
end

local function reapplyLater()
    SetTimeout(2500, function()
        reapply()
        greet()
    end)
end

CreateThread(function()
    while true do
        Wait(15000)
        if Arena.inLobby then reapply() end
    end
end)

local function destroyBoard()
    if not dui then return end
    RemoveReplaceTexture(ORIG_TXD, ORIG_TXN)
    DestroyDui(dui)
    dui = nil
    ready = false
end

RegisterNetEvent('te_arena:enter', function() createBoard() end)
RegisterNetEvent('te_arena:exit', function() destroyBoard() end)

RegisterNetEvent('te_arena:lobby', function(state)
    send({ type = 'lobby', lobby = state })
end)

RegisterNetEvent('te_arena:roundStart', function(data)
    send({ type = 'round', round = data.round, rounds = data.rounds, countdown = data.countdown, duration = data.duration })
    reapplyLater()
end)

RegisterNetEvent('te_arena:roundEnd', function(data)
    send({ type = 'roundEnd', winner = data.winner, score = data.score })
    reapplyLater()
end)

RegisterNetEvent('te_arena:matchEnd', function(result)
    send({ type = 'matchEnd', winner = result.winner, score = result.score, mvp = result.mvp })
    reapplyLater()
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then destroyBoard() end
end)
