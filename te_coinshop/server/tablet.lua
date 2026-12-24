-- The shop as an app in te_tablet (optional): registered when te_tablet runs and Config.tabletApp is on.

local function register()
    if not Config.tabletApp or GetResourceState('te_tablet') ~= 'started' then return end
    pcall(function()
        exports.te_tablet:RegisterApp({
            id = 'coinshop',
            name = L('app_name'),
            title = (Config.brand and Config.brand.name ~= '' and Config.brand.name) or L('app_name'),
            icon = 'coin',
            color = { '#ffd37a', '#b97d14', '#2a1600' },
            type = 'launch',
            launch = 'Open',
            category = L('app_category'),
            summary = L('app_summary'),
            description = L('app_description'),
        })
    end)
end

AddEventHandler('te_tablet:ready', register)
AddEventHandler('te_coinshop:ready', register)
CreateThread(register)
