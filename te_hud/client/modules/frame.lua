--- What the game asks for again every frame: hiding GTA displays and the own crosshair.
---
--- HideHudComponentThisFrame only holds for the current frame, so the ONE loop with Wait(0) in the HUD runs
--- here. Per frame: at most eight hide calls and one check whether the player aims. The UI draws the crosshair; it only
--- gets the change "aiming / not aiming" (action 'aim', NUI-CONTRACT.md).
---
--- WHY AN OWN CROSSHAIR AT ALL: the GTA crosshair turns red as soon as it points at a player - even behind
--- bushes. That makes it possible to find hidden players. The own one always looks the same.
--- Do NOT use ReplaceHudColourWithRgba on slot 118/119 or SetRelationshipBetweenGroups(PLAYER, PLAYER): neither
--- keeps the crosshair from turning red, and the second breaks riding along in occupied vehicles.

local HIDDEN = {
    6,  -- vehicle name
    7,  -- area name
    8,  -- vehicle class
    9,  -- street name
}

local AMMO = 2   -- weapon and ammo counter; te_hud has its own weapon card

-- Only a safeguard: the game draws these once a script sets its cash stats or calls its wallet natives. The
-- frameworks do not; the GTA-looking amounts on a money change on QBCore are qb-hud's own page.
local MONEY = {
    3,   -- cash
    4,   -- MP cash
    13,  -- cash change (+/- amount)
}

--- Which GTA displays are hidden. The money ones only while te_hud shows money itself: not next to another HUD
--- (Config.ForeignHuds), and not when the server took both cards out (Config.Disabled 'cash' and 'bank'), so it keeps
--- the display of the game; the same for the ammo counter and 'weapon'. A player who only hides the cards for himself does not want to see any.
---@param disabled table  Config.Disabled as a set
---@param foreignHud string|nil  name of the running foreign HUD
function Hud.hiddenComponents(disabled, foreignHud)
    local list = {}
    for i = 1, #HIDDEN do list[i] = HIDDEN[i] end
    if not foreignHud and not disabled.weapon then list[#list + 1] = AMMO end
    if not foreignHud and not (disabled.cash and disabled.bank) then
        for i = 1, #MONEY do list[#list + 1] = MONEY[i] end
    end
    return list
end

local hidden = Hud.hiddenComponents(Config.Disabled, nil)

--- Called by minimap.lua, which watches the foreign HUDs.
function Hud.setForeignHud(name)
    hidden = Hud.hiddenComponents(Config.Disabled, name)
end

local RETICLE = 14

-- Real scopes: then GTA shows its scope image and there is no crosshair to cover. Red dot and reflex sights do
-- not magnify and stay covered.
local SCOPES = {}
for _, name in ipairs({
    'COMPONENT_AT_SCOPE_MACRO', 'COMPONENT_AT_SCOPE_MACRO_02',
    'COMPONENT_AT_SCOPE_SMALL', 'COMPONENT_AT_SCOPE_SMALL_02',
    'COMPONENT_AT_SCOPE_MEDIUM', 'COMPONENT_AT_SCOPE_LARGE',
    'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM', 'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM_MK2',
    'COMPONENT_AT_SCOPE_MAX', 'COMPONENT_AT_SCOPE_NV', 'COMPONENT_AT_SCOPE_THERMAL',
}) do
    SCOPES[#SCOPES + 1] = GetHashKey(name)
end

-- For weapons missing above. Low, so normal aiming does not pass as a scope.
local SCOPE_FOV = 20.0

-- GTA keeps colouring its crosshair towards red internally even while hidden. Otherwise the value would show
-- briefly in the frame in which the hiding ends.
local GRACE_MS = 350

-- The scope check costs eleven natives. It runs when raising the weapon and after that at most this often.
local SCOPE_RECHECK_MS = 1000

local FIRE_HOLD_MS = 1000

local aiming     = false   -- state the UI has
local holding    = false   -- aiming right now (also with a scope)
local lastAimAt  = -GRACE_MS
local lastFireAt = -FIRE_HOLD_MS
local scoped     = false
local scopeAt    = 0

local function hasScope(ped)
    local weapon = GetSelectedPedWeapon(ped)
    for i = 1, #SCOPES do
        if HasPedGotWeaponComponent(ped, weapon, SCOPES[i]) then return true end
    end
    return false
end

local function setAim(on)
    if aiming == on then return end
    aiming = on
    -- Directly instead of through Hud.set: its 50 ms of collecting would be visible when raising the weapon.
    if Hud.ready then SendNUIMessage({ action = 'aim', on = on }) end
end

CreateThread(function()
    local playerId = PlayerId()

    while true do
        for i = 1, #hidden do
            HideHudComponentThisFrame(hidden[i])
        end

        local now = GetGameTimer()
        local ped = PlayerPedId()
        local armed = IsPedArmed(ped, 4)

        if armed and (IsPedShooting(ped) or IsControlPressed(0, 24)) then
            lastFireAt = now
        end

        if IsPlayerFreeAiming(playerId) then
            if not holding or now - scopeAt > SCOPE_RECHECK_MS then
                holding = true
                scopeAt = now
                scoped = hasScope(ped)
            end

            if scoped or GetGameplayCamFov() < SCOPE_FOV then
                setAim(false)
            else
                lastAimAt = now
                HideHudComponentThisFrame(RETICLE)
                setAim(true)
            end
        elseif armed and now - lastFireAt <= FIRE_HOLD_MS then
            holding = false
            lastAimAt = now
            HideHudComponentThisFrame(RETICLE)
            setAim(true)
        else
            holding = false
            if armed or now - lastAimAt <= GRACE_MS then HideHudComponentThisFrame(RETICLE) end
            setAim(false)
        end

        Wait(0)
    end
end)
