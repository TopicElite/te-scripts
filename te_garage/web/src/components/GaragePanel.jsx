import { useCallback, useEffect, useMemo, useState } from "react";
import { fetchNui } from "../hooks/useNui";
import { useEntered, useToast } from "../hooks/useTe";
import { Icon, typeIcon } from "./icons";
import { Masthead, Toasts } from "./ui";
import GarageTab from "./tabs/GarageTab";
import FleetAdminTab from "./tabs/FleetAdminTab";
import ImpoundTab from "./tabs/ImpoundTab";
import ImpoundAdminPanel from "./ImpoundAdminPanel";
import MyVehiclesPanel from "./MyVehiclesPanel";
import { t } from "../hooks/useLocale";

// Sub line of the head zone: says in one word where you are. Locale keys,
// resolved at render time (the language is set after the modules load).
// 'house' is registered by another resource (te_housing).
const KIND_SUB = {
  public: "ui_kind_public",
  job: "ui_kind_job",
  impound: "ui_kind_impound",
  house: "ui_kind_house",
};

function tabsFor(garage, canManageFleet) {
  // The impound management is deliberately no tab: it is a table with
  // hundreds of rows and gets its own full-screen window.
  if (garage.kind === "impound") {
    return [{ id: "impound", label: t("ui_tab_my_vehicles") }];
  }
  const tabs = [{ id: "garage", label: t("ui_tab_vehicles") }];
  // Fleet management only in faction garages and only with the ACE right.
  if (garage.kind === "job" && canManageFleet)
    tabs.push({ id: "fleet", label: t("ui_tab_fleet") });
  return tabs;
}

/**
 * Side panel of the garage (template: garage view of the TE UI preview).
 * Narrow at the left edge, the rest of the screen stays free for the
 * vehicle preview in the world.
 */
export default function GaragePanel({ payload, onClose }) {
  const { garageId, garage, canImpoundAdmin, canManageFleet } = payload;
  const tabs = useMemo(
    () => tabsFor(garage, canManageFleet),
    [garage, canManageFleet],
  );
  const [activeTab, setActiveTab] = useState(tabs[0].id);
  const [adminOpen, setAdminOpen] = useState(false);
  const [mineOpen, setMineOpen] = useState(false);
  const [toast, showToast] = useToast();
  const entered = useEntered();

  const handleClose = useCallback(async () => {
    // Must call the 'close' NUI callback, otherwise Lua never learns that
    // it was closed: SetNuiFocus stays active and the player is stuck with
    // a dead focus, although the screen looks empty.
    await fetchNui("close", {});
    onClose();
  }, [onClose]);

  // ESC closes the panel, but only when no full-screen window lies above
  // it. That one has its own ESC and closes first.
  useEffect(() => {
    if (adminOpen || mineOpen) return;
    function onKey(e) {
      if (e.key === "Escape") handleClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [adminOpen, mineOpen, handleClose]);

  // The full-screen windows replace the side panel instead of only
  // covering it: on return the tab reloads and restores the preview
  // by itself.
  if (adminOpen) {
    return (
      <ImpoundAdminPanel
        garageId={garageId}
        onClose={() => setAdminOpen(false)}
      />
    );
  }
  if (mineOpen) {
    return <MyVehiclesPanel onClose={() => setMineOpen(false)} />;
  }

  const sideAction =
    garage.kind === "impound" && canImpoundAdmin
      ? {
          label: t("ui_impound_admin"),
          title: t("ui_impound_admin_open"),
          icon: "shield",
          onClick: () => setAdminOpen(true),
        }
      : garage.kind === "public"
        ? {
            label: t("ui_all_locations"),
            title: t("ui_all_locations_title"),
            icon: "pin",
            onClick: () => setMineOpen(true),
          }
        : null;

  const tabProps = { garageId, garage, onClose: handleClose, showToast, canManageFleet };

  return (
    <div className="garage-side">
      <section
        className={`te-panel te-panel--garage te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={garage.label}
      >
        <Masthead
          icon={garage.kind === "impound" ? "lock" : typeIcon(garage.type)}
          title={garage.label}
          sub={KIND_SUB[garage.kind] ? t(KIND_SUB[garage.kind]) : garage.kind}
          onClose={handleClose}
        >
          {/* The side action sits in the head zone next to close: in a row
              of its own a single button would stand above an area that
              otherwise stays empty. */}
          {sideAction && (
            <button
              type="button"
              className="te-btn te-btn--secondary te-btn--sm"
              title={sideAction.title}
              onClick={sideAction.onClick}
            >
              <Icon name={sideAction.icon} />
              <span className="te-btn__sep" />
              <span>{sideAction.label}</span>
            </button>
          )}
        </Masthead>

        {/* A single tab is not drawn: a choice without an alternative is
            no choice. */}
        {tabs.length > 1 && (
          <nav className="te-tabs" role="tablist">
            {tabs.map((tab) => (
              <button
                key={tab.id}
                type="button"
                role="tab"
                aria-selected={activeTab === tab.id}
                className={`te-tab ${activeTab === tab.id ? "is-active" : ""}`}
                onClick={() => setActiveTab(tab.id)}
              >
                {tab.label}
              </button>
            ))}
          </nav>
        )}

        {activeTab === "garage" && <GarageTab {...tabProps} />}
        {activeTab === "fleet" && <FleetAdminTab {...tabProps} />}
        {activeTab === "impound" && <ImpoundTab {...tabProps} />}

        <Toasts toast={toast} />
      </section>
    </div>
  );
}
