import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { useEntered } from "../hooks/useTe";
import { Icon } from "./icons";
import { t } from "../hooks/useLocale";

function Menu({ rect, options, value, onPick, listRef }) {
  const entered = useEntered();
  const position = rect.flip
    ? { top: "auto", bottom: window.innerHeight - rect.top + 6 }
    : { top: rect.bottom + 6 };

  return createPortal(
    <div
      ref={listRef}
      role="listbox"
      className={`te-dropdown__menu garage-dropdown te-enter ${entered ? "te-enter--in" : ""}`}
      style={{
        left: rect.left,
        width: rect.width,
        // Scale from the trigger, not from its own centre.
        "--te-origin": rect.flip ? "bottom center" : "top center",
        ...position,
      }}
    >
      {options.map((o) => {
        const selected = String(o.value) === String(value);
        return (
          <div
            key={o.value}
            role="option"
            aria-selected={selected}
            className={`te-dropdown__item ${selected ? "is-selected" : ""}`}
            onClick={(e) => onPick(e, o)}
          >
            <Icon name="check" />
            {o.label}
          </div>
        );
      })}
    </div>,
    document.body,
  );
}

/**
 * Select field as its own component instead of <select>.
 *
 * The browser draws the open list of a native <select> itself. In the FiveM
 * overlay that gives the system look (light rows, blue highlight), which
 * CSS cannot change.
 *
 * options: [{ value, label }]
 */
export default function Select({
  value,
  options = [],
  onChange,
  disabled,
  title,
  small,
  label,
}) {
  const [open, setOpen] = useState(false);
  const [rect, setRect] = useState(null);
  const btnRef = useRef(null);
  const listRef = useRef(null);

  const current = options.find((o) => String(o.value) === String(value));

  useLayoutEffect(() => {
    if (!open || !btnRef.current) return;
    const r = btnRef.current.getBoundingClientRect();
    // Open upwards when there is no room below.
    setRect({
      left: r.left,
      width: r.width,
      top: r.top,
      bottom: r.bottom,
      flip: window.innerHeight - r.bottom < 240,
    });
  }, [open]);

  useEffect(() => {
    if (!open) return;

    const inside = (target) =>
      btnRef.current?.contains(target) || listRef.current?.contains(target);

    function onDown(e) {
      if (!inside(e.target)) setOpen(false);
    }
    function onKey(e) {
      if (e.key === "Escape") {
        // Close only the select field, not the whole panel.
        e.stopPropagation();
        setOpen(false);
      }
    }
    // When the list below scrolls the remembered position is wrong.
    // Scrolling inside the menu itself is allowed.
    function onScroll(e) {
      if (!listRef.current?.contains(e.target)) setOpen(false);
    }

    window.addEventListener("mousedown", onDown, true);
    window.addEventListener("keydown", onKey, true);
    window.addEventListener("scroll", onScroll, true);
    return () => {
      window.removeEventListener("mousedown", onDown, true);
      window.removeEventListener("keydown", onKey, true);
      window.removeEventListener("scroll", onScroll, true);
    };
  }, [open]);

  function pick(e, option) {
    e.stopPropagation();
    setOpen(false);
    if (String(option.value) !== String(value)) onChange(option.value);
  }

  return (
    <>
      <button
        ref={btnRef}
        type="button"
        className={`te-field garage-select ${small ? "garage-select--sm" : ""}`}
        disabled={disabled}
        title={title}
        aria-label={label}
        aria-haspopup="listbox"
        aria-expanded={open}
        onClick={(e) => {
          e.stopPropagation();
          setOpen((o) => !o);
        }}
      >
        <span className="te-field__value garage-select__value">
          {current?.label ?? t("ui_select")}
        </span>
        <Icon name="chevron" />
      </button>

      {open && rect && (
        <Menu
          rect={rect}
          options={options}
          value={value}
          onPick={pick}
          listRef={listRef}
        />
      )}
    </>
  );
}
