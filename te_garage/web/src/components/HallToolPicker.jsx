import { useEffect, useMemo, useState } from "react";
import { useEntered } from "../hooks/useTe";
import { Masthead, StatusChip } from "./ui";
import SearchField from "./SearchField";
import { t } from "../hooks/useLocale";

export default function HallToolPicker({ halls, onPick, onClose }) {
  const entered = useEntered();
  const [query, setQuery] = useState("");

  useEffect(() => {
    function onKey(e) {
      if (e.key === "Escape") onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  const list = useMemo(() => {
    const q = query.trim().toLowerCase();
    return halls.filter((h) => !q || h.label.toLowerCase().includes(q) || h.key.includes(q));
  }, [halls, query]);

  const measured = halls.filter((h) => h.slots > 0).length;

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--hall te-panel--halltool te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={t("ui_hall_tool_title")}
      >
        <Masthead icon="car" title={t("ui_hall_tool_title")} sub={t("ui_hall_tool_measured", { measured, total: halls.length })} onClose={onClose} />
        <div className="te-panel__body">
          <div className="te-panel__content">
            <div className="hall-tool__search">
              <SearchField
                value={query}
                onChange={setQuery}
                count={list.length}
                total={halls.length}
                placeholder={t("ui_hall_tool_search_placeholder")}
                label={t("ui_hall_tool_search_label")}
                autoFocus
              />
            </div>
            <div className="te-list hall-visitors__list">
              {list.map((h) => (
                <button key={h.key} type="button" className="te-item hall-tool__row" onClick={() => onPick(h.key)}>
                  <div className="te-item__main">
                    <div className="te-item__title te-truncate">{h.label}</div>
                    <div className="te-muted te-truncate">
                      {h.use} · {t(h.floors === 1 ? "ui_floors_one" : "ui_floors_many", { count: h.floors })}
                    </div>
                  </div>
                  {h.slots > 0 ? (
                    <StatusChip text={t("ui_hall_tool_slots", { count: h.slots })} />
                  ) : (
                    <span className="te-muted">{t("ui_hall_tool_not_measured")}</span>
                  )}
                </button>
              ))}
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
