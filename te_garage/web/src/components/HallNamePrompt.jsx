import { useEffect, useState } from "react";
import { useEntered } from "../hooks/useTe";
import { Masthead } from "./ui";
import { t } from "../hooks/useLocale";

export default function HallNamePrompt({ prompt, onSave, onClose }) {
  const entered = useEntered();
  const [value, setValue] = useState(prompt.value || "");

  useEffect(() => {
    function onKey(e) {
      if (e.key === "Escape") onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  const submit = (e) => {
    e.preventDefault();
    onSave(value.trim());
  };

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--hall te-panel--halltool te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={prompt.title}
      >
        <Masthead icon="car" title={prompt.title} sub={prompt.sub} onClose={onClose} />
        <div className="te-panel__body">
          <form className="te-panel__content garage-form__group" onSubmit={submit}>
            <span className="te-label">{t("ui_hall_name_label", { fallback: prompt.fallback })}</span>
            <label className="te-field">
              <input
                type="text"
                maxLength={32}
                aria-label={t("ui_hall_name_aria")}
                placeholder={prompt.fallback}
                value={value}
                autoFocus
                onChange={(e) => setValue(e.target.value)}
              />
            </label>
            <button type="submit" className="te-btn te-btn--primary">
              {t("ui_save")}
            </button>
          </form>
        </div>
      </section>
    </div>
  );
}
