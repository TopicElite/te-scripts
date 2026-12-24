import { t } from "./hooks/useLocale";

// Shared helpers for both impound views (player and officer).
//
// Both get the same DB fields and have to read them the same way, otherwise
// the management says "Permanent" and the owner sees something else.

/**
 * Truth value of a TINYINT(1) column (`released`, `permanent`, `time_up`,
 * `has_record`). Depending on the version oxmysql delivers 1/0 or a real
 * boolean. A `=== 1` swallows the boolean case.
 */
export function isTrue(value) {
  return value === 1 || value === true || value === "1";
}

/**
 * DATETIME columns arrive, depending on the oxmysql version, as a string
 * "YYYY-MM-DD HH:MM:SS" or as a number of milliseconds. A blind .replace()
 * on a number would tear down the whole tab.
 */
export function formatDate(value) {
  if (value === null || value === undefined || value === "") return "–";

  let d;
  if (typeof value === "number") {
    d = new Date(value);
  } else if (typeof value === "string") {
    // Read as UTC, the way the server writes it (os.date('!...')).
    d = new Date(value.replace(" ", "T") + "Z");
  } else {
    d = new Date(value);
  }

  if (Number.isNaN(d.getTime())) return String(value);

  // Fixed format from the locale (ui_date_format). toLocaleString puts a
  // comma between date and time that only disturbs in the mono column.
  const two = (n) => String(n).padStart(2, "0");
  return t("ui_date_format", {
    day: two(d.getDate()),
    month: two(d.getMonth() + 1),
    year: d.getFullYear(),
    hour: two(d.getHours()),
    minute: two(d.getMinutes()),
  });
}

/**
 * Remaining time in plain text. Deliberately only two units: "1 day 4 h"
 * is grasped faster at a glance than a number down to the second. Only in
 * the last minute do we count seconds.
 */
export function formatDuration(totalSeconds) {
  const s = Math.max(0, Math.floor(Number(totalSeconds) || 0));
  const days = Math.floor(s / 86400);
  const hours = Math.floor((s % 86400) / 3600);
  const minutes = Math.floor((s % 3600) / 60);
  const seconds = s % 60;

  if (days > 0) {
    return t(days === 1 ? "ui_duration_day_hours" : "ui_duration_days_hours", {
      days,
      hours,
    });
  }
  if (hours > 0) return t("ui_duration_hours_minutes", { hours, minutes });
  if (minutes > 0) return t("ui_duration_minutes", { minutes });
  return t("ui_duration_seconds", { seconds });
}

/** Amount of money in the currency and number format of the theme; whole amounts without cents. */
export function formatMoney(value) {
  const n = Number(value || 0);
  return window.TEUI.fmt.money(n, Number.isInteger(n) ? { decimals: 0 } : undefined);
}

/**
 * Release status of an impounded vehicle from the owner's point of view.
 *
 * `secondsLeft` is passed in instead of read from the vehicle, because the
 * tab keeps ticking the server number locally.
 *
 * The order of the cases matches isReleasable in server/impound.lua
 * exactly: release beats "permanent" beats remaining time. If that drifts
 * apart, the UI promises something the server refuses.
 *
 * `tone` is the level of the status chip (TE UI, ch. 05): neutral normally,
 * "warn" for a running period, "alert" for what does not come out without
 * an officer.
 */
export function releaseState(v, secondsLeft, garageId) {
  // No record: another script impounded it. The server releases it at once
  // for the default fee (or the amount that script stored), at any lot of
  // its type - see ImpoundReleaseCheck in server/impound.lua.
  if (!isTrue(v.has_record)) {
    return {
      free: true,
      tag: t("ui_release_no_record_tag"),
      text: t("ui_release_no_record_text"),
    };
  }

  // In a different lot. We show it anyway: "is in Impound Sandy" helps, a
  // vehicle missing without a trace does not. Records without a lot (old
  // data) can be picked up anywhere.
  if (v.impound_garage_id && garageId && v.impound_garage_id !== garageId) {
    const where = v.impound_garage_label || t("ui_release_other_impound");
    return {
      free: false,
      tag: t("ui_release_other_tag"),
      text: t("ui_release_other_text", { where }),
    };
  }
  if (isTrue(v.released)) {
    return {
      free: true,
      tag: t("ui_release_released_tag"),
      text: t("ui_release_released_text"),
    };
  }
  if (isTrue(v.permanent)) {
    return {
      free: false,
      tag: t("ui_release_permanent_tag"),
      tone: "alert",
      text: t("ui_release_permanent_text"),
    };
  }
  if (secondsLeft <= 0) {
    return {
      free: true,
      tag: t("ui_release_ready_tag"),
      text: t("ui_release_ready_text"),
    };
  }
  const duration = formatDuration(secondsLeft);
  return {
    free: false,
    tag: t("ui_release_waiting_tag", { duration }),
    tone: "warn",
    text: t("ui_release_waiting_text", { duration }),
  };
}
