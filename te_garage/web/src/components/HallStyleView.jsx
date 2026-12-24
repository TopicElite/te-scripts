import { useEffect, useState } from "react";
import { fetchNui } from "../hooks/useNui";
import { reasonMessage } from "../reasonMessages";
import { formatMoney as money } from "../impound";
import { t } from "../hooks/useLocale";

export default function HallStyleView({ plan, onPlan, showToast }) {
  const styles = plan.styles;
  const current = plan.style || { shell: styles.shells[0].key, tint: styles.tints[0].key };
  const [shell, setShell] = useState(current.shell);
  const [tint, setTint] = useState(current.tint);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    fetchNui("hallStylePreview", { shell, tint });
  }, [shell, tint]);

  const unchanged = shell === current.shell && tint === current.tint;
  const priceKnown = typeof plan.stylePrice === "number";

  const buy = async () => {
    setBusy(true);
    const res = await fetchNui("hallStyleBuy", { shell, tint });
    setBusy(false);
    if (res?.ok && res.plan) {
      onPlan(res.plan);
      showToast(t("ui_style_applied"), "success");
    } else {
      showToast(reasonMessage(res?.reason), "error");
    }
  };

  return (
    <div className="hall-style">
      <div className="hall-style__group">
        <span className="te-label">{t("ui_style_shell")}</span>
        <div className="hall-style__options">
          {styles.shells.map((s) => (
            <button
              key={s.key}
              type="button"
              className={`te-tile hall-style__option ${s.key === shell ? "is-selected" : ""}`}
              onClick={() => setShell(s.key)}
            >
              <span className="te-tile__name">{s.label}</span>
            </button>
          ))}
        </div>
      </div>

      <div className="hall-style__group">
        <span className="te-label">{t("ui_style_tint")}</span>
        <div className="hall-style__options hall-style__options--tints">
          {styles.tints.map((tn) => (
            <button
              key={tn.key}
              type="button"
              className={`te-tile hall-style__option ${tn.key === tint ? "is-selected" : ""}`}
              onClick={() => setTint(tn.key)}
            >
              <span className="te-tile__name">{tn.label}</span>
            </button>
          ))}
        </div>
      </div>

      <div className="garage-foot">
        <span className="te-muted">
          {unchanged
            ? plan.payer === "job"
              ? t("ui_style_current_job")
              : t("ui_style_current")
            : plan.payer === "job"
              ? t("ui_style_hint_job")
              : t("ui_style_hint")}
        </span>
        <div className="hall-style__actions">
          <button type="button" className="te-btn" onClick={() => fetchNui("hallStylePeek")}>
            {t("ui_style_peek")}
          </button>
          <button
            type="button"
            className="te-btn te-btn--primary"
            disabled={unchanged || busy || !priceKnown}
            onClick={buy}
          >
            {priceKnown ? t("ui_style_buy", { price: money(plan.stylePrice) }) : t("ui_unavailable")}
          </button>
        </div>
      </div>
    </div>
  );
}
