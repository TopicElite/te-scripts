# Security policy

## Reporting a vulnerability

**Do not open a public issue, discussion or pull request for a security problem.**

Report it privately through GitHub:
**Security → Advisories → [Report a vulnerability](https://github.com/TopicElite/te-scripts/security/advisories/new)**.

A problem in te_bridge, te_staff or the TE Admin Panel belongs to their repository:
[report it there](https://github.com/TopicElite/te-admin-panel/security/advisories/new). Not sure which one it is?
Report it here; we move it if needed.

Please include:

- the resource and its version (`version` in its `fxmanifest.lua`), the te_bridge version and your framework
  (ESX, QBCore or Qbox);
- what an attacker can do, and what they need for it (a normal player, a specific job, a modified client, access
  to the server console …);
- steps to reproduce, ideally on a fresh server;
- whether the problem is already public or being exploited.

Never send real secrets, player data or database dumps. If a proof needs data, use test values.

## What happens next

| When | What |
|---|---|
| within 7 days | We confirm that we received the report |
| within 30 days | We assess it and tell you whether and how we fix it |
| with the fix | A release of the resource, a GitHub security advisory and, if you want, credit by name |

We ask you to keep the problem confidential until the fix is released, or for at most 90 days after your report,
whichever comes first. If a fix needs longer, we agree on a date with you.

## Supported versions

Each resource is released on its own. Only its latest release gets security fixes; update to it before you
report.

## Scope

In scope: the resources of this repository, including what a player can trigger from the client (events, NUI
callbacks, commands) that the server does not check.

Out of scope: problems that need server console or `server.cfg` access, settings an operator chose on purpose,
third-party resources the scripts talk to through te_bridge (frameworks, inventories, target, voice …), cheats that
only change what the cheating player sees, and findings of automated scanners without a way to exploit them.
