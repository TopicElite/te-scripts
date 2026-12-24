-- Settings with their defaults. Copy only the lines you change into a config.lua next to this file (it
-- returns a table as well); te_bridge merges it in key by key, a list replaces the default list as a whole.
--
-- Codes, tiers and the item/vehicle/coin rewards are edited in the TE Admin Panel (Twitch -> Creator codes,
-- module "creator-codes"). Without the panel, codes come from the console commands creatorcode_add,
-- creatorcode_remove and creatorcode_list, rewards from seedRewards below. The money of a tier comes from te_economy.

return {
    -- Language of the texts in the game: "en" or "de".
    locale = "en",

    -- Names of the chat commands creatorcode (redeem a code: /creatorcode <name>, without a name an input dialog
    -- opens) and creatorstats (a creator's own statistics), and of the restricted commands creatorcode_add,
    -- creatorcode_remove, creatorcode_list (console and ACE command.<English name>). Every command answers to its English name and to the
    -- name of the language. Here, keyed by the English name, a name of your own replaces the name of the language:
    -- { creatorcode = "code" }, per language { creatorcode = { de = "code" } }; false turns a command off;
    -- _english = false drops the English names.
    commands = {},

    -- A code can only be redeemed below this play time in hours (players new to the server). 0 = no limit.
    -- QBCore/Qbox keep no play time of their own: without a script that writes the metadata "playtime"
    -- the limit cannot be checked and redeeming is allowed.
    maxPlaytimeHours = 20,

    -- How often a code can be redeemed: "account" = once per player (Rockstar license), however many characters they
    -- make; "character" = once per character, so a player with several characters gets the rewards several times.
    redeemPer = "account",

    -- Only characters that finished immigration may redeem. Needs an immigration script that tells te_bridge
    -- (provider with isAdmitted, or immigrationStarted while waiting); unknown = refused.
    requireImmigration = false,

    -- Garage a reward vehicle is parked in (name as your garage script stores it). Empty = a
    -- public garage of the garage script, when te_bridge can list them.
    garage = "",

    -- Money per tier (1 to 3 = creator tier in the panel), for the redeeming player and for the creator. Only
    -- the start value for te_economy (keys event.creatorcode.tier<N>_player / _creator): the amount paid is the
    -- one in the economy catalogue. Without te_economy these amounts are paid. account: cash | bank | black.
    tiers = {
        [1] = {
            player  = { money = { enabled = true, account = "bank", amount = 15000 } },
            creator = { money = { enabled = true, account = "bank", amount = 7500 } },
        },
        [2] = {
            player  = { money = { enabled = true, account = "bank", amount = 20000 } },
            creator = { money = { enabled = true, account = "bank", amount = 12500 } },
        },
        [3] = {
            player  = { money = { enabled = true, account = "bank", amount = 30000 } },
            creator = { money = { enabled = true, account = "bank", amount = 20000 } },
        },
    },

    -- Fills te_creatorcode_rewards ONCE, when the table is created at the first start; after that only the
    -- table (edited in the panel) counts. kind: "item" (name, amount), "vehicle" (name = model), "coins"
    -- (amount, paid through te_coinshop). An item name may be a list: the first one your inventory knows is taken
    -- (ox_inventory and ESX call it water, QBCore water_bottle). The console warns at the start about unknown items.
    seedRewards = {
        [1] = { player = { { kind = "item", name = { "water", "water_bottle" }, amount = 5 } }, creator = {} },
        [2] = { player = { { kind = "item", name = { "water", "water_bottle" }, amount = 10 } }, creator = {} },
        [3] = { player = { { kind = "item", name = { "water", "water_bottle" }, amount = 15 } }, creator = {} },
    },
}
