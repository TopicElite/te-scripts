import { useEffect, useState } from "react";
import { isEnvBrowser, useNuiEvent } from "./hooks/useNui";
import { mockGarage, mockVehicles } from "./mock/mockData";
import GaragePanel from "./components/GaragePanel";
import ImpoundModal from "./components/ImpoundModal";
import HallToolPicker from "./components/HallToolPicker";
import HallLiftPicker from "./components/HallLiftPicker";
import HallPlanPanel from "./components/HallPlanPanel";
import HallDrivePicker from "./components/HallDrivePicker";
import HallNamePrompt from "./components/HallNamePrompt";
import { fetchNui } from "./hooks/useNui";

export default function App() {
  const [payload, setPayload] = useState(null);
  const [hallPlan, setHallPlan] = useState(null);
  const [hallPeek, setHallPeek] = useState(false);
  const [hallTool, setHallTool] = useState(null);
  const [hallLift, setHallLift] = useState(null);
  const [hallDrives, setHallDrives] = useState(null);
  const [hallName, setHallName] = useState(null);

  useNuiEvent("open", (data) => setPayload(data));
  useNuiEvent("close", () => setPayload(null));
  useNuiEvent("hallPlan", (msg) => {
    setHallPeek(false);
    setHallPlan(msg.data);
  });
  useNuiEvent("hallPlanClose", () => {
    setHallPeek(false);
    setHallPlan(null);
  });
  useNuiEvent("hallToolPick", (msg) => setHallTool(msg.data));
  useNuiEvent("hallLift", (msg) => setHallLift(msg.data));
  useNuiEvent("hallLiftClose", () => setHallLift(null));
  useNuiEvent("hallDrives", (msg) => setHallDrives(msg.data));
  useNuiEvent("hallName", (msg) => setHallName(msg.data));
  useNuiEvent("hallToolPickClose", () => setHallTool(null));
  useNuiEvent("hallPlanPeek", () => setHallPeek(true));
  useNuiEvent("hallPlanShow", () => setHallPeek(false));

  // Only now: React adds the listeners above after the first render.
  useEffect(() => window.TEUI.ready(), []);

  // In the browser (no FiveM): scene surface instead of the game world and
  // the panel with mock data, so `npm run dev` shows something at once.
  useEffect(() => {
    if (isEnvBrowser()) {
      document.documentElement.classList.add("is-browser");
      setPayload({ ...mockGarage, data: { ok: true, vehicles: mockVehicles } });
    }
  }, []);

  // Closed is not hidden but not rendered at all: no DOM, nothing to draw,
  // and all timers hang on effect cleanups (TE UI, ch. 08 "Hidden does not
  // mean off").
  //
  // ESC deliberately lives in the single windows instead of here: each knows
  // itself whether a sub menu lies above it that goes first.
  return (
    <>
      {payload && (
        <GaragePanel payload={payload} onClose={() => setPayload(null)} />
      )}
      {hallPlan && (
        <div className={hallPeek ? "hall-peek" : undefined}>
          <HallPlanPanel
            plan={hallPlan}
            onClose={() => {
              setHallPeek(false);
              setHallPlan(null);
              fetchNui("hallPlanClose");
            }}
          />
        </div>
      )}
      {hallTool && (
        <HallToolPicker
          halls={hallTool}
          onPick={(key) => {
            setHallTool(null);
            fetchNui("hallToolPick", { key });
          }}
          onClose={() => {
            setHallTool(null);
            fetchNui("hallToolPick", {});
          }}
        />
      )}
      {hallLift && (
        <HallLiftPicker
          lift={hallLift}
          onPick={(floor) => {
            setHallLift(null);
            fetchNui("hallLiftPick", { floor });
          }}
          onClose={() => {
            setHallLift(null);
            fetchNui("hallLiftPick", {});
          }}
        />
      )}
      {hallDrives && (
        <HallDrivePicker
          pick={hallDrives}
          onPick={(choice) => {
            setHallDrives(null);
            fetchNui("hallDrivePick", choice);
          }}
          onClose={() => {
            setHallDrives(null);
            fetchNui("hallDrivePick", {});
          }}
        />
      )}
      {hallName && (
        <HallNamePrompt
          prompt={hallName}
          onSave={(name) => {
            setHallName(null);
            fetchNui("hallNameSave", { name });
          }}
          onClose={() => {
            setHallName(null);
            fetchNui("hallNameSave", {});
          }}
        />
      )}
      <ImpoundModal />
    </>
  );
}
