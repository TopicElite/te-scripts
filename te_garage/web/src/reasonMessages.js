import { t } from "./hooks/useLocale";

// Texts for reason codes that server callbacks return WITHOUT an
// accompanying 'te_garage:notify' event (rename/fleet*). They match the
// notify_* texts of the Lua side, so messages stay consistent.
const KNOWN = new Set([
  "no_access",
  "no_permission",
  "not_found",
  "not_owner",
  "wrong_type",
  "no_money",
  "no_grade",
  "plate_failed",
  "db_error",
  "bad_input",
  "already_released",
  // Fleet
  "fleet_admin_only",
  "bad_garage",
  "no_fleet_garage",
  "not_fleet",
  "not_stored",
  "is_impounded",
  "bad_job",
  "bad_count",
  "bad_model",
  "unknown_model",
  "plate_range_full",
  "hall_slot_taken",
  "hall_not_inside",
  "hall_too_big",
  "hall_slot_too_small",
  "no_money_job",
  "price_unavailable",
]);

export function reasonMessage(reason) {
  if (reason && KNOWN.has(reason)) return t(`ui_reason_${reason}`);
  return reason || t("ui_reason_unknown");
}
