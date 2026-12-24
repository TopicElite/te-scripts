-- Defaults of every setting. Do not change this file, every update replaces it: put the lines you change into
-- config.lua next to it, same layout, e.g.
--
--   return {
--       settings = { fees = { sharedAccount = 2500 } },
--   }
--
-- Both files are plain data. Everything under `settings` can later be published live from the panel (a published
-- revision replaces these values until it is rolled back); the keys outside `settings` stay file-only because a
-- change breaks stored data or belongs to the operator alone.

return {
    -- Language of the texts in the game and in the bank window: 'en' or 'de' (locales/<lang>.json).
    locale = 'en',

    -- Console command names: keyed by the English name, a name of your own replaces the name of the language.
    -- false turns a command off.
    commands = {},

    -- Account numbers. Changing a prefix or the length later leaves existing numbers as they are.
    iban = {
        personalPrefix = 'TE',  -- personal accounts: prefix + random letters/digits
        sharedPrefix = 'TS',    -- shared accounts
        businessPrefix = 'TB',  -- business accounts: prefix + job name, upper case
        randomLength = 8,       -- random part of a personal account number
        customMin = 6,          -- a number the player chooses: at least / at most this many characters
        customMax = 20,
    },

    pin = {
        default = '0000',       -- never accepted as a chosen PIN
        maxFailures = 3,        -- wrong PINs in a row before the card is locked
        lockMinutes = 10,
    },

    -- Currency sign in messages; the bank window formats amounts with the currency of the UI theme (te_bridge).
    currency = '$',

    -- Distance in metres within which the player picker offers people, checked again on the server.
    pickerRange = 5.0,

    -- Seconds between two money actions of the same player (deposit, withdraw, transfer, invoice, order).
    actionCooldown = 2,

    -- Highest amount of one booking from a player action.
    maxAmount = 10000000,

    -- Bank scripts that open a bank window of their own at the branches and ATMs. When one of them runs, te_banking
    -- warns at start: players would get two windows at the same counter. It still works; stop the other script, or
    -- empty settings.branches and settings.atm.models. The te_bridge areas banking/society may keep using it.
    foreignBanks = { 'qb-banking', 'qbx_banking', 'Renewed-Banking', 'okokBanking', 'esx_banking', 'ps-banking',
        'snipe-banking', 'fd_banking', 'tgg-banking' },

    settings = {
        -- Shown in the head of the bank window.
        bankName = 'Bank',

        -- Fees of the services. A fee below 0 locks the service.
        -- priceSource = 'auto': a price catalogue behind te_bridge (area "prices", te_economy when it runs) wins, the
        -- fees below apply when there is none or it has no price. 'config': only the fees below. 'bridge': only the
        -- catalogue (export getPrice('te_banking:<key>')), a missing price there locks the service.
        -- With 'auto' and 'bridge' the fees below go to the catalogue at every start as starting values for keys it does
        -- not have yet; it keeps what it has.
        priceSource = 'auto',
        fees = {
            sharedAccount = 1500,
            ibanChange = 5000,
            pinChange = 250,
            card = 100,
        },

        -- Branches: a map blip each and a bank employee behind the counter whom players face to open the bank.
        -- coords = where the customer stands (blip, and the server's reach check: radius + 3 m); teller = the employee
        -- (x, y, z = the floor or standing height, the ped is put on the floor found below; h = heading towards the
        -- customer). Without teller, or with teller.enabled = false below, a target point at counter height stands at
        -- coords instead. radius = reach of the target.
        branches = {
            { id = 'legion',   label = 'Legion Square',    coords = { x = 149.9,   y = -1040.5, z = 29.4 },
                teller = { x = 149.46,   y = -1042.09, z = 29.37,  h = 340.0 }, radius = 2.0 },
            { id = 'hawick',   label = 'Hawick Avenue',    coords = { x = 314.2,   y = -278.6,  z = 54.2 },
                teller = { x = 313.18,   y = -280.21,  z = 54.16,  h = 343.8 }, radius = 2.0 },
            { id = 'burton',   label = 'Burton',           coords = { x = -351.5,  y = -49.5,   z = 49.0 },
                teller = { x = -351.23,  y = -51.28,   z = 49.04,  h = 341.7 }, radius = 2.0 },
            { id = 'rockford', label = 'Rockford Hills',   coords = { x = -1213.0, y = -330.0,  z = 37.8 },
                teller = { x = -1212.64, y = -332.28,  z = 37.78,  h = 26.9 },  radius = 2.0 },
            { id = 'ocean',    label = 'Great Ocean Hwy',  coords = { x = -2962.6, y = 482.6,   z = 15.7 },
                teller = { x = -2961.19, y = 482.12,   z = 15.70,  h = 90.5 },  radius = 2.0 },
            { id = 'route68',  label = 'Route 68',         coords = { x = 1175.0,  y = 2706.6,  z = 38.1 },
                teller = { x = 1175.50,  y = 2708.29,  z = 38.09,  h = 180.9 }, radius = 2.0 },
            { id = 'pacific',  label = 'Pacific Standard', coords = { x = 241.7,   y = 225.0,   z = 106.3 },
                teller = { x = 241.44,   y = 227.19,   z = 106.29, h = 170.0 }, radius = 2.0 },
            { id = 'paleto',   label = 'Paleto Bay',       coords = { x = -112.2,  y = 6469.3,  z = 31.6 },
                teller = { x = -111.71,  y = 6470.70,  z = 31.63,  h = 136.4 }, radius = 2.0 },
        },
        -- The bank employees: enabled = false leaves target points only; ped model and an idle scenario ('' = none).
        teller = { enabled = true, model = 'ig_bankman', scenario = 'PROP_HUMAN_STAND_IMPATIENT' },
        -- category = name of the branches' own group in the map legend (categoryId 10–133, free for custom groups;
        -- pick another one if a script of yours uses it), name = 'branch' (each blip shows its branch) or 'bank'.
        blip = { sprite = 108, colour = 2, scale = 0.7, category = 'Banks', categoryId = 11, name = 'branch' },

        atm = {
            models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' },
            range = 1.5,
            cardRequired = false,
            cardItem = 'bank_card',
            pinRequired = true,
            -- ATM props belong to the map, so the server cannot see where one stands: it only checks the player against
            -- the position the client names. With a list here an ATM opens only within 3 m of one of its positions:
            -- { { x = 147.4, y = -1035.8, z = 29.3 }, … }. Empty = no such check.
            locations = {},
        },

        sharedAccountsPerPlayer = 2,
        -- true: every shared account counts against the limit, as owner or member (an invitation is refused when
        -- the invited player is at the limit); false: only the accounts a player opened.
        sharedAccountsCountMemberships = true,

        -- Credit score per account, 0 to 1000.
        score = {
            start = 500,
            deposit = 1,               -- per deposit, at most once per depositCooldown minutes and account
            depositCooldown = 60,
            transfer = 1,
            invoicePaid = 5,
            standingOrder = 2,
            salary = 2,                -- per salary of at least salaryMin
            salaryMin = 500,
            overduePerDay = -10,       -- per invoice and day it is overdue
            -- lowest score of each grade, from the top
            grades = {
                { grade = 'A+', min = 900 }, { grade = 'A', min = 800 }, { grade = 'B', min = 650 },
                { grade = 'C', min = 500 }, { grade = 'D', min = 350 }, { grade = 'E', min = 200 },
                { grade = 'F', min = 0 },
            },
        },

        -- Business accounts: who may do what, per job. A value is the lowest grade, or 'boss'. `default` counts for
        -- every job without an entry of its own. deposit, withdraw and payInvoices include view; invoice does not:
        -- who only has invoice sends invoices of the job and sees the ones they sent, not balance and statement.
        business = {
            default = { view = 'boss', deposit = 'boss', withdraw = 'boss', invoice = 0, payInvoices = 'boss' },
            without = { 'unemployed' }, -- jobs that are no business: nobody gets an account for them
            jobs = {
                -- police = { view = 3, deposit = 0, withdraw = 'boss', invoice = 0, payInvoices = 'boss' },
            },
        },

        invoices = {
            maxDays = 90,              -- latest due date
            missingDueDays = 0,        -- invoices of other scripts without a due date: 0 = they have none (never
                                       -- overdue, collected, penalised or garnished), N = due in N days
            historyDays = 30,          -- invoices older than this (and settled) are not listed
            lockedJobs = { 'police', 'ambulance' },      -- invoices of these jobs cannot be declined
            recallGrade = { police = 2, ambulance = 2 }, -- lowest grade that recalls open invoices of the job
            autoCollectJobs = { 'police', 'ambulance' }, -- overdue invoices of these jobs are collected
            autoCollectMinutes = 30,                     -- how often due invoices are checked
            autoCollectMinDays = 1,    -- days a debtor has at least before an invoice is collected, whatever its due
                                       -- date (an invoice is due at the end of its day, server time)
            legacyDays = 14,           -- only invoices younger than this many days are collected automatically
        },

        standingOrders = {
            maxFailures = 3,           -- missed runs (not enough money) before the order pauses
            checkMinutes = 10,
        },

        garnish = {
            enabled = true,
            job = 'doj',
            grade = 2,
            protected = 1000,          -- default amount left to the debtor in mode "partial"
        },

        -- Statement text for such a booking whose reason is only a technical id (one word, not in reasons);
        -- '' = the translated text of the locale (booking_other).
        reasonFallback = '',
        -- Readable reasons for bookings that do not come from te_banking: resource or reason → text.
        reasons = {
            ['qb-core'] = 'Bank',
            es_extended = 'Bank',
        },
    },
}
