-- Which GTA displays te_hud hides (te_hud/client/modules/frame.lua) outside of FiveM: the money of the game only while
-- te_hud shows money itself.
-- Start from the repository root: lua5.3 src/test/lua/tehud_components_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    print((ok and "ok   " or "FAILED: ") .. what)
end

local frame, hidden
Config = { Disabled = {} }
Hud = {}
GetHashKey = function(name) return name end
CreateThread = function(fn) frame = fn end
PlayerId, PlayerPedId, GetGameTimer = function() return 1 end, function() return 1 end, function() return 10000 end
IsPedArmed, IsPlayerFreeAiming = function() return false end, function() return false end
HideHudComponentThisFrame = function(id) hidden[id] = true end
Wait = function() error("one frame", 0) end

dofile("te_hud/client/modules/frame.lua")

local function drawFrame()
    hidden = {}
    pcall(frame)
    return hidden
end

local function money(set) return set[3] and set[4] and set[13] and true or false end
local function anyMoney(set) return (set[3] or set[4] or set[13]) and true or false end
local function others(set) return set[6] and set[7] and set[8] and set[9] and true or false end

check(money(drawFrame()) and others(hidden), "default: cash, MP cash, cash change and the names are hidden")
Hud.setForeignHud("qb-hud")
check(not anyMoney(drawFrame()) and others(hidden), "foreign HUD: the money of the game is left to it")
Hud.setForeignHud(nil)
check(money(drawFrame()), "foreign HUD stopped: hidden again")

local function set(list)
    local out = {}
    for _, id in ipairs(list) do out[id] = true end
    return out
end
check(not anyMoney(set(Hud.hiddenComponents({ cash = true, bank = true }, nil))), "server without money cards: GTA shows its own")
check(money(set(Hud.hiddenComponents({ cash = true }, nil))), "one card left: still hidden")
check(set(Hud.hiddenComponents({}, nil))[2] and not set(Hud.hiddenComponents({ weapon = true }, nil))[2]
    and not set(Hud.hiddenComponents({}, "qb-hud"))[2], "ammo counter of the game: hidden while te_hud has its weapon card")

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
