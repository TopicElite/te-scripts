import { useEffect, useState } from "react";
import { MeshField } from "../hooks/useTe";
import { Icon, typeIcon } from "./icons";
import { Gauge, StatusChip } from "./ui";
import { vehicleModel, vehicleTitle } from "../vehicle";
import { t } from "../hooks/useLocale";

function ActionButton({ a, primary }) {
  const variant = primary ? "primary" : a.variant || "secondary";
  return (
    <button
      type="button"
      className={`te-btn te-btn--${variant}`}
      onClick={a.onClick}
      disabled={a.busy || a.disabled}
      title={a.title}
    >
      <span>{a.busy ? a.busyLabel || t("ui_one_moment") : a.label}</span>
    </button>
  );
}

/**
 * A vehicle in the list, after the garage view of the preview: star, class
 * icon, name with plate, status chip, chevron. Expanded, the detail block
 * with condition and actions follows below.
 *
 * The row is deliberately a div with role="button" and not a <button>: the
 * star inside is a real button, and a button in a button is invalid markup
 * that fires both clicks at once.
 *
 * `action` is the one primary action (green, exactly one per view; only one
 * row is ever expanded). `actions` are further buttons before it, `children`
 * extra details above the actions.
 */
export default function VehicleItem({
  v,
  expanded,
  status,
  sub,
  disabled,
  action,
  actions = [],
  onToggle,
  onRename,
  onFavourite,
  children,
}) {
  const [editing, setEditing] = useState(false);
  const [draft, setDraft] = useState("");
  const [saving, setSaving] = useState(false);

  // Collapsing also ends renaming, otherwise you would come back to a
  // half-finished name without seeing that something was still open.
  useEffect(() => {
    if (!expanded) setEditing(false);
  }, [expanded]);

  const title = vehicleTitle(v);
  const model = vehicleModel(v);
  const subText = sub !== undefined ? sub : model !== title ? model : null;

  async function saveRename() {
    setSaving(true);
    const ok = await onRename(v.plate, draft.trim());
    setSaving(false);
    if (ok) setEditing(false);
  }

  function toggle() {
    if (!disabled) onToggle(v);
  }

  return (
    <>
      <div
        className={`te-item ${expanded ? "is-selected" : ""} ${disabled ? "is-disabled" : ""}`}
        role="button"
        tabIndex={disabled ? -1 : 0}
        aria-expanded={disabled ? undefined : expanded}
        aria-disabled={disabled || undefined}
        // Unavailable entries stay visible; the reason belongs to the entry,
        // otherwise the player searches for the vehicle.
        title={disabled ? status?.title || status?.text : undefined}
        onClick={toggle}
        onKeyDown={(e) => {
          if (e.target !== e.currentTarget) return;
          if (e.key === "Enter" || e.key === " ") {
            e.preventDefault();
            toggle();
          }
        }}
      >
        {/* The favourite only applies to the player who sets it.
            stopPropagation, otherwise every marking toggles the row. */}
        {onFavourite && (
          <button
            type="button"
            className={`te-star ${v.favourite ? "is-active" : ""}`}
            aria-label={v.favourite ? t("ui_favourite_remove") : t("ui_favourite_add")}
            aria-pressed={!!v.favourite}
            title={v.favourite ? t("ui_favourite_remove") : t("ui_favourite_add")}
            onClick={(e) => {
              e.stopPropagation();
              onFavourite(v.plate, !v.favourite);
            }}
          >
            <Icon name="star" />
          </button>
        )}

        <Icon name={typeIcon(v.type)} className="te-item__icon" />

        <div className="te-item__main">
          <div className="te-item__title" title={title}>
            {title}
          </div>
          <div className="te-item__sub">
            <span className="te-plate">{v.plate}</span>
            {subText && <span className="te-item__sub-text">{subText}</span>}
          </div>
        </div>

        {status && <StatusChip {...status} />}
        {!disabled && <Icon name="chevron" className="te-item__chevron" />}
      </div>

      {expanded && !disabled && (
        <MeshField density={3} className="te-item-detail garage-detail">
          {editing ? (
            <div className="garage-form">
              <div className="garage-form__group">
                <span className="te-label">{t("ui_rename_label")}</span>
                <label className="te-field">
                  <input
                    autoFocus
                    value={draft}
                    maxLength={64}
                    aria-label={t("ui_rename_label")}
                    placeholder={model || v.plate}
                    onChange={(e) => setDraft(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === "Enter") saveRename();
                      if (e.key === "Escape") {
                        // Otherwise the global ESC listener closes the panel.
                        e.stopPropagation();
                        setEditing(false);
                      }
                    }}
                  />
                </label>
                <span className="garage-note">
                  {t("ui_rename_hint")}
                </span>
              </div>
              <div className="garage-detail__actions">
                <button
                  type="button"
                  className="te-btn te-btn--ghost"
                  onClick={() => setEditing(false)}
                  disabled={saving}
                >
                  <span>{t("ui_cancel")}</span>
                </button>
                <button
                  type="button"
                  className="te-btn te-btn--primary"
                  onClick={saveRename}
                  disabled={saving}
                >
                  <span>{saving ? t("ui_saving") : t("ui_rename_save")}</span>
                </button>
              </div>
            </div>
          ) : (
            <>
              {typeof v.fuel === "number" && (
                <div>
                  <Gauge label={t("ui_gauge_fuel")} value={v.fuel} max={100} />
                  <Gauge label={t("ui_gauge_engine")} value={v.engine ?? 1000} />
                  <Gauge label={t("ui_gauge_body")} value={v.body ?? 1000} />
                </div>
              )}

              {children}

              {(actions.length > 0 || action || onRename) && (
                <div className="garage-detail__actions">
                  {/* Rename sits in the action row instead of a row of its
                      own above: a single icon button does not justify a row
                      full of empty space. */}
                  {onRename && (
                    <button
                      type="button"
                      className="te-btn te-btn--secondary te-btn--icon"
                      aria-label={t("ui_rename")}
                      title={t("ui_rename")}
                      onClick={() => {
                        setDraft(v.nickname || "");
                        setEditing(true);
                      }}
                    >
                      <Icon name="edit" />
                    </button>
                  )}
                  {actions.map((a) => (
                    <ActionButton key={a.label} a={a} />
                  ))}
                  {action && <ActionButton a={action} primary />}
                </div>
              )}
            </>
          )}
        </MeshField>
      )}
    </>
  );
}
