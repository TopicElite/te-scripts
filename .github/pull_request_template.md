## What and why

<!-- What does this change, and which problem does it solve? Link the issue: "Closes #123". -->

## How it was tested

<!-- Framework (ESX, QBCore, Qbox), inventory and other scripts next to it, te_bridge version. -->

## Checklist

- [ ] Commit messages follow Conventional Commits, in English, scope = resource
- [ ] Framework, inventory and other scripts only through te_bridge
- [ ] No polling where an event or a state bag exists, no export call inside a `Wait(0)` loop
- [ ] Built web interface committed together with its sources (if one changed)
- [ ] README of the resource updated
- [ ] No secrets, real player data or real Discord IDs in code, tests or screenshots
- [ ] I agree that this contribution is published under the AGPL-3.0 (see CONTRIBUTING.md)
