import de from "@locales/de.json";
import en from "@locales/en.json";

// Texts of the UI: the ui_* keys of locales/<lang>.json (the Lua side uses
// the other keys of the same files). The language comes from Config.Locale
// before the first render (main.jsx); missing keys fall back to English.
const dictionaries = { de, en };
const fallback = "en";

let language = fallback;

export function setLanguage(next) {
  if (dictionaries[next]) language = next;
}

export function getLanguage() {
  return language;
}

// BCP 47 tag for toLocaleString / localeCompare.
export function getLocaleTag() {
  return language === "de" ? "de-DE" : "en-US";
}

function lookup(key) {
  return dictionaries[language]?.[key] ?? dictionaries[fallback]?.[key] ?? null;
}

// Placeholders are written as {name} so a translator can move them around
// without touching argument order.
function fill(text, values) {
  if (!values) return text;
  return text.replace(/\{(\w+)\}/g, (match, name) =>
    values[name] !== undefined ? String(values[name]) : match,
  );
}

export function t(key, values) {
  const text = lookup(key);
  if (text === null) return key;
  return fill(text, values);
}

export function useLocale() {
  return { t, setLanguage, language };
}
