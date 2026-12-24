// Checks the interface texts: both languages have the same keys and the same {placeholders},
// and every key the code asks for exists. Run with `npm test`.
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const LANGUAGES = ["en", "de"];

// The dictionaries are plain browser scripts; run them against a fake window.
const sandbox = { window: {} };
vm.createContext(sandbox);
for (const language of LANGUAGES) {
    vm.runInContext(readFileSync(join(root, "public/js/i18n", language + ".js"), "utf8"), sandbox);
}
const texts = sandbox.window.TE_I18N_TEXTS;

const problems = [];
const placeholders = (text) => [...String(text).matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort().join(",");

for (const language of LANGUAGES) {
    if (!texts[language]) problems.push(`missing dictionary: ${language}`);
}

const base = texts.en || {};
for (const language of LANGUAGES.filter((l) => l !== "en")) {
    const other = texts[language] || {};
    for (const key of Object.keys(base)) {
        if (!(key in other)) problems.push(`${language}: missing key ${key}`);
        else if (placeholders(base[key]) !== placeholders(other[key])) {
            problems.push(`${language}: placeholders of ${key} differ (en: ${placeholders(base[key])}, ${language}: ${placeholders(other[key])})`);
        }
    }
    for (const key of Object.keys(other)) {
        if (!(key in base)) problems.push(`${language}: key ${key} is not in en`);
    }
    for (const [key, value] of Object.entries(other)) {
        if (typeof value !== "string" || value === "") problems.push(`${language}: empty text for ${key}`);
    }
}

// Every literal key passed to $t()/t() in the app and the plain scripts must exist.
const sources = [
    ...readdirSync(join(root, "src")).filter((f) => /\.(vue|js)$/.test(f)).map((f) => join(root, "src", f)),
    ...readdirSync(join(root, "public/js")).filter((f) => f.endsWith(".js")).map((f) => join(root, "public/js", f)),
];
const used = new Set();
for (const file of sources) {
    const source = readFileSync(file, "utf8");
    for (const match of source.matchAll(/(?:\$t|\bt)\(\s*['"]([\w.]+)['"]/g)) {
        used.add(match[1]);
        if (!(match[1] in base)) problems.push(`${file.slice(root.length + 1)}: unknown key ${match[1]}`);
    }
}

// Keys handed over indirectly (tables of keys in Housing.vue) are listed there as strings.
const housing = readFileSync(join(root, "src/Housing.vue"), "utf8");
for (const match of housing.matchAll(/["']((?:member|upkeep)\.(?:rank|plant)_\w+)["']/g)) {
    used.add(match[1]);
    if (!(match[1] in base)) problems.push(`src/Housing.vue: unknown key ${match[1]}`);
}

for (const key of Object.keys(base)) {
    if (!used.has(key)) problems.push(`unused key ${key}`);
}

if (problems.length) {
    console.error(problems.join("\n"));
    console.error(`\n${problems.length} problem(s)`);
    process.exit(1);
}

console.log(`i18n ok: ${Object.keys(base).length} keys in ${LANGUAGES.join(", ")}, ${used.size} used`);
