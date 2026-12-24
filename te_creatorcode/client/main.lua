-- Redeeming in the game: /creatorcode <name>, without a name the input dialog of te_bridge opens (ox_lib or the
-- GTA keyboard). The codes come from the TE Admin Panel (Twitch -> Creator codes) or the commands of server/codes.lua.

local function askName()
    local ok, values = pcall(function()
        return exports.te_bridge:inputDialog(L('title'), { { label = L('prompt'), required = true } })
    end)
    return ok and type(values) == 'table' and values[1] or nil
end

-- English name creatorcode; the language name comes from command.creatorcode, the operator's from Config.commands.
TE.command('creatorcode', {
    localized = L('command.creatorcode'), key = 'command.creatorcode', text = L,
}, function(_, args)
    local name = args[1] and table.concat(args, ' ') or askName()
    if name and name ~= '' then
        TriggerServerEvent('te_creatorcode:redeem', name)
    end
end)
