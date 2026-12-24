/**
 * Icons come only from the system set te-icons.js (TE UI 5, te_bridge/ui).
 * Nothing is redrawn here: a missing icon is added there, not in this file.
 *
 * `className` sets the system class of the holder (te-mark, te-item__icon …),
 * `data-icon` stays, because the system CSS targets it.
 */
export function Icon({ name, className }) {
  return (
    <span
      className={className}
      data-icon={name}
      aria-hidden="true"
      dangerouslySetInnerHTML={{ __html: window.TEIcons.get(name) }}
    />
  );
}

const TYPE_ICON = { car: "car", boat: "boat", air: "heli" };

/** Vehicle class as an icon: it encodes something the name does not say. */
export function typeIcon(type) {
  return TYPE_ICON[type] || "car";
}
