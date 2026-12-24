-- Settings with their defaults. Copy only the lines you change into a config.lua next to this file (it
-- returns a table as well); te_bridge merges it in key by key.
--
-- Prices themselves are not set here: they live in the database (te_economy_item, te_economy_category; how to
-- change them: README.md). Scripts report their start values with Seed.

return {
    -- Language of the console command name: "en" or "de" (the English name /economy always works as well).
    locale = "en",

    -- Names of the chat commands (economy). Every command answers to its English name and to the name of
    -- the language. Here, keyed by the English name, a name of your own replaces the name of the language:
    -- { economy = "x" }, per language { economy = { de = "x" } }; false turns a command off; _english = false drops
    -- the English names. ACE (command.<English name>) and key bindings stay on the English name.
    commands = {},

    -- The menu is also an admin tool of te_bridge: /teadmin lists it, and te_staff shows it in its Staff Center while
    -- it runs. The ACE command.economy always opens it. staffRight lets a te_staff right count as well while te_staff
    -- runs: the name of an IC right ("changemoney") or "*" for the panel's group with all IC rights; false = only the ACE.
    staffRight = false,

    -- Money flow statistics (te_economy_flow_hourly, te_economy_char_daily) from the bookings te_bridge sees
    -- (area "banking": QBCore money events, a banking script that reports, or te_bridge's own money exports).
    flowEnabled = true,
    -- Days they are kept; 0 = never delete.
    flowKeepDays = 30,
}
