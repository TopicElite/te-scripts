import { Icon } from "./icons";
import { t } from "../hooks/useLocale";

/**
 * Search field with the number of hits on the right.
 *
 * `total` shows how many entries the search leaves; otherwise after a typo
 * you wonder whether the garage is empty or the filter applies.
 */
export default function SearchField({
  value,
  onChange,
  count,
  total,
  placeholder = t("ui_search_placeholder"),
  label = t("ui_search_label"),
  autoFocus,
}) {
  const filtered = value.trim() !== "";

  return (
    <label className="te-field">
      <Icon name="search" />
      <input
        type="text"
        value={value}
        placeholder={placeholder}
        aria-label={label}
        autoFocus={autoFocus}
        onChange={(e) => onChange(e.target.value)}
        // In a filled field ESC clears the search first instead of closing
        // the whole panel.
        onKeyDown={(e) => {
          if (e.key === "Escape" && filtered) {
            e.stopPropagation();
            onChange("");
          }
        }}
      />
      {total != null && (
        <span className="garage-count">
          {filtered ? `${count} / ${total}` : total}
        </span>
      )}
    </label>
  );
}
