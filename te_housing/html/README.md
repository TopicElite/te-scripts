# te_housing interface

Vue 2 app (`src/`) plus plain scripts and styles (`public/`). The resource loads the
build in `dist/`, which is committed, so the server needs no Node.

## Setup
```
npm ci
```

## Build
```
npm run build
```
Writes `dist/` and copies the licence of the bundled handwriting font next to it
(`postbuild`). Commit the result together with the source change.

## Development server
```
npm run serve
```
Outside FiveM the NUI callbacks have no target; the pages only show what Lua sends.

## Texts
All texts of the interface are in `public/js/i18n/en.js` and `de.js`; `public/js/te-i18n.js`
picks the language from the resource setting `Config.Locale`. Vue templates use `$t('key')`,
the plain scripts `TEI18n.t('key')`. Check that both languages have the same keys and
placeholders and that every used key exists:
```
npm test
```

See the [Vue CLI configuration reference](https://cli.vuejs.org/config/) for `vue.config.js`.
