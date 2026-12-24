import { useEntered } from "../hooks/useTe";
import { Icon } from "./icons";
import { t } from "../hooks/useLocale";

/**
 * Head zone of a window. The scale is the first child, otherwise the grey
 * part of the mark is missing. Garages carry the neutral brand tile, the
 * accent tile belongs to bank and faction (ch. 05).
 */
export function Masthead({
  icon,
  title,
  sub,
  onClose,
  closeLabel = t("ui_close"),
  children,
}) {
  return (
    <header className="te-masthead">
      <span className="te-masthead__scale" aria-hidden="true" />
      <Icon name={icon} className="te-mark" />
      <div className="te-masthead__titles">
        <h1 className="te-h3 te-truncate" title={title}>
          {title}
        </h1>
        {sub && <span className="te-masthead__sub">{sub}</span>}
      </div>
      {(children || onClose) && (
        <div className="te-masthead__right">
          {children}
          {onClose && (
            <button
              type="button"
              className="te-btn te-btn--ghost te-btn--icon"
              aria-label={closeLabel}
              title={`${closeLabel} (ESC)`}
              onClick={onClose}
            >
              <Icon name="close" />
            </button>
          )}
        </div>
      )}
    </header>
  );
}

/**
 * State that can change, in one of the three levels. No category
 * ("Fleet", "Private") in the chip, no green.
 */
export function StatusChip({ text, tone, title }) {
  const mod =
    tone === "warn"
      ? " te-status--warn"
      : tone === "alert"
        ? " te-status--alert"
        : "";
  return (
    <span className={`te-status${mod}`} title={title}>
      <span className="te-status__dot" />
      {text}
    </span>
  );
}

/** Empty state: names what is missing and how it gets there. */
export function Empty({ icon, title, text, children }) {
  return (
    <div className="te-empty">
      <Icon name={icon} />
      <div className="te-empty__title">{title}</div>
      {text && <div className="te-empty__text">{text}</div>}
      {children && <div className="garage-empty__action">{children}</div>}
    </div>
  );
}

/** Loading state of a vehicle list, in the shape of the later rows. */
export function SkeletonList({ rows = 4 }) {
  return (
    <div className="te-list garage-list" aria-busy="true">
      {Array.from({ length: rows }, (_, i) => (
        <div className="garage-skeleton-row" key={i}>
          <div className="te-skeleton garage-skeleton-row__icon" />
          <div className="garage-skeleton-row__main">
            <div
              className="te-skeleton"
              style={{ height: "0.8rem", width: `${55 - i * 6}%` }}
            />
            <div
              className="te-skeleton"
              style={{ height: "0.7rem", width: "32%" }}
            />
          </div>
        </div>
      ))}
    </div>
  );
}

/** Condition bar. The fill shows severity, not status. */
export function Gauge({ label, value, max = 1000 }) {
  const pct = Math.max(0, Math.min(100, ((Number(value) || 0) / max) * 100));
  const mod = pct < 25 ? "crit" : pct < 55 ? "warn" : "ok";
  return (
    <div className="te-gauge">
      <span className="te-label te-gauge__label">{label}</span>
      <div className="te-gauge__track">
        <div
          className={`te-gauge__fill te-gauge__fill--${mod}`}
          style={{ width: `${pct}%` }}
        />
      </div>
      <span className="te-gauge__value">{Math.round(pct)} %</span>
    </div>
  );
}

function ToastItem({ toast }) {
  const entered = useEntered();
  const icon =
    toast.kind === "error"
      ? "alert"
      : toast.kind === "success"
        ? "success"
        : "check";
  const cls = [
    "te-toast",
    "te-enter",
    entered && !toast.leaving ? "te-enter--in" : "",
    toast.leaving ? "is-leaving" : "",
    toast.kind === "error" ? "te-toast--error" : "",
  ]
    .filter(Boolean)
    .join(" ");

  return (
    <div className={cls} role="status">
      <Icon name={icon} className="te-toast__icon" />
      <div>
        <div className="te-toast__title">{toast.message}</div>
      </div>
    </div>
  );
}

/** Toast stack top right in the window. One toast per message, restarted. */
export function Toasts({ toast }) {
  if (!toast) return null;
  return (
    <div className="te-toasts">
      <ToastItem key={toast.id} toast={toast} />
    </div>
  );
}
