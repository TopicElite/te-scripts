import { useEffect, useMemo, useRef, useState } from "react";
import { fetchNui, useStockVersion } from "../../hooks/useNui";
import { useVehicleSelection } from "../../hooks/useVehicleSelection";
import VehicleItem from "../VehicleItem";
import Select from "../Select";
import { Icon } from "../icons";
import { Empty, SkeletonList } from "../ui";
import { vehicleModel } from "../../vehicle";
import { reasonMessage } from "../../reasonMessages";
import { t } from "../../hooks/useLocale";

function statusOf(v) {
  if (v.stored === 0) return { text: t("ui_status_out") };
  if (v.stored === 2) return { text: t("ui_status_impounded"), tone: "alert" };
  return { text: t("ui_status_stored") };
}

/**
 * Management of the faction fleet. Visible only with the ACE right
 * (Config.FleetAce); the server checks every call again itself.
 *
 * An entry is exactly one physical vehicle: it can only be taken out once
 * at a time.
 */
export default function FleetAdminTab({ garageId, garage, showToast }) {
  const [loading, setLoading] = useState(true);
  const [vehicles, setVehicles] = useState([]);
  const [jobs, setJobs] = useState([]);
  const [targets, setTargets] = useState([]);
  const [busy, setBusy] = useState(false);
  const [adding, setAdding] = useState(false);
  const [showForm, setShowForm] = useState(false);
  const [error, setError] = useState("");

  const { plate, toggle } = useVehicleSelection(vehicles);

  // Form
  const [job, setJob] = useState("");
  const [model, setModel] = useState("");
  const [preview, setPreview] = useState(null);
  const [minGrade, setMinGrade] = useState(0);
  const [count, setCount] = useState(1);
  const [platePrefix, setPlatePrefix] = useState("");
  const [nickname, setNickname] = useState("");

  const stock = useStockVersion();

  function applyList(res) {
    if (!res?.ok) {
      setVehicles([]);
      return;
    }
    setVehicles(res.vehicles || []);
    setJobs(res.jobs || []);
    setTargets(res.garages || []);
    setJob((cur) => cur || (res.jobs || [])[0] || "");
  }

  useEffect(() => {
    let alive = true;
    fetchNui("fleetList", { garageId }).then((res) => {
      if (!alive) return;
      applyList(res);
      setLoading(false);
    });
    return () => {
      alive = false;
    };
  }, [garageId, stock]);

  // Model check in the form: resolving runs in Lua (IsModelInCdimage) and
  // is cheap; we debounce it against typing spam.
  const debounce = useRef(null);
  useEffect(() => {
    clearTimeout(debounce.current);
    const raw = model.trim();
    if (!raw) {
      setPreview(null);
      return;
    }
    debounce.current = setTimeout(async () => {
      setPreview(await fetchNui("fleetResolveModel", { model: raw }));
    }, 250);
    return () => clearTimeout(debounce.current);
  }, [model]);

  const modelMismatch = preview?.ok && preview.garageType !== garage.type;
  const canAdd = preview?.ok && !modelMismatch && !adding && job;

  async function add() {
    setError("");
    if (!preview?.ok) return setError(t("ui_fleet_unknown_model"));
    if (modelMismatch) {
      return setError(
        t("ui_fleet_model_belongs", { type: preview.garageType }),
      );
    }
    setAdding(true);
    const res = await fetchNui("fleetAdd", {
      garageId,
      job,
      model: model.trim(),
      minGrade: Number(minGrade) || 0,
      count: Number(count) || 1,
      platePrefix: platePrefix.trim(),
      nickname: nickname.trim(),
    });
    setAdding(false);
    if (!res?.ok) return setError(reasonMessage(res?.reason));

    showToast(
      res.plates.length === 1
        ? t("ui_fleet_added_one", { plate: res.plates[0] })
        : t("ui_fleet_added_many", {
            count: res.plates.length,
            first: res.plates[0],
            last: res.plates[res.plates.length - 1],
          }),
      "success",
    );
    setModel("");
    setPreview(null);
    setNickname("");
    setCount(1);
    setShowForm(false);
    fetchNui("fleetList", { garageId }).then(applyList);
  }

  async function changeGrade(value) {
    const next = Math.max(0, Math.min(100, Number(value) || 0));
    setBusy(true);
    const res = await fetchNui("fleetUpdate", {
      garageId,
      plate,
      minGrade: next,
    });
    setBusy(false);
    if (!res?.ok) return showToast(reasonMessage(res?.reason), "error");
    setVehicles((vs) =>
      vs.map((v) => (v.plate === plate ? { ...v, min_grade: next } : v)),
    );
  }

  async function move(toGarageId) {
    setBusy(true);
    const res = await fetchNui("fleetMove", { garageId, plate, toGarageId });
    setBusy(false);
    if (!res?.ok) return showToast(reasonMessage(res?.reason), "error");
    setVehicles((vs) =>
      vs.map((v) => (v.plate === plate ? { ...v, garage_id: toGarageId } : v)),
    );
    showToast(t("ui_fleet_moved"), "success");
  }

  async function remove() {
    setBusy(true);
    const res = await fetchNui("fleetRemove", { garageId, plate });
    setBusy(false);
    if (!res?.ok) return showToast(reasonMessage(res?.reason), "error");
    setVehicles((vs) => vs.filter((v) => v.plate !== plate));
    showToast(t("ui_fleet_removed", { plate }), "success");
  }

  const garageLabels = useMemo(() => {
    const map = {};
    for (const g of targets) map[g.id] = g.label;
    return map;
  }, [targets]);

  // Feedback on the typed model. A valid model stays white: green is
  // reserved for the action, not for confirmation.
  function modelNote() {
    if (!model.trim())
      return { text: t("ui_fleet_model_hint") };
    if (!preview) return { text: t("ui_fleet_model_checking") };
    if (!preview.ok)
      return {
        text: t("ui_fleet_model_missing", { model: model.trim() }),
        tone: "bad",
      };
    if (modelMismatch) {
      return {
        text: t("ui_fleet_model_mismatch", { name: preview.displayName, type: garage.type }),
        tone: "bad",
      };
    }
    return {
      text: `${preview.make ? `${preview.make} ` : ""}${preview.displayName}`,
      tone: "strong",
    };
  }

  if (loading) return <SkeletonList />;

  const note = modelNote();

  return (
    <>
      <div className="garage-filter">
        <button
          type="button"
          className="te-btn te-btn--secondary te-btn--block te-btn--lead"
          aria-expanded={showForm}
          onClick={() => {
            setShowForm((s) => !s);
            setError("");
          }}
        >
          <Icon name={showForm ? "close" : "plus"} />
          <span className="te-btn__sep" />
          <span>{showForm ? t("ui_fleet_form_close") : t("ui_fleet_form_open")}</span>
        </button>
      </div>

      <div className="te-rail" />

      <div className="te-list garage-list">
        {showForm && (
          <div className="te-item-detail garage-form">
            {jobs.length > 1 && (
              <div className="garage-form__group">
                <span className="te-label">{t("ui_fleet_job")}</span>
                <Select
                  label={t("ui_fleet_job")}
                  value={job}
                  onChange={setJob}
                  options={jobs.map((j) => ({ value: j, label: j }))}
                />
              </div>
            )}

            <div className="garage-form__group">
              <span className="te-label">{t("ui_fleet_model_label")}</span>
              <label className={`te-field ${note.tone === "bad" ? "te-field--invalid" : ""}`}>
                <input
                  value={model}
                  aria-label={t("ui_fleet_model")}
                  placeholder={t("ui_fleet_model_placeholder")}
                  maxLength={32}
                  onChange={(e) => {
                    setModel(e.target.value);
                    setError("");
                  }}
                />
              </label>
              <span className={`garage-note ${note.tone ? `garage-note--${note.tone}` : ""}`}>
                {note.text}
              </span>
            </div>

            <div className="garage-form__pair">
              <div className="garage-form__group">
                <span className="te-label">{t("ui_fleet_min_grade")}</span>
                <label className="te-field te-field--num">
                  <input
                    type="number"
                    min="0"
                    max="100"
                    aria-label={t("ui_fleet_min_grade")}
                    value={minGrade}
                    onChange={(e) => setMinGrade(e.target.value)}
                  />
                </label>
              </div>
              <div className="garage-form__group">
                <span className="te-label">{t("ui_fleet_count")}</span>
                <label className="te-field te-field--num">
                  <input
                    type="number"
                    min="1"
                    max="20"
                    aria-label={t("ui_fleet_count")}
                    value={count}
                    onChange={(e) => setCount(e.target.value)}
                  />
                </label>
              </div>
            </div>

            <div className="garage-form__pair">
              <div className="garage-form__group">
                <span className="te-label">{t("ui_fleet_prefix")}</span>
                <label className="te-field te-field--num">
                  <input
                    value={platePrefix}
                    aria-label={t("ui_fleet_prefix")}
                    placeholder="LSPD"
                    maxLength={5}
                    onChange={(e) => setPlatePrefix(e.target.value.toUpperCase())}
                  />
                </label>
              </div>
              <div className="garage-form__group">
                <span className="te-label">{t("ui_fleet_nickname")}</span>
                <label className="te-field">
                  <input
                    value={nickname}
                    aria-label={t("ui_fleet_nickname")}
                    placeholder={t("ui_fleet_nickname_placeholder")}
                    maxLength={64}
                    onChange={(e) => setNickname(e.target.value)}
                  />
                </label>
              </div>
            </div>

            {error && (
              <div className="garage-note garage-note--bad" role="alert">
                {error}
              </div>
            )}

            <button
              type="button"
              className="te-btn te-btn--primary te-btn--block"
              disabled={!canAdd}
              onClick={add}
            >
              <span>
                {adding
                  ? t("ui_fleet_adding")
                  : Number(count) > 1
                    ? t("ui_fleet_add_many", { count: Number(count) })
                    : t("ui_fleet_add_one")}
              </span>
            </button>
          </div>
        )}

        {vehicles.length === 0 ? (
          !showForm && (
            <Empty
              icon="car"
              title={t("ui_fleet_empty_title")}
              text={t("ui_fleet_empty_text")}
            />
          )
        ) : (
          vehicles.map((v) => {
            const isParked = v.stored === 1;
            const model = vehicleModel(v);
            return (
              <VehicleItem
                key={v.plate}
                v={v}
                expanded={v.plate === plate}
                status={statusOf(v)}
                sub={[model, t("ui_fleet_from_grade", { grade: v.min_grade ?? 0 })].filter(Boolean).join(", ")}
                onToggle={toggle}
                actions={[
                  {
                    label: t("ui_fleet_remove"),
                    busyLabel: t("ui_fleet_removing"),
                    variant: "danger",
                    busy,
                    disabled: !isParked,
                    title: isParked
                      ? t("ui_fleet_remove_title")
                      : t("ui_reason_not_stored"),
                    onClick: remove,
                  },
                ]}
              >
                <dl className="te-kv garage-kv">
                  <dt>{t("ui_fleet_min_grade")}</dt>
                  <dd>
                    <Select
                      small
                      label={t("ui_fleet_min_grade")}
                      disabled={busy}
                      value={v.min_grade ?? 0}
                      onChange={changeGrade}
                      options={Array.from({ length: 21 }, (_, n) => ({
                        value: n,
                        label: String(n),
                      }))}
                    />
                  </dd>

                  {targets.length > 1 && (
                    <>
                      <dt>{t("ui_garage")}</dt>
                      <dd>
                        <Select
                          small
                          label={t("ui_garage")}
                          disabled={busy || !isParked}
                          value={v.garage_id || ""}
                          onChange={move}
                          title={
                            isParked
                              ? undefined
                              : t("ui_fleet_move_only_stored")
                          }
                          options={targets.map((g) => ({
                            value: g.id,
                            label: g.label,
                          }))}
                        />
                      </dd>
                    </>
                  )}

                  {!isParked && (
                    <>
                      <dt>{t("ui_col_location")}</dt>
                      <dd>
                        {v.stored === 0
                          ? t("ui_fleet_out_last", { garage: garageLabels[v.garage_id] || v.garage_id })
                          : t("ui_garage_in_impound")}
                      </dd>
                    </>
                  )}
                </dl>
              </VehicleItem>
            );
          })
        )}
      </div>
    </>
  );
}
