import { useEffect, useState } from "react";
import { fetchNui, useNuiEvent } from "../hooks/useNui";
import { useEntered } from "../hooks/useTe";
import Select from "./Select";
import { t } from "../hooks/useLocale";
import { formatMoney } from "../impound";

/** "1.2 km" / "340 m": the distance only serves as a rough orientation. */
function formatDistance(meters) {
  if (typeof meters !== "number" || !Number.isFinite(meters)) return null;
  // Substitute value from Lua for "garage without coordinates": do not show.
  if (meters >= 999999) return null;
  if (meters >= 1000)
    return `${window.TEUI.fmt.number(meters / 1000, { decimals: 1 })} km`;
  return `${Math.round(meters)} m`;
}

/**
 * The location list as an array.
 *
 * A Lua table only arrives in the NUI as a JSON array if its indices start
 * at 1 without gaps, otherwise it becomes an object and `.map` would run
 * into nothing. Handle both.
 */
function impoundList(payload) {
  const raw = payload?.impounds;
  if (Array.isArray(raw)) return raw;
  if (raw && typeof raw === "object") return Object.values(raw);
  return [];
}

function Dialog({ payload, onDone }) {
  const entered = useEntered();
  const [reason, setReason] = useState("");
  const [days, setDays] = useState(1);
  const [hours, setHours] = useState(0);
  const [minutes, setMinutes] = useState(0);
  const [permanent, setPermanent] = useState(false);
  const [fee, setFee] = useState("");
  // The list arrives sorted by distance: the first entry is the nearest
  // lot and so the right preselection.
  const [garageId, setGarageId] = useState(impoundList(payload)[0]?.id || "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function cancel() {
    await fetchNui("impoundCancel", {});
    onDone();
  }

  useEffect(() => {
    function onKey(e) {
      if (e.key === "Escape") cancel();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  const impounds = impoundList(payload);
  const minLen = payload.reasonMinLen || 5;
  const maxDays = payload.maxDays || 365;
  const reasonLen = reason.trim().length;
  const reasonOk = reasonLen >= minLen;

  const num = (v) => Math.max(0, Math.floor(Number(v) || 0));
  const totalMinutes = num(days) * 1440 + num(hours) * 60 + num(minutes);
  const maxMinutes = maxDays * 1440;
  const durationOk =
    permanent || (totalMinutes > 0 && totalMinutes <= maxMinutes);

  // A readable summary of the three fields, so nobody has to work out what
  // "0 days 36 hours" means.
  function durationText() {
    if (permanent) return t("ui_impound_permanent_note");
    if (totalMinutes <= 0) return t("ui_impound_duration_missing");
    if (totalMinutes > maxMinutes)
      return t("ui_impound_duration_over", { max: maxDays, days: Math.floor(totalMinutes / 1440) });
    const d = Math.floor(totalMinutes / 1440);
    const h = Math.floor((totalMinutes % 1440) / 60);
    const m = totalMinutes % 60;
    const parts = [];
    if (d) parts.push(t(d === 1 ? "ui_unit_day" : "ui_unit_days", { count: d }));
    if (h) parts.push(t(h === 1 ? "ui_unit_hour" : "ui_unit_hours", { count: h }));
    if (m) parts.push(t(m === 1 ? "ui_unit_minute" : "ui_unit_minutes", { count: m }));
    return t("ui_impound_free_in", { duration: parts.join(", ") });
  }

  async function confirm() {
    if (!reasonOk) {
      setError(t("ui_impound_reason_short", { min: minLen, length: reasonLen }));
      return;
    }
    if (!durationOk) {
      setError(
        totalMinutes <= 0
          ? t("ui_impound_duration_missing")
          : t("ui_impound_duration_max", { max: maxDays }),
      );
      return;
    }
    const trimmedFee = fee.trim();
    if (
      trimmedFee !== "" &&
      (Number.isNaN(Number(trimmedFee)) || Number(trimmedFee) < 0)
    ) {
      setError(t("ui_impound_fee_invalid"));
      return;
    }
    setBusy(true);
    await fetchNui("impoundConfirm", {
      plate: payload.plate,
      garageId,
      reason: reason.trim(),
      days: permanent ? 0 : num(days),
      hours: permanent ? 0 : num(hours),
      minutes: permanent ? 0 : num(minutes),
      permanent,
      fee: trimmedFee === "" ? null : Number(trimmedFee),
    });
    setBusy(false);
    // Close locally, even if Lua refuses ('no_pending') and so sends no
    // closeImpound: otherwise the dialog would stand there without focus.
    onDone();
  }

  const fields = [
    { key: "d", label: t("ui_field_days"), value: days, set: setDays, max: maxDays },
    { key: "h", label: t("ui_field_hours"), value: hours, set: setHours, max: 23 },
    { key: "m", label: t("ui_field_minutes"), value: minutes, set: setMinutes, max: 59 },
  ];

  return (
    <div className="garage-modal">
      <div className={`te-scrim te-enter ${entered ? "te-enter--in" : ""}`}>
        <div
          className={`te-modal te-modal--impound te-enter ${entered ? "te-enter--in" : ""}`}
          role="dialog"
          aria-modal="true"
          aria-labelledby="impound-title"
        >
          <div className="te-modal__head">
            <h2 className="te-h3" id="impound-title">
              {t("ui_impound_title")}
            </h2>
            <div className="te-modal__desc">
              {t("ui_col_plate")} <span className="te-plate">{payload.plate}</span>
            </div>
          </div>

          <div className="te-modal__body garage-form">
            <div className="garage-form__group">
              <span className="te-label">{t("ui_field_reason")}</span>
              <label className={`te-field te-field--area ${error && !reasonOk ? "te-field--invalid" : ""}`}>
                <textarea
                  rows={3}
                  autoFocus
                  maxLength={255}
                  value={reason}
                  aria-label={t("ui_field_reason")}
                  placeholder={t("ui_impound_reason_placeholder")}
                  onChange={(e) => {
                    setReason(e.target.value);
                    setError("");
                  }}
                />
              </label>
            </div>

            <div className="garage-form__group">
              <span className="te-label">{t("ui_impound_location")}</span>
              {impounds.length === 0 ? (
                // Without a location impounding still works (the server then
                // takes the first matching lot), but the officer should see
                // that something is missing here.
                <div className="garage-note garage-note--bad">
                  {t("ui_impound_no_locations")}
                </div>
              ) : (
                <Select
                  label={t("ui_impound_location")}
                  value={garageId}
                  onChange={setGarageId}
                  options={impounds.map((g, i) => {
                    const dist = formatDistance(g.distance);
                    return {
                      value: g.id,
                      label: `${g.label}${dist ? `, ${dist}` : ""}${i === 0 ? ` ${t("ui_impound_nearest")}` : ""}`,
                    };
                  })}
                />
              )}
            </div>

            <div className="garage-form__group">
              <span className="te-label">{t("ui_field_duration")}</span>
              <div className="te-segment" role="group" aria-label={t("ui_impound_kind")}>
                <button
                  type="button"
                  aria-pressed={!permanent}
                  className={!permanent ? "is-active" : ""}
                  onClick={() => {
                    setPermanent(false);
                    setError("");
                  }}
                >
                  {t("ui_impound_temporary")}
                </button>
                <button
                  type="button"
                  aria-pressed={permanent}
                  className={permanent ? "is-active" : ""}
                  onClick={() => {
                    setPermanent(true);
                    setError("");
                  }}
                >
                  {t("ui_release_permanent_tag")}
                </button>
              </div>
              {!permanent && (
                <div className="garage-form__trio">
                  {fields.map((f) => (
                    <div className="garage-form__group" key={f.key}>
                      <span className="te-label">{f.label}</span>
                      <label className="te-field te-field--num">
                        <input
                          type="number"
                          min="0"
                          max={f.max}
                          aria-label={f.label}
                          value={f.value}
                          onChange={(e) => {
                            f.set(e.target.value);
                            setError("");
                          }}
                        />
                      </label>
                    </div>
                  ))}
                </div>
              )}
              <span
                className={`garage-note ${!durationOk ? "garage-note--bad" : ""}`}
              >
                {durationText()}
              </span>
            </div>

            <div className="garage-form__group">
              <span className="te-label">{t("ui_impound_fee_label")}</span>
              <label className="te-field te-field--num">
                <span className="garage-prefix">$</span>
                <input
                  type="number"
                  min="0"
                  step="1"
                  aria-label={t("ui_impound_fee_aria")}
                  value={fee}
                  placeholder={
                    payload.defaultFee != null
                      ? t("ui_impound_fee_default", { fee: formatMoney(payload.defaultFee) })
                      : t("ui_impound_fee_default_plain")
                  }
                  onChange={(e) => {
                    setFee(e.target.value);
                    setError("");
                  }}
                />
              </label>
            </div>

            {error && (
              <div className="garage-note garage-note--bad" role="alert">
                {error}
              </div>
            )}
          </div>

          <div className="te-modal__foot">
            <button
              type="button"
              className="te-btn te-btn--ghost"
              onClick={cancel}
              disabled={busy}
            >
              <span>{t("ui_cancel")}</span>
            </button>
            {/* Destructive action: danger instead of primary (ch. 05). */}
            <button
              type="button"
              className="te-btn te-btn--danger"
              onClick={confirm}
              disabled={busy}
            >
              <span>{busy ? t("ui_impound_busy") : t("ui_impound_confirm")}</span>
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

/**
 * Impound dialog for officers. Not a list but a form: hence a modal instead
 * of the full-screen table.
 *
 * Lua gives the NUI focus back in impoundConfirm/impoundCancel. Every
 * opening renders the dialog anew, so no input from last time remains.
 */
export default function ImpoundModal() {
  const [payload, setPayload] = useState(null);
  const [openId, setOpenId] = useState(0);

  useNuiEvent("openImpound", (data) => {
    setPayload(data);
    setOpenId((n) => n + 1);
  });
  useNuiEvent("closeImpound", () => setPayload(null));

  if (!payload) return null;
  return (
    <Dialog key={openId} payload={payload} onDone={() => setPayload(null)} />
  );
}
