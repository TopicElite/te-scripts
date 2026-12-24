// Calls a NUI callback of the resource.
//
// The answer arrives as Lua sends it with cb(...): true, false, a table or a text
// stay unchanged. If the call fails (no network, error status, no readable JSON
// answer), the promise resolves to null. It never rejects; callers only check for
// a truthy value.
export function fetchNui(eventName, data = {}) {
  const resourceName = window.GetParentResourceName
    ? window.GetParentResourceName()
    : "te_housing";

  return fetch(`https://${resourceName}/${eventName}`, {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=UTF-8" },
    body: JSON.stringify(data),
  })
    .then((response) => (response.ok ? response.json() : null))
    .catch(() => null);
}

// Money in the currency and number format of the theme (TEUI.fmt, te-ui/te-ui.js); whole amounts without cents.
export function formatMoney(amount) {
  const value = Number(amount) || 0;
  const opts = Number.isInteger(value) ? { decimals: 0 } : {};
  if (window.TEUI) return window.TEUI.fmt.money(value, opts);
  const locale = window.TEI18n ? window.TEI18n.locale() : "en-US";
  const digits = Number.isInteger(value) ? 0 : 2;
  return new Intl.NumberFormat(locale, {
    style: "currency", currency: "USD", minimumFractionDigits: digits, maximumFractionDigits: digits,
  }).format(value);
}

export function formatTime(time) {
  const minutes = Math.floor(time / 60);
  const seconds = time % 60;
  return `${minutes}:${seconds < 10 ? '0' : ''}${seconds}`;
}

export function DebugMe(msg) {
  console.log(msg);
}

export function OpenWebsite(link) {
  if (!link) return;

  return window.invokeNative("openUrl", link);
}

// Order and separators from the text common.ui_date_format (DD, MM, YYYY), ISO when it is missing.
export function formatDay(date) {
  const pad = (n) => String(n).padStart(2, "0");
  const pattern = window.TEI18n ? window.TEI18n.t("common.ui_date_format") : "YYYY-MM-DD";
  const format = pattern && pattern !== "common.ui_date_format" ? pattern : "YYYY-MM-DD";

  return format
    .replace("YYYY", String(date.getFullYear()))
    .replace("MM", pad(date.getMonth() + 1))
    .replace("DD", pad(date.getDate()));
}

export function GetCurrentDate() {
  return formatDay(new Date());
}
