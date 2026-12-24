/**
 * Every key Lua writes into the state must pass the filter of the bridge and
 * have a start value: a key missing there is dropped without any message and
 * the display never reacts. The same goes for the keys the displays read.
 */
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { STATE_KEYS } from '../src/store/bridge'
import { hud } from '../src/store/hud'
import { REGISTRY } from '../src/hud/registry'

const files = (dir, ext) => readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
  const path = join(dir, entry.name)
  if (entry.isDirectory()) return files(path, ext)
  return ext.test(entry.name) ? [path] : []
})

/** All first groups of the pattern in these files, as key -> file. */
function collect(paths, pattern) {
  const found = new Map()
  for (const path of paths) {
    for (const match of readFileSync(path, 'utf8').matchAll(pattern)) if (!found.has(match[1])) found.set(match[1], path)
  }
  return found
}

export function run() {
  let failed = 0
  const check = (name, ok) => {
    if (!ok) { failed++; console.error('FAIL ' + name) }
  }

  const initial = hud.get()
  // The build runs in te_hud/web.
  const written = collect(files('../client', /\.lua$/), /\bHud\.(?:set|patch)\(\s*['"](\w+)['"]/g)
  const read = collect(files('src', /\.jsx?$/), /\buseHud(?:Sel)?\(\s*['"](\w+)['"]/g)
  check('keys written by Lua were found', written.size > 20)
  check('keys read by the displays were found', read.size > 20)

  for (const [key, file] of written) {
    check(`'${key}' (${file}) passes the bridge`, STATE_KEYS[key] === true)
    check(`'${key}' (${file}) has a start value`, key in initial)
  }
  for (const [key, file] of read) check(`'${key}' (${file}) has a start value`, key in initial)
  // Displays whose key comes from the registry instead of standing in the call.
  for (const def of REGISTRY) {
    for (const key of [def.stateKey, def.swapKey]) {
      if (key) check(`'${key}' (display ${def.id}) passes the bridge`, STATE_KEYS[key] === true && key in initial)
    }
  }
  for (const key in STATE_KEYS) check(`'${key}' of the bridge has a start value`, key in initial)

  if (failed) console.error('\n' + failed + ' state key check(s) failed.')
  else console.log('State key checks passed.')
  return failed
}
