import { useCallback, useEffect, useState } from "react";
import { fetchNui } from "../hooks/useNui";
import { reasonMessage } from "../reasonMessages";
import { Empty, SkeletonList, StatusChip } from "./ui";
import { t } from "../hooks/useLocale";

export default function HallVisitorsView({ showToast }) {
  const [players, setPlayers] = useState(null);
  const [busy, setBusy] = useState(null);

  const load = useCallback(async () => {
    const res = await fetchNui("hallNearby");
    setPlayers(res?.ok ? res.players || [] : []);
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const invite = async (id) => {
    setBusy(id);
    const res = await fetchNui("hallInvite", { id });
    setBusy(null);
    if (res?.ok) {
      setPlayers((list) => list.map((p) => (p.id === id ? { ...p, invited: true } : p)));
    } else {
      showToast(reasonMessage(res?.reason), "error");
    }
  };

  return (
    <div className="hall-visitors">
      {players === null ? (
        <SkeletonList rows={3} />
      ) : players.length === 0 ? (
        <Empty
          icon="people"
          title={t("ui_visitors_empty_title")}
          text={t("ui_visitors_empty_text")}
        />
      ) : (
        <div className="te-list hall-visitors__list">
          {players.map((p) => (
            <div key={p.id} className="te-item hall-visitors__row">
              <div className="te-item__main">
                <div className="te-item__title te-truncate">{p.name}</div>
              </div>
              {p.invited ? (
                <StatusChip text={t("ui_visitors_invited")} />
              ) : (
                <button
                  type="button"
                  className="te-btn te-btn--secondary te-btn--sm"
                  disabled={busy === p.id}
                  onClick={() => invite(p.id)}
                >
                  {t("ui_visitors_invite")}
                </button>
              )}
            </div>
          ))}
        </div>
      )}
      <div className="garage-foot">
        <span className="te-muted">{t("ui_visitors_hint")}</span>
        <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={load}>
          {t("ui_refresh")}
        </button>
      </div>
    </div>
  );
}
