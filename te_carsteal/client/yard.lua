-- Yard: marker on the ground, [E] to present the vehicle, inspection in the UI.

-- Stronger than the hints of te_garage: a yard next to a garage is where this car has to go now.
local PROMPT = { priority = 20 }

local function hidePrompt()
    TE.prompt.hide('yard')
end

--- Condition of the own vehicle, only as a fallback for the server.
local function claimed()
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh == 0 then return nil end
    return { body = GetVehicleBodyHealth(veh), engine = GetVehicleEngineHealth(veh) }
end

local function present()
    local answer = TE.callback.await('te_carsteal:yard:present', claimed())
    if not answer or not answer.ok then return NotifyReason(answer) end

    Nui.Open('yard', answer)
end

Nui.Handle('yard:accept', function()
    local answer = TE.callback.await('te_carsteal:yard:accept', claimed())
    if answer and answer.ok then
        Nui.Close()
        Notify(answer.message, 'success')
    end
    return answer
end)

CreateThread(function()
    while true do
        local wait = 1500
        local o = MyOrder

        if o and o.stage == 'taken' and o.yard then
            local ped = PlayerPedId()
            local here = vec3(o.yard.x, o.yard.y, o.yard.z)
            local distance = #(GetEntityCoords(ped) - here)

            if distance < 60.0 then
                wait = 0
                local size = Config.Inspection.radius * 2.0
                DrawMarker(1, here.x, here.y, here.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    size, size, 0.6, 240, 241, 239, 70, false, false, 2, false, nil, nil, false)

                local veh = GetVehiclePedIsIn(ped, false)
                local driving = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped
                    and NetworkGetNetworkIdFromEntity(veh) == o.netId

                if driving and distance <= Config.Inspection.radius and not Nui.view then
                    if TE.prompt.show('yard', L('yard_prompt'), PROMPT) and IsControlJustReleased(0, 38) then
                        hidePrompt()
                        present()
                    end
                else
                    hidePrompt()
                end
            else
                hidePrompt()
            end
        else
            hidePrompt()
        end

        Wait(wait)
    end
end)
