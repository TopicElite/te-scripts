// Bundles each check file with esbuild (ships with Vite) into one file for
// Node and runs it. The layout model depends on the registry and with it on
// the React components; they never run here but are loaded along. Whatever
// they expect from the browser while loading is provided by the banner.
import { build } from 'esbuild'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

const TESTS = ['layout', 'i18n', 'voice', 'state', 'chat', 'presets', 'overlap', 'datetime']

const dir = mkdtempSync(join(tmpdir(), 'tehud-test-'))

const browser = `
  globalThis.window = globalThis;
  globalThis.innerWidth = 1920; globalThis.innerHeight = 1080;
  globalThis.addEventListener = () => {}; globalThis.removeEventListener = () => {};
  globalThis.requestAnimationFrame = () => 0; globalThis.cancelAnimationFrame = () => {};
  globalThis.document = { documentElement: { classList: { add() {} }, style: {} }, addEventListener() {}, querySelectorAll: () => [], createElement: () => ({ getContext: () => null, style: {} }) };
  globalThis.getComputedStyle = () => ({ getPropertyValue: () => '' });
  globalThis.matchMedia = () => ({ matches: false, addEventListener() {}, addListener() {} });
  globalThis.IntersectionObserver = class { observe() {} unobserve() {} disconnect() {} };
  globalThis.ResizeObserver = class { observe() {} unobserve() {} disconnect() {} };
  globalThis.navigator = globalThis.navigator || {}; globalThis.location = { search: '', hash: '' };
  globalThis.btoa = (s) => Buffer.from(s, 'binary').toString('base64');
  globalThis.atob = (s) => Buffer.from(s, 'base64').toString('binary');
`

try {
  let failed = 0
  for (const name of TESTS) {
    const out = join(dir, name + '.test.cjs')
    await build({
      entryPoints: ['test/' + name + '.test.js'],
      outfile: out,
      bundle: true,
      platform: 'node',
      format: 'cjs',
      jsx: 'automatic',
      logLevel: 'silent',
      loader: { '.css': 'empty', '.woff2': 'empty', '.png': 'empty' },
      banner: { js: browser },
    })
    const mod = await import(pathToFileURL(out).href)
    failed += (mod.default || mod).run()
  }
  process.exitCode = failed ? 1 : 0
} finally {
  rmSync(dir, { recursive: true, force: true })
}
