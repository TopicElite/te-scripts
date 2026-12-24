/**
 * Icons come exclusively from the system set te-icons.js (ch. 04). Nothing
 * is redrawn here: a missing icon is added there, not here.
 *
 * `className` carries the system class of the holder (te-mark, te-item__icon,
 * te-item__chevron ...), `data-icon` stays because system CSS targets it.
 */
export function Icon({ name, className, title }) {
  return (
    <span
      className={className}
      data-icon={name}
      title={title}
      aria-hidden="true"
      dangerouslySetInnerHTML={{ __html: window.TEIcons.get(name) }}
    />
  )
}
