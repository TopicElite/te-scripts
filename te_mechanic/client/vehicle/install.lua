Install = {}

-- The one place that puts a service onto a vehicle. The preview and the actual
-- fitting both come through here, so what the customer saw in the catalog and
-- what the mechanic bolts on cannot drift apart.
--
-- Services with a 'bridge' are not touched: another resource owns those, and
-- setting them here as well would fight it - see client/bridge/services.lua.

-- The 'motorcycle' wheel type (see WHEEL_TYPES in client/vehicle/variants.lua).
local BIKE_WHEEL_TYPE = 6
local LETTERLESS_WHEEL_TYPES = { [8] = true, [9] = true, [10] = true, [11] = true, [12] = true }

-- The paint type does not belong to the colour but to the slot: it is set
-- separately and stays afterwards. That is why matte also works on a freely
-- mixed colour that has no palette index at all.
local function paintTypeOf(finish)
    if not finish then return nil end

    for _, entry in ipairs(Config.PaintFinishes) do
        if entry.id == finish then return entry.paintType end
    end
    return nil
end

local function applyColor(vehicle, service, value)
    local target = service.target
    local rgb = value and value.rgb
    local index = value and value.color
    local paintType = paintTypeOf(value and value.finish)

    if target == 'primary' then
        -- The order comes from ESX (client/functions.lua,
        -- ESX.Game.SetVehicleProperties) and is NOT arbitrary:
        --
        --   ClearVehicleCustomPrimaryColour
        --   SetVehicleModColor_1(paintType, index, pearl)   <- WITH the index
        --   SetVehicleColours(index, secondary)             <- afterwards
        --
        -- te_garage takes exactly this path when taking a car out, and chameleon
        -- paint comes out right there. Each call on its own has no effect:
        -- 'SetVehicleColours' alone silently drops the index (index 223 set, 12
        -- read back), 'SetVehicleModColor_1' alone sets the slot without the
        -- paint changing.
        --
        -- The pearlescent comes from GetVehicleExtraColours, the way ESX takes it
        -- from the props, not from GetVehicleModColor_1.
        local _, secondary = GetVehicleColours(vehicle)
        local pearl = GetVehicleExtraColours(vehicle)
        local currentType = GetVehicleModColor_1(vehicle)

        --- Which paint type applies.
        ---
        --- If the customer chose a finish, that applies. Otherwise the previous
        --- one stays; whoever only changes the colour keeps his matte.
        ---
        --- The one exception is chameleon paint: it IS a paint type of its own.
        --- It must be set when one comes, and it must go when an ordinary colour
        --- comes; otherwise the new paint carries the chameleon type and looks
        --- wrong.
        local function typeFor(wanted)
            if paintType then return paintType end

            local chameleonType = Config.ChameleonPaintType or 7

            if wanted and Variants.isChameleonIndex(wanted) then return chameleonType end
            if currentType == chameleonType then return 0 end

            return currentType or 0
        end

        if rgb then
            -- Freely mixed: the index is meaningless, ESX sets 0 here.
            SetVehicleModColor_1(vehicle, typeFor(nil), 0, pearl)
            SetVehicleCustomPrimaryColour(vehicle, rgb.r, rgb.g, rgb.b)

            -- Set the pearlescent AGAIN afterwards, with the native it really
            -- belongs to.
            --
            -- Without this, a freely mixed primary colour reset the pearlescent
            -- to 10 on every vehicle whose pearlescent differed, so a paid
            -- pearlescent effect was lost after a custom colour.
            --
            -- The pearlescent is the first EXTRA COLOUR. 'SetVehicleModColor_1'
            -- accepts it as its fourth argument, but together with a freely
            -- mixed primary colour it does not arrive there.
            -- 'SetVehicleExtraColours' is the direct way, and called last it
            -- also survives if one of the calls before resets it. The wheel
            -- colour is read fresh so this call does not change it as well.
            local _, rimColor = GetVehicleExtraColours(vehicle)
            SetVehicleExtraColours(vehicle, pearl, rimColor)

            local after = GetVehicleExtraColours(vehicle)
            if after ~= pearl then
                Log.debug('Custom colour: pearlescent could not be kept '
                    .. '(before %s, set %s, after %s) - ownership %s',
                    tostring(pearl), tostring(pearl), tostring(after),
                    tostring(NetworkHasControlOfEntity(vehicle)))
            else
                Log.debug('Custom colour: pearlescent %s kept', tostring(pearl))
            end
        elseif index then
            ClearVehicleCustomPrimaryColour(vehicle)
            SetVehicleModColor_1(vehicle, typeFor(index), index, pearl)
            SetVehicleColours(vehicle, index, secondary)

            -- Apply the pearlescent once more afterwards, just like in the branch
            -- for the freely mixed colour above.
            --
            -- 'SetVehicleColours' sets both palette indices and drops the extra
            -- colours: after a palette paint job the pearlescent read 10 even
            -- though the vehicle came in with 145.
            --
            -- The wheel colour is read fresh so this call does not change it as
            -- well.
            local _, rimColor = GetVehicleExtraColours(vehicle)
            SetVehicleExtraColours(vehicle, pearl, rimColor)
        end

        return true
    end

    if target == 'secondary' then
        if paintType then
            local _, currentIndex = GetVehicleModColor_2(vehicle)
            SetVehicleModColor_2(vehicle, paintType, currentIndex or 0)
        end

        if rgb then
            SetVehicleCustomSecondaryColour(vehicle, rgb.r, rgb.g, rgb.b)
        elseif index then
            local primary = GetVehicleColours(vehicle)
            ClearVehicleCustomSecondaryColour(vehicle)
            SetVehicleColours(vehicle, primary, index)
        end
        return true
    end

    -- The pearlescent is the FIRST extra colour and sits on the body. The
    -- counterpart to the wheel colour below; the order of the two parameters is
    -- the whole difference.
    if target == 'pearlescent' and index then
        local before, wheelColor = GetVehicleExtraColours(vehicle)
        SetVehicleExtraColours(vehicle, index, wheelColor)

        -- Read back right away so the two possible causes can be told apart: if
        -- the wrong value is already here, the installation did not take effect
        -- (suspected network ownership). If it is right here but still not in the
        -- database, a later step overwrote it; see the custom colour further up.
        local after = GetVehicleExtraColours(vehicle)
        if after ~= index then
            Log.debug('Pearlescent: %s set, %s read back (before %s) '
                .. '- ownership %s', tostring(index), tostring(after),
                tostring(before), tostring(NetworkHasControlOfEntity(vehicle)))
        else
            Log.debug('Pearlescent: extra 1 from %s to %s',
                tostring(before), tostring(index))
        end

        return true
    end

    -- The WHEEL COLOUR is the SECOND extra colour.
    --
    -- 'SetVehicleExtraColours(veh, pearlescent, wheel)': the first sits as the
    -- pearlescent on the BODY, the second on the wheels. Swapping them paints the
    -- car with the wheel colour. So the current pearlescent is read first and
    -- passed back unchanged.
    --
    -- The log lives here and not in the wrapper: the wrapper only sees "it
    -- worked", but the question is WHICH slot changed.
    if target == 'wheel' and index then
        local pearlescent, before = GetVehicleExtraColours(vehicle)
        SetVehicleExtraColours(vehicle, pearlescent, index)

        Log.debug('Wheel colour: extra 2 from %s to %s, pearlescent (extra 1) stays %s',
            tostring(before), tostring(index), tostring(pearlescent))
        return true
    end

    if target == 'interior' and index then
        SetVehicleInteriorColour(vehicle, index)
        return true
    end

    if target == 'dashboard' and index then
        SetVehicleDashboardColour(vehicle, index)
        return true
    end

    -- Switch smoke off instead of colouring it (config: 'removes = true').
    --
    -- BEFORE the branch below, because this service brings no 'rgb' and would
    -- fall through there.
    if target == 'tiresmoke' and service.removes then
        ToggleVehicleMod(vehicle, 20, false)
        return true
    end

    if target == 'tiresmoke' and rgb then
        ToggleVehicleMod(vehicle, 20, true)
        SetVehicleTyreSmokeColor(vehicle, rgb.r, rgb.g, rgb.b)
        return true
    end

    -- Xenon. The index comes from the game's OWN list (0-12), not from the 160
    -- factory colours; see Config.ColorTargets.xenon.
    --
    -- 'SetVehicleHeadlightsColour' and not 'SetVehicleXenonLightColor': the
    -- second name appears in some native lists but does not work here. The
    -- reasoning is explained in more detail in client/vehicle/tuning.lua, and
    -- the old tuning script ended up on the same path.
    if target == 'xenon' and index then
        -- Without the mod slot nothing lights up: xenon is only a colour once it
        -- is installed. In the preview the customer should see what he buys.
        --
        -- 'value.mod == false' comes from the revert (Variants.captureSlot): if
        -- no xenon was installed before, reverting must not install it.
        -- Install.revert switches the slot back afterwards anyway; it is here so
        -- the order does not matter.
        if value.mod ~= false then ToggleVehicleMod(vehicle, 22, true) end

        -- A freely mixed xenon colour sits on top of the index; remove it first,
        -- otherwise the preview shows the old one (see applyXenon in
        -- client/vehicle/tuning.lua).
        ClearVehicleXenonLightsCustomColor(vehicle)
        SetVehicleHeadlightsColour(vehicle, index)
        return true
    end

    -- Underglow. The COLOUR is the service here; which tubes are on is sold by
    -- 'underglow' as its own selection (Variant.Kind.LAYOUT).
    if target == 'neon' and rgb then
        -- Full brightness as in the tuning state (Tuning.neonColor), otherwise
        -- the preview shows a different light from what gets installed.
        local color = Tuning.neonColor(rgb)
        SetVehicleNeonLightsColour(vehicle, color.r, color.g, color.b)

        -- A colour on four switched-off tubes cannot be seen. If none is on yet,
        -- all go on for the preview; otherwise the customer picks a colour and
        -- the car stays dark. If one is already lit, its layout stays untouched.
        local anyOn = false
        for side = 0, 3 do
            if IsVehicleNeonLightEnabled(vehicle, side) then anyOn = true; break end
        end

        if not anyOn then
            for side = 0, 3 do SetVehicleNeonLightEnabled(vehicle, side, true) end
        end

        return true
    end

    return false
end

-- Underglow is not a mod slot but four switches. Which of them are on is a
-- ready-made selection in Config.NeonLayouts.
--- Sets the vehicle extras.
---
--- CAUTION, the second parameter of 'SetVehicleExtra' is DISABLE, not enable:
--- 'false' switches the extra ON. Read the other way round, you install exactly
--- the opposite of what the customer ordered.
---
--- Only extras the model has. 'SetVehicleExtra' on a number the vehicle does
--- not know does nothing, but the catalog does not offer those anyway
--- ('extraVariants' in client/vehicle/variants.lua), and what arrives here has
--- already been checked by the server for shape and range.
local function applyExtras(vehicle, value)
    local extras = type(value.extras) == 'table' and value.extras or nil
    if not extras then return false end

    for key, on in pairs(extras) do
        local id = tonumber(key)

        if id and DoesExtraExist(vehicle, id) then
            SetVehicleExtra(vehicle, id, not on)
        end
    end

    return true
end

local function applyLayout(vehicle, service, value)
    local layouts = Variant.layoutsFor(service)
    local entry = layouts and layouts[(value.index or 0) + 1]
    if not entry then return false end

    -- Plate DESIGN, not the plate text.
    --
    -- 'SetVehicleNumberPlateTextIndex' only colours the plate. The TEXT stays
    -- untouched: it is the vehicle's identifier, garage, keys and trunk hang on
    -- it, and a workshop must not change it.
    --
    -- The index comes from the entry and not from its position in the list,
    -- so the config can be reordered.
    if service.layout == 'plate' then
        if type(entry.index) ~= 'number' then return false end

        SetVehicleNumberPlateTextIndex(vehicle, entry.index)
        return true
    end

    local on = {}
    for _, side in ipairs(entry.sides or {}) do on[side] = true end

    for side = 0, 3 do
        SetVehicleNeonLightEnabled(vehicle, side, on[side] == true)
    end

    return true
end

local function applyMod(vehicle, service, value)
    local kind = Variant.kindOf(service)

    if kind == Variant.Kind.TINT then
        SetVehicleWindowTint(vehicle, value.index)
        return true
    end

    if kind == Variant.Kind.LIVERY then
        -- -1 is "stock": remove the livery via the mod slot. The model's built-in
        -- one stays; it has no "none".
        --
        -- The model livery only on models that have one. Otherwise the car still
        -- remembered the number (GetVehicleLivery returned it), and after removal
        -- ESX read exactly that number as 'modLivery' and set it on slot 48 again
        -- when taking the car out, so the livery was back. That is why removing
        -- also clears the remembered number.
        local native = GetVehicleLiveryCount(vehicle) > 0

        if value.index < 0 then
            SetVehicleMod(vehicle, 48, -1, false)
            if not native then SetVehicleLivery(vehicle, -1) end

            Log.debug('Livery removed: slot 48 %d, model livery %d (own: %s)',
                GetVehicleMod(vehicle, 48), GetVehicleLivery(vehicle), tostring(native))
            return true
        end

        if native then SetVehicleLivery(vehicle, value.index) end
        SetVehicleMod(vehicle, 48, value.index, false)
        return true
    end

    if kind == Variant.Kind.WHEELS then
        -- Only touched when it really changes: switching the wheel type puts the
        -- stock wheel of that category on the car for a moment, and those differ
        -- wildly in size. Clicking through rims of one category should not blink.
        if value.wheelType and GetVehicleWheelType(vehicle) ~= value.wheelType then
            SetVehicleWheelType(vehicle, value.wheelType)
        end

        -- "Stock" comes without a wheel type (WheelOptions.jsx). On a motorcycle
        -- it must still go back to motorcycle, otherwise the car wheel type stays
        -- on the bike.
        if value.wheelType == nil and value.index < 0
            and GetVehicleClass(vehicle) == Classes.BIKE_CLASS
            and GetVehicleWheelType(vehicle) ~= BIKE_WHEEL_TYPE then
            SetVehicleWheelType(vehicle, BIKE_WHEEL_TYPE)
        end

        -- Only the revert brings 'letters' (Variants.captureFor): the tyre
        -- lettering sits on the wheel mod and would otherwise be lost when
        -- setting it again. A catalog selection does not have the field; there it
        -- stays "without lettering" as before.
        SetVehicleMod(vehicle, service.modType, value.index, value.letters == true)
        return true
    end

    SetVehicleMod(vehicle, service.modType, value.index, false)
    return true
end

--- Applies one service. 'value' is what the customer picked, nil for services
--- that have nothing to pick.
local function applyService(vehicle, service, value, units)
    if not service or not vehicle or vehicle == 0 then return false end
    if not DoesEntityExist(vehicle) then return false end
    -- Only when another resource really installs it (see Bridge.handles).
    -- Checking the field alone made this function do nothing for nine
    -- services and report success.
    if Bridge.handles(service) then return true end

    -- A repair is not a part: it puts the vehicle back in one piece. Deformation
    -- has to be cleared separately, SetVehicleFixed leaves dents behind.
    if service.repairs then
        return Repairs.apply(vehicle, 'all')
    end

    -- A single repair: engine, body, dents, window, door, headlight. Without
    -- this branch a repair ran through without ever touching the vehicle: it
    -- has no 'modType', so it fell through to the 'return true' below and
    -- counted as done.
    if service.restores then
        return Repairs.apply(vehicle, service.restores, units)
    end

    SetVehicleModKit(vehicle, 0)

    -- The lettering on the tyre sidewall.
    --
    -- Not a slot of its own but a toggle ON THE WHEEL MOD: the fourth argument
    -- of 'SetVehicleMod' decides it, and the wheel mod itself stays as it is.
    -- That is why it lives here and not with the variants, and why it exists as
    -- a service of its own at all: without it every wheel from the catalog
    -- leaves without lettering.
    if service.tyreLetters ~= nil then
        -- Which service this is, 'service.tyreLetters' says. The ONE exception
        -- is reverting the preview: it brings in 'value.letters' the state the
        -- tyre had BEFORE viewing (Variants.captureFor), and only that goes back
        -- on.
        local on = service.tyreLetters == true
        if type(value) == 'table' and value.letters ~= nil then on = value.letters == true end

        local front = GetVehicleMod(vehicle, 23)
        local rear = GetVehicleMod(vehicle, 24)

        -- The lettering sits on the tyre of a CUSTOM wheel. Stock wheels
        -- (wheel mod -1) have none, and 'SetVehicleMod' with -1 does nothing;
        -- the customer would have paid and seen nothing.
        if front < 0 and rear < 0 then
            Log.debug('Tyre lettering not possible: vehicle has stock wheels')
            return false
        end

        if on and LETTERLESS_WHEEL_TYPES[GetVehicleWheelType(vehicle)] then
            Log.debug('Tyre lettering not possible: wheel type %d has no lettering (wheel %d/%d)',
                GetVehicleWheelType(vehicle), front, rear)
            Notify.error('catalog.no_letters_variant')
            return false
        end

        Log.debug('Tyre lettering %s: wheel %d/%d, variation before %s/%s',
            on and 'on' or 'off', front, rear,
            tostring(GetVehicleModVariation(vehicle, 23)),
            tostring(GetVehicleModVariation(vehicle, 24)))

        -- Set the wheel ANEW, do not just change the flag.
        --
        -- 'SetVehicleMod(veh, 23, 49, true)' on a vehicle that already has wheel
        -- 49 leaves the variation at false: for the game the wheel mod has not
        -- changed, and the flag falls through with it. Only the detour via
        -- 'stock' rebuilds the wheel, and then it counts. The wheel type is
        -- written again before, because the intermediate step would otherwise
        -- pull it to the stock wheel's type (the same path ox_lib takes when
        -- applying properties).
        local wheelType = GetVehicleWheelType(vehicle)

        if front >= 0 then
            SetVehicleMod(vehicle, 23, -1, false)
            SetVehicleWheelType(vehicle, wheelType)
            SetVehicleMod(vehicle, 23, front, on)
        end

        -- Motorcycles carry their rear wheel in a slot of their own.
        if rear >= 0 then
            SetVehicleMod(vehicle, 24, -1, false)
            SetVehicleMod(vehicle, 24, rear, on)
        end

        -- Read back instead of trusted, one frame later: right after setting,
        -- the vehicle still answers with the old state.
        --
        -- CAUTION: 'GetVehicleModVariation' does NOT return a boolean: one
        -- reading can be the NUMBER 1, another 'false'. Checked with '== true',
        -- the lettering is never installed.
        --- Did the lettering take effect?
        ---
        --- Must be asked one frame later; right after setting, the vehicle
        --- still answers with the old state.
        local function landed()
            if not DoesEntityExist(vehicle) then return false end

            local variation = GetVehicleModVariation(vehicle, 23)
            local set = variation ~= nil and variation ~= false and variation ~= 0

            Log.debug('Tyre lettering %s: wheel %d/%d, variation after %s/%s',
                on and 'on' or 'off', front, rear,
                tostring(variation),
                tostring(GetVehicleModVariation(vehicle, 24)))

            return set
        end

        -- Applied but not arrived: not every rim has a lettered version (e.g.
        -- wheel mod 86 reads "variation false/false" afterwards). The step must
        -- fail then, so it is noticed, instead of counting as done while the
        -- customer pays for nothing.
        --
        -- Only from a thread of our own can we wait for the frame and still
        -- return the result. If the call comes from elsewhere (preview, admin
        -- tool), it stays with the warning in the log; a 'Wait' outside a
        -- coroutine would be an error.
        local co, isMain = coroutine.running()

        if co and not isMain then
            Wait(0)

            local set = landed()

            if on and front >= 0 and not set then
                Log.debug('Tyre lettering did not take: wheel mod %d has no lettered version',
                    front)
                Notify.error('catalog.no_letters_variant')
                return false
            end

            return true
        end

        CreateThread(function()
            Wait(0)

            local set = landed()

            if on and front >= 0 and not set then
                Log.debug('Tyre lettering did not take: wheel mod %d has no lettered version',
                    front)
            end
        end)

        return true
    end

    -- Removal from the tuning state. The server reverts the state, the
    -- vehicle here does so immediately: the properties are saved right after
    -- (Persistence.save), and if the light were still on then, ESX would
    -- switch it on again the next time the car is taken out.
    if service.tuning and service.tuning.remove then
        if service.tuning.feature == 'rgb' then
            for side = 0, 3 do SetVehicleNeonLightEnabled(vehicle, side, false) end
        elseif service.tuning.feature == 'xenon' then
            ClearVehicleXenonLightsCustomColor(vehicle)
            SetVehicleHeadlightsColour(vehicle, 255)
            ToggleVehicleMod(vehicle, 22, false)
        end

        return true
    end

    local kind = Variant.kindOf(service)

    if Variant.isColor(kind) then
        return applyColor(vehicle, service, value or {})
    end

    if kind == Variant.Kind.LAYOUT then
        return applyLayout(vehicle, service, type(value) == 'table' and value or {})
    end

    if kind == Variant.Kind.EXTRA then
        return applyExtras(vehicle, type(value) == 'table' and value or {})
    end

    if service.toggle and service.modType then
        ToggleVehicleMod(vehicle, service.modType, true)
        return true
    end

    if service.modType == nil then return true end

    -- A service with a FIXED slot index: the tiers of engine, gearbox,
    -- brakes and armour, plus the turbo. The customer picks nothing there;
    -- the index is on the service itself (Config.Services.performance).
    --
    -- An EXPLICITLY passed selection still takes precedence, and exactly one
    -- place sends one here: the revert ('Install.revert') with the state the
    -- slot had BEFORE viewing, usually '-1' for the stock part
    -- (Variants.captureFor).
    --
    -- If the fixed index always won here, THE REVERT WOULD INSTALL THE TIER
    -- AGAIN: whoever viewed "engine tier 4" in the catalog and deselected it
    -- (or closed the catalog, or had the estimate rejected by the customer)
    -- drove off with tier 4, without an order, without a part from storage
    -- and without paying, while 'Preview.reset' reported success.
    if service.modIndex ~= nil then
        local index = service.modIndex

        if type(value) == 'table' and type(value.index) == 'number' then
            index = value.index
        end

        SetVehicleMod(vehicle, service.modType, index, false)
        return true
    end

    if type(value) ~= 'table' or type(value.index) ~= 'number' then return false end

    return applyMod(vehicle, service, value)
end

--- The same, but with logging.
---
--- As a wrapper and not as a line in each of the eleven branches:
--- 'applyService' has a dozen exits, and the one returning 'false' is the
--- interesting one; then the part is used up and still not fitted. The case a
--- customer reports as "paid and nothing happened".
---
--- This function does not know the 'serviceId' (the service table does not
--- know its own key), so the log names what identifies it: label, mod slot
--- and target.
--- 'units' is the quantity of the step; three windows in one step also
--- repair three windows.
function Install.apply(vehicle, service, value, units)
    local ok = applyService(vehicle, service, value, units)

    if not ok then
        Log.debug('Installation failed: %s (slot %s, target %s, selection %s)',
            tostring(service and service.label), tostring(service and service.modType),
            tostring(service and service.target), Install.describeValue(value))

        -- The only failure path with a reason the mechanic can fix himself:
        -- the lettering sits on the tyre of a custom wheel. Without this
        -- message there was only "installation failed", and nobody thought of
        -- the stock wheels.
        if service and service.tyreLetters ~= nil
            and vehicle and DoesEntityExist(vehicle)
            and GetVehicleMod(vehicle, 23) < 0 and GetVehicleMod(vehicle, 24) < 0 then
            Notify.error('catalog.needs_custom_wheels')
        end
    else
        Log.debug('Installed: %s (selection %s)',
            tostring(service and service.label), Install.describeValue(value))
    end

    return ok
end

--- The customer's selection as one line of text.
---
--- For the log, not for the player: a 'table: 0x...' in the log answers no
--- question at all.
function Install.describeValue(value)
    if value == nil then return 'none' end
    if type(value) ~= 'table' then return tostring(value) end

    local parts = {}

    if value.index ~= nil then parts[#parts + 1] = 'index ' .. tostring(value.index) end
    if value.color ~= nil then parts[#parts + 1] = 'colour ' .. tostring(value.color) end
    if value.finish ~= nil then parts[#parts + 1] = 'finish ' .. tostring(value.finish) end
    if value.wheelType ~= nil then parts[#parts + 1] = 'wheel type ' .. tostring(value.wheelType) end
    if value.letters ~= nil then parts[#parts + 1] = 'lettering ' .. tostring(value.letters) end

    if type(value.rgb) == 'table' then
        parts[#parts + 1] = ('RGB %s/%s/%s'):format(
            tostring(value.rgb.r), tostring(value.rgb.g), tostring(value.rgb.b))
    end

    return #parts > 0 and table.concat(parts, ', ') or 'empty'
end

--- Resets a slot to the state Variants.captureFor read. For everything
--- except a toggle that is the same as installing; only a toggle has an off
--- that Install.apply never sets.
function Install.revert(vehicle, service, captured)
    if not service or type(captured) ~= 'table' then return false end
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end

    if captured.toggle ~= nil and service.modType then
        SetVehicleModKit(vehicle, 0)
        ToggleVehicleMod(vehicle, service.modType, captured.toggle)
        return true
    end

    Install.apply(vehicle, service, captured)

    -- What 'Install.apply' switches on as a side effect, the revert must
    -- switch off again. Restoring the colour alone is not enough: smoke and
    -- xenon are only installed when shown, and for neon all four tubes go on
    -- for the preview if none was lit.
    SetVehicleModKit(vehicle, 0)

    if captured.mod ~= nil then
        -- Pass as a real boolean: 'IsToggleModOn' remembered the state as the
        -- NUMBER 1 (Variants.captureSlot), and a native expecting a bool should
        -- not get a number. ESX does the same conversion by itself for tyre
        -- smoke, but not for xenon; that inconsistency is why we do it here
        -- ourselves.
        local enabled = captured.mod ~= false and captured.mod ~= 0

        if service.target == 'tiresmoke' then
            ToggleVehicleMod(vehicle, 20, enabled)
        elseif service.target == 'xenon' then
            ToggleVehicleMod(vehicle, 22, enabled)
        end
    end

    if service.target == 'neon' and type(captured.sides) == 'table' then
        for side = 0, 3 do
            SetVehicleNeonLightEnabled(vehicle, side, captured.sides[side] == true)
        end
    end

    return true
end

--- Applies a whole selection, used by the catalog preview.
---
--- Via 'applyService' and so WITHOUT logging: the preview runs again on every
--- browse, over the whole selection. That would be dozens of lines per second,
--- and since every client has a budget, they would push out exactly the lines
--- you look at the log for.
function Install.applySelection(vehicle, selection)
    for serviceId, value in pairs(selection or {}) do
        local service = Pricing.findService(serviceId)
        if service then applyService(vehicle, service, value) end
    end
end

local function dropStaleLivery(vehicle)
    if GetVehicleLiveryCount(vehicle) > 0 or GetVehicleMod(vehicle, 48) ~= -1 then return end

    local stale = GetVehicleLivery(vehicle)
    if stale <= 0 then return end

    SetVehicleLivery(vehicle, -1)
    Log.debug('Stale model livery %d on %s dropped (slot 48 is -1)', stale,
        Const.Plate(GetVehicleNumberPlateText(vehicle)) or '?')
end

CreateThread(function()
    while true do
        local vehicle = TE.cache.vehicle
        if vehicle and DoesEntityExist(vehicle) then dropStaleLivery(vehicle) end

        Wait(1000)
    end
end)
