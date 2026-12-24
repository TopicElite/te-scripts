# Contributing

Thanks for helping with the TE scripts. This file says how to get a change in.

## Before you start

- **Bugs:** open an issue with the bug template and name the resource. Search first; add to an existing issue
  rather than opening a second one.
- **Features and larger changes:** open an issue and describe the idea before you write code.
- **te_bridge, te_staff or the panel:** they live in
  [te-admin-panel](https://github.com/TopicElite/te-admin-panel); issues and pull requests for them go there.
  A resource here that needs something new from te_bridge needs that change in te-admin-panel first.
- **Security problems** never go into an issue: see [SECURITY](SECURITY.md).
- Be kind: the [code of conduct](CODE_OF_CONDUCT.md) applies everywhere in this project.

## License of contributions

The project is licensed under the [GNU Affero General Public License v3.0](LICENSE) or any later version
(`AGPL-3.0-or-later`). By opening a pull request you agree that your contribution is published under the same
license, and you confirm that you have the right to do so (it is your own work, or you may contribute it under
these terms). There is no separate contributor license agreement.

Do not copy code, models, sounds, images or fonts from projects with an incompatible license. Name the source and
license of everything made by others in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES.md) and put its license text next
to the files.

## Making a change

1. Fork the repository and create a branch from `main`.
2. Keep the change focused: one topic, ideally one resource per pull request.
3. **Only through te_bridge.** A resource never talks to a framework (ESX, QBCore, Qbox), an inventory, a target,
   menu, dispatch or voice script directly, and never makes HTTP requests: everything goes through the exports and
   areas of te_bridge ([Bridge interface](https://topicelite.github.io/te-admin-panel/bridge-api/)). If te_bridge
   lacks something, propose it in te-admin-panel.
4. **Listen, don't poll.** A resource should cost less than 0.05 ms per frame while idle. State that has an event
   or a state bag (character, job, needs, money, duty, vehicle and seat, settings in `GlobalState`) goes into a
   cache when it changes; getters read the cache. Polling is only a rare check against a missed event (seconds to
   minutes, never per frame), with a comment naming the event it backs up. A `Wait(0)` loop runs only while
   something really has to be drawn or read every frame (a marker or prompt in reach); points are looked up by
   grid cell and the wait grows with the distance. Never call an export of another resource inside a `Wait(0)`
   loop, and never fetch a framework's core object. Details:
   [performance rules](https://topicelite.github.io/te-admin-panel/bridge-api/#performance-rules-for-scripts).
5. **Settings:** anything an operator may want to change goes into `config/config.default.lua` (or the
   resource's default config), with a comment. Operators copy it to `config/config.lua`; never ship that file.
6. **Texts:** everything a player reads comes from the resource's `locales/` (English and German). If you do not
   speak German, add the English text to both files and say so in the pull request.
7. **Web interfaces with a build step** (`te_garage/web`, `te_mechanic/web`, `te_hud/web`, `te_housing/html`):
   change the sources, run `npm ci && npm run build` in that folder (Node.js 24) and commit the built interface in
   the same commit — releases ship what is in the repository, so server owners need no Node.js. The CI builds every
   interface again and fails when the committed files differ. After a merge conflict in built files, do not edit
   them by hand: build again and commit the result.
8. **Documentation:** update the README of the resource in the same pull request — a new setting, command,
   item or behaviour that is not documented is not done.

### Checks

The CI runs `luacheck` over all resources (`.luacheckrc` in the repository root), a check for text that was
saved with the wrong encoding, `scripts/ci/check-bridge-min.sh` (every resource that uses te_bridge — a `te_bridge`
dependency, a file loaded from `@te_bridge/`, or a call through `exports.te_bridge` — needs
`te_bridge_min 'X.Y.Z'` in its manifest: the oldest te_bridge with every export it calls; raise it when you use a
newer one), `scripts/ci/check-staff-optional.sh` (no resource may require te_staff: no te_staff dependency in a
manifest and no direct `exports.te_staff` call; admin tools register with the te_bridge area `admin` and keep their own
UI and command), `scripts/ci/check-comment-language.mjs` (comments in English, see Code style),
`scripts/ci/check-nui-builds.sh` (each web interface built again in a `node:24` container must equal the committed
build), and the Lua tests in `src/test/lua/` against te_bridge. Locally with Docker and Node.js:

```bash
docker run --rm -v "$PWD":/code -w /code pipelinecomponents/luacheck luacheck .
scripts/ci/check-bridge-min.sh
scripts/ci/check-staff-optional.sh
node scripts/ci/check-comment-language.mjs
scripts/ci/check-nui-builds.sh            # --local uses your own npm instead of Docker
```

The Lua tests need te_bridge next to the resources: unpack `te_bridge-<version>.zip` of a
[te-admin-panel release](https://github.com/TopicElite/te-admin-panel/releases) into the repository root
(only for the tests, do not commit it), then:

```bash
for f in src/test/lua/*_test.lua; do
  docker run --rm -v "$PWD":/code -w /code --entrypoint lua5.3 pipelinecomponents/luacheck "$f"
done
```

### Code style

- English for code, identifiers, comments and commit messages.
- Lua: four spaces, `local` for everything that is not shared between the files of a resource.
- Clear names over comments.
- **Comments in English only, and only where they explain why.** A comment states a pitfall, a reason or a
  contract; it does not retell the code or the history of a change (that is what commit messages are for).
  Language files (`locales/de.lua`, `locales/de.json` …) are the only place for German. The CI checks it
  (`node scripts/ci/check-comment-language.mjs`); German test data goes in `scripts/ci/check-comment-language.allow`.
  The same script warns (without failing) about comments that read like history: dates, version numbers,
  "previously", "used to", "we fixed", "incident" and similar. Rewrite such a comment to the reason that holds now.
- Never commit secrets, real player data or IDs of a real community, not even in tests. Use obvious placeholders.
- **A `ui_page` stays transparent.** The page lies over the whole game while the resource runs, even when it shows
  nothing; an opaque `html` or `body` turns the world black. TE UI keeps `body.te` transparent; give a background
  only to your own panels, or to the browser preview (`is-browser`).

### Commit messages

[Conventional Commits](https://www.conventionalcommits.org/), in English, with the resource as the scope:

```
feat(te_garage): park job vehicles in the job garage only
fix(te_radio): keep the channel after a reconnect
```

Types: `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`. A breaking change gets a `!`
after the type and a `BREAKING CHANGE:` footer.

## Pull requests

- Describe what changes and why, link the issue ("Closes #123") and say how you tested it (framework, inventory,
  which scripts next to it).
- The CI must be green.
- A maintainer reviews the change. Small follow-up commits are fine, they are squashed when merging.
- Each resource is released on its own (tag `<resource>-vX.Y.Z`) and gets a new version only when something in it
  changed since its last release; accepted changes come with its next release. `scripts/ci/resource-versions.sh
  scripts` lists which resources changed since their last tag (the CI shows the same list in the summary of every
  run); a release of a resource that changed without a new version stops, a new version without a change is a
  warning. Between two releases a resource carries its next version with `-SNAPSHOT` (`1.3.0-SNAPSHOT`), so a copy from
  the repository never claims to be a release; te_bridge orders it before the release of that number and offers
  that release as an update. The `version` line of the manifest is set to `X.Y.Z` and committed before the tag —
  the release workflow only checks that it matches the tag, refuses `-SNAPSHOT` tags and never changes a file —
  and set to the next `-SNAPSHOT` after the release. It also stops when `te_bridge_min` is missing or names a
  te_bridge that te-admin-panel has not released yet.
