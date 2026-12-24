-- te_mechanic's tows on the client (client/work/towing.lua): an order handed back is an open one again in the tablet
-- that is still open.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_tow_client_test.lua
-- luacheck: ignore 111 112 113

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local function noop() end
local silent = setmetatable({}, { __index = function() return noop end })
Log, Notify = silent, silent
Config = { Towing = {}, Workshops = {} }
function L(key) return key end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, {
    __sub = function() return setmetatable({}, { __len = function() return 10.0 end }) end }) end
local handlers = {}
function RegisterNetEvent(name, fn) handlers[name] = fn end
AddEventHandler, CreateThread, SetNewWaypoint = noop, noop, noop
function PlayerPedId() return 1 end
function GetEntityCoords() return vector3(0, 0, 0) end
function GetCloudTimeAsInt() return 100 end
local blips = 0
function AddBlipForCoord() blips = blips + 1 return blips end
function DoesBlipExist() return true end
function RemoveBlip() blips = blips - 1 end
SetBlipSprite, SetBlipColour, SetBlipScale, SetBlipAsShortRange = noop, noop, noop, noop
BeginTextCommandSetBlipName, AddTextComponentSubstringPlayerName, EndTextCommandSetBlipName = noop, noop, noop

-- The server with one order; shown = what the open tablet got last.
local order = { plate = "TE 1", coords = { x = 1.0, y = 1.0, z = 1.0 }, requestedAt = 40 }
local accepted, shown = false, nil
TE = { callback = { await = function(name)
    if name == "te_mechanic:acceptTow" then accepted = true return { ok = true, request = order } end
    if name == "te_mechanic:releaseTow" then accepted = false return { ok = true } end
    if name == "te_mechanic:listTows" then return { ok = true, requests = { order }, carrying = accepted and order.plate or nil } end
end } }

dofile("te_mechanic/client/work/towing.lua")
Nui = { refresh = function() shown = { tows = Tow.open(), carrying = Tow.carrying() } end }

handlers["te_mechanic:towRequest"](order)
check(#shown.tows == 1 and blips == 1, "called: a row and a marker")
Tow.accept("TE 1")
check(shown.carrying == "TE 1" and shown.tows[1].mine, "accepted: his own row")
Tow.release()
check(shown.carrying == nil and #shown.tows == 1 and not shown.tows[1].mine, "handed back: listed as open at once")
check(blips == 1, "handed back: one marker again")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
