# te_banking

A bank for ESX, QBCore and Qbox: personal, shared and business accounts with account numbers, a statement with
filters and search, transfers (also to players who are offline), invoices with automatic collection, standing
orders, ATMs with card and PIN, a credit score and garnishment for a justice job. Everything outside of the
resource goes through te_bridge; the window uses the shared TE UI of te_bridge and follows its theme.

The personal account **is** the framework's bank money: te_banking never keeps a second balance for it, so every
other script that pays by bank keeps working and shows up in the statement.

## Requirements
- te_bridge 1.2.0 or newer, oxmysql
- a target script known to te_bridge (ox_target, qb-target …); without one te_bridge shows a prompt
- optional: an inventory known to te_bridge, when ATMs need a bank card (`atm.cardRequired`)

## Install

```cfg
ensure oxmysql
ensure te_bridge
ensure te_banking
```

Tables are created at the first start (`te_banking_*`). Settings: copy the lines you change from
`config/config.default.lua` into a `config/config.lua` next to it, same layout. With `atm.cardRequired = true` add
the item named in `atm.cardItem` (default `bank_card`) to your inventory: `install/items/` has it for ox_inventory
(`ox_inventory.lua`, also Qbox and ESX with ox_inventory), QBCore (`qbcore.lua`) and ESX (`esx.sql`).

te_banking is the provider of the te_bridge areas `banking`, `society` and `billing` while it runs (setting
`auto`). Phone apps, job scripts and shops that use these areas then book into te_banking. If you name another
society script in te_bridge (`society = "qb-management"` …), the business money stays there and te_banking reads
and books it through te_bridge.

Run one bank window per server. If another bank script with its own counters runs (qb-banking, Renewed-Banking,
okokBanking, esx_banking … list `foreignBanks` in the config), te_banking warns at start, because players would get two
windows at the same branch. Stop the other script, or keep it and empty `settings.branches` and `settings.atm.models`
so only its window opens. te_bridge can still use it for the areas `banking`/`society` if you name it there.

## In the game
- **Branches** (map blip, a bank employee behind the counter): face the employee for the full bank window. Without
  employees (`settings.teller.enabled = false`, or a branch without `teller`) a target point at counter height opens it.
- **ATMs** (target on the ATM props): the same window after the PIN, when `atm.pinRequired`.
- Every new character gets an account number and a first PIN, shown once after joining; afterwards only its hash is
  stored, a forgotten PIN is set anew at a branch.
- Tabs: overview with balance chart, statement (filters, search, copy as text), transfer (pick a player
  nearby or type an account number), invoices, standing orders, settings (own account number, PIN, bank card,
  shared account members) and garnishment (only for `garnish.job` from `garnish.grade`).

## Settings in short
| Key | Meaning |
|---|---|
| `settings.fees.*` | fee of a service, below 0 locks it |
| `settings.priceSource` | `'auto'` (default): the price catalogue behind te_bridge's area `prices` wins (te_economy when it runs, keys `te_banking:<key>`), the fees above apply without one; `'config'`: only the fees above; `'bridge'`: only the catalogue, a missing price locks the service. With `'auto'` and `'bridge'` the fees go to the catalogue as starting values for missing keys |
| `settings.branches`, `settings.atm` | where the bank is reachable; per branch `coords` (customer spot, blip, reach check) and `teller` (employee position and heading) |
| `settings.atm.locations` | optional list of ATM positions; the server cannot see ATM props, so with a list an ATM opens only within 3 m of one of them (empty = only the player's distance to the named position is checked) |
| `settings.teller` | employees on/off, ped model, idle scenario |
| `settings.business` | lowest grade (or `'boss'`) per right and job: `view`, `deposit`, `withdraw`, `invoice`, `payInvoices`. `invoice` alone shows neither balance nor statement, only the invoices the player sent. `without`: jobs that are no business (default `unemployed`) |
| `settings.invoices` | locked jobs (no decline), recall grade, automatic collection (after the due day, server time, and at least `autoCollectMinDays` days after sending, default 1); `missingDueDays` for invoices of other scripts without a due date (`0` = they have none: never overdue, collected, penalised or garnished) |
| `settings.sharedAccountsPerPlayer`, `sharedAccountsCountMemberships` | limit of shared accounts; `true` counts memberships as well (an invitation over the limit is refused), `false` only opened accounts |
| `settings.garnish` | `enabled = false` hides the tab |
| `settings.reasons`, `settings.reasonFallback` | readable text for bookings of other scripts (resource or reason → text); a bare technical id shows `reasonFallback` (empty = the translated "Other booking"); the statement then hides the resource, the id stays in the log (`ExternalBooking`) |
| `settings.blip` | sprite, colour, scale, own group in the map legend (`category`, `categoryId`), blip name per branch or the bank name (`name`) |
| `settings.score` | points per event and the grade limits — all free to choose, see below |
| `pin.maxFailures`, `pin.lockMinutes` | wrong PINs before the card locks and for how long; the keypad shows the minutes left |

Everything under `settings` comes from the file. With the TE Admin Panel the block also shows as JSON on *FiveM config →
Live configuration*; a revision published there is laid over the file, without a restart.

The credit score starts mild: a point or two per deposit, transfer, standing order or salary and -10 per overdue
day. A stricter profile, if your players should feel it more:

```lua
settings = { score = {
    start = 500, deposit = 2, transfer = 5, invoicePaid = 10, standingOrder = 5, salary = 5, overduePerDay = -25,
    grades = { { grade = 'A+', min = 950 }, { grade = 'A', min = 850 }, { grade = 'B', min = 700 },
        { grade = 'C', min = 600 }, { grade = 'D', min = 450 }, { grade = 'E', min = 300 }, { grade = 'F', min = 0 } },
} },
```

## For other scripts
Client exports: `IsOpen()`, `OpenBank()` (opens the window at a branch in reach, or anywhere once the server called
`AllowClientOpen(src, seconds)` for this player; the check always runs on the server).
`Branches()` returns a copy of the branches in use (`{ { id, label, coords, teller, radius } }`, `coords` = where the
customer stands). `Tellers()` returns the employees standing now (`{ [branch id] = { entity, x, y, z, h } }`), `TellerPed(branchId)`
one of them; the local client event `te_banking:tellers(list)` follows every rebuild (an empty list when there are
none). Put your own target options on such a ped with te_bridge `addTargetEntity` instead of a second ped
(te_transport does).

Server exports (all amounts whole numbers): `GetIban(ref)`, `GetJobIban(job)`, `GetBalance(ref)`,
`AddMoney(ref, amount, reason)`, `RemoveMoney(ref, amount, reason)`, `Transfer(from, to, amount, reason)` →
`{ ok, error }`, `AddBusinessMoney(job, amount)`, `RemoveBusinessMoney(job, amount)`, `GetBusinessMoney(job)`,
`CreateInvoice(data)`, `CollectInvoice(id)`, `RecordBooking(data)` (a reason for a bank change your script just
made), `ReportSalary(src, amount, job)`, `CheckPin(src, pin)`, `SetPin(src, pin)`, `OpenBank(src)`, `AllowClientOpen(src, seconds)`, `IsBankOpen(src)`.
A `ref` is a server id, `job:<name>`, a character id or an account number (a character id wins). `CreateInvoice` takes `due`
as an epoch within the due day or `"YYYY-MM-DD"`. Client: `IsOpen()`.

Prefer the te_bridge exports (`bankTransfer`, `addSocietyMoney`, `createInvoice` …) where they fit: your script
then works with any bank.

## Console
`te_banking collect <invoice id>` collects one invoice now; `te_banking testlog` sends a test entry through the
te_bridge log.

## Data
`te_banking_accounts`, `_members`, `_bookings`, `_invoices`, `_orders`, `_credit_queue` (money for owners who were
offline, paid at their next login), `_garnish_queue` (only when te_bridge cannot take money from an offline
character; with te_bridge 1.2.0 standing orders, collection and garnishment debit offline owners directly). All references use the account id, so a changed account
number keeps statement and invoices attached.
