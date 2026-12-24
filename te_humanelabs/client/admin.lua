-- Counterpart of the point command: the own position in the format of the config (F8 console).

RegisterNetEvent('te_humanelabs:debug:point', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local line = ('vec4(%.2f, %.2f, %.2f, %.1f),'):format(c.x, c.y, c.z, GetEntityHeading(ped))

    print(line)
    Notify(line, 'info')
end)
