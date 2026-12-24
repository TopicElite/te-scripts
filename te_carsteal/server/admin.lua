-- Tools for admins, not part of the game. Both commands are restricted: allow them with the ACE
-- command.<English name> (e.g. add_ace group.admin command.carsteal allow), which covers every spelling.
-- The name in the language comes from the locale keys command.carsteal and command.carstealpoint, the operator's
-- own name from Config.Commands.

TE.command('carsteal', { restricted = true }, function(src)
    local lines = {}

    for _, order in ipairs(Orders.All()) do
        lines[#lines + 1] = ('%s [%s] %s, %s, %d min left, tracker %s'):format(
            order.label, order.plate,
            order.src and (GetPlayerName(order.src) or order.src) or 'disconnected',
            order.stage == 'hunt' and 'being searched' or 'on the way',
            math.floor(math.max(0, order.endsAt - os.time()) / 60),
            not order.tracker and 'none' or (order.trackerOut and 'removed' or 'active'))
    end

    local text = #lines > 0 and table.concat(lines, '\n') or 'No running orders.'
    print(('[te_carsteal] status\n%s'):format(text))

    if src > 0 then Notify(src, text, 'info') end
end)

TE.command('carstealpoint', { restricted = true }, function(src)
    if src > 0 then TriggerClientEvent('te_carsteal:debug:point', src) end
end)
