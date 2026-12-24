import React from "react";
import ReactDOM from "react-dom/client";
// TE UI 5 (tokens, components, fonts, TEUI) comes from index.html; own styles load after it.
import "./app.css";
import App from "./App";
import { fetchNui } from "./hooks/useNui";
import { getLanguage, setLanguage } from "./hooks/useLocale";

function render() {
  document.documentElement.lang = getLanguage();
  ReactDOM.createRoot(document.getElementById("root")).render(
    <React.StrictMode>
      <App />
    </React.StrictMode>,
  );
}

// The language comes from Config.Locale before the first render, so no text
// switches later. Without an answer within two seconds the UI starts in English.
// Theme of te_bridge (panel or its Config.ui): asked once at start, pushed again on every change.
window.TEUI.listen();
fetchNui("theme")
  .then((theme) => theme && window.TEUI.theme(theme))
  .catch(() => {});

Promise.race([
  fetchNui("locale").then((answer) => setLanguage(answer?.language)),
  new Promise((resolve) => setTimeout(resolve, 2000)),
])
  .catch(() => {})
  .finally(render);
