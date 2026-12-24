-- Counterpart of the admin point command: the own position in the format of the lists in config/.

RegisterNetEvent('te_carsteal:debug:point', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local line = ('vec4(%.2f, %.2f, %.2f, %.1f),'):format(c.x, c.y, c.z, GetEntityHeading(ped))

    print(line)
    CopyToClipboard(line)
    Notify(line .. '\n' .. L('copied'), 'info')
end)
